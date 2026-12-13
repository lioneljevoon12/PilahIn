import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import express from 'express';
import { GoogleGenAI, Type } from '@google/genai';
import {
  normalizeAndValidateResult,
  stripJsonFences,
  validateClassifyRequest,
} from './lib/validation.mjs';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const DIST_DIR = path.resolve(__dirname, '../dist');
const INDEX_HTML = path.join(DIST_DIR, 'index.html');

// Muat frontend/.env jika ada (variabel yang sudah diset di environment tidak ditimpa).
const ENV_FILE = path.resolve(__dirname, '../.env');
if (fs.existsSync(ENV_FILE) && typeof process.loadEnvFile === 'function') {
  process.loadEnvFile(ENV_FILE);
}

const PORT = Number(process.env.PORT) || 8080;
const REQUEST_TIMEOUT_MS = 20000;
const MAX_RETRIES = 1;
const RATE_LIMIT_WINDOW_MS = 60 * 1000;
const RATE_LIMIT_MAX_REQUESTS = 20;

const SYSTEM_INSTRUCTION =
  "Kamu adalah asisten pemilah sampah untuk pengguna di Indonesia. Identifikasi benda utama pada foto dan klasifikasikan sesuai pemilahan sampah di Indonesia (organik, anorganik, B3, residu). Jawab hanya dalam JSON sesuai skema, Bahasa Indonesia, ringkas dan praktis. Untuk B3, selalu sertakan peringatan keselamatan dan anjuran membawa ke titik pengumpulan khusus. Jika gambar bukan sampah, buram, atau berisi banyak benda tak jelas, kembalikan category 'tidak_yakin' dan sarankan memotret ulang satu benda dari dekat. Jangan mengarang fakta; jika ragu, turunkan confidence.";

const RESPONSE_SCHEMA = {
  type: Type.OBJECT,
  properties: {
    item_name: {
      type: Type.STRING,
      description: 'Nama benda utama pada foto, mis. Botol plastik PET',
    },
    category: {
      type: Type.STRING,
      description: 'Kategori sampah di Indonesia: organik, anorganik, b3, residu, atau tidak_yakin',
    },
    confidence: {
      type: Type.STRING,
      description: 'Tingkat keyakinan: tinggi, sedang, atau rendah',
    },
    disposal_steps: {
      type: Type.ARRAY,
      items: { type: Type.STRING },
      description: 'Maksimal 4 langkah singkat cara membuang yang benar',
    },
    recycle_tips: {
      type: Type.ARRAY,
      items: { type: Type.STRING },
      description: 'Maksimal 3 tips daur ulang, boleh kosong untuk residu atau b3',
    },
    impact_fact: {
      type: Type.STRING,
      description: 'Satu fakta singkat dampak lingkungan',
    },
  },
  required: [
    'item_name',
    'category',
    'confidence',
    'disposal_steps',
    'recycle_tips',
    'impact_fact',
  ],
  propertyOrdering: [
    'item_name',
    'category',
    'confidence',
    'disposal_steps',
    'recycle_tips',
    'impact_fact',
  ],
};

// In-memory per-IP rate limiter
const rateLimitStore = new Map();

function checkRateLimit(req, res, next) {
  const forwarded = req.headers['x-forwarded-for'];
  const ip =
    typeof forwarded === 'string' && forwarded.length > 0
      ? forwarded.split(',')[0].trim()
      : req.ip || 'unknown';

  const now = Date.now();
  const entry = rateLimitStore.get(ip);

  if (!entry || now > entry.resetAt) {
    rateLimitStore.set(ip, { count: 1, resetAt: now + RATE_LIMIT_WINDOW_MS });
    return next();
  }

  if (entry.count >= RATE_LIMIT_MAX_REQUESTS) {
    return res.status(429).json({
      error: 'Terlalu banyak permintaan. Tunggu satu menit lalu coba lagi.',
    });
  }

  entry.count += 1;
  return next();
}

setInterval(() => {
  const now = Date.now();
  for (const [ip, entry] of rateLimitStore.entries()) {
    if (now > entry.resetAt) {
      rateLimitStore.delete(ip);
    }
  }
}, RATE_LIMIT_WINDOW_MS).unref();

async function withTimeout(promise, ms) {
  let timer;
  const timeoutPromise = new Promise((_, reject) => {
    timer = setTimeout(() => {
      reject(new Error('GEMINI_TIMEOUT: Batas waktu pemanggilan Gemini 20 detik terlampaui'));
    }, ms);
  });

  try {
    return await Promise.race([promise, timeoutPromise]);
  } finally {
    clearTimeout(timer);
  }
}

/**
 * Membuat klien Gemini dari environment.
 * - GEMINI_API_KEY → Gemini API biasa.
 * - Jika tidak ada, GOOGLE_CLOUD_PROJECT (+ GOOGLE_CLOUD_LOCATION, default "global") → Vertex AI
 *   dengan Application Default Credentials.
 */
function createGenAIClient() {
  const geminiKey = process.env.GEMINI_API_KEY;
  if (geminiKey) {
    return new GoogleGenAI({ apiKey: geminiKey });
  }

  const project = process.env.GOOGLE_CLOUD_PROJECT;
  if (!project) {
    throw new Error(
      'Kredensial Gemini belum diatur. Isi GEMINI_API_KEY, atau GOOGLE_CLOUD_PROJECT (dan GOOGLE_CLOUD_LOCATION) untuk Vertex AI.'
    );
  }

  return new GoogleGenAI({
    vertexai: true,
    project,
    location: process.env.GOOGLE_CLOUD_LOCATION || 'global',
  });
}

async function callGeminiOnce(ai, imageBase64, mimeType) {
  const response = await withTimeout(
    ai.models.generateContent({
      model: process.env.GEMINI_MODEL || 'gemini-3.8-flash',
      contents: {
        role: 'user',
        parts: [
          {
            inlineData: {
              mimeType,
              data: imageBase64,
            },
          },
          {
            text: 'Identifikasi sampah utama pada foto ini dan kembalikan hasilnya dalam format JSON sesuai skema.',
          },
        ],
      },
      config: {
        systemInstruction: SYSTEM_INSTRUCTION,
        temperature: 0.2,
        responseMimeType: 'application/json',
        responseSchema: RESPONSE_SCHEMA,
      },
    }),
    REQUEST_TIMEOUT_MS
  );

  const rawText = response.text;
  if (!rawText) {
    throw new Error('EMPTY_GEMINI_RESPONSE: Tidak ada teks yang dikembalikan oleh model Gemini');
  }

  const parsed = JSON.parse(stripJsonFences(rawText));
  return normalizeAndValidateResult(parsed);
}

export const app = express();
app.disable('x-powered-by');
app.set('trust proxy', 1);
app.use(express.json({ limit: '15mb' }));

// Health check endpoint
app.get('/api/health', (_req, res) => {
  res.status(200).json({ status: 'ok' });
});

// Classification endpoint
app.post('/api/classify', checkRateLimit, async (req, res) => {
  const validation = validateClassifyRequest(req.body);
  if (!validation.ok) {
    return res.status(400).json({ error: validation.error, detail: validation.detail });
  }
  const { imageBase64 } = req.body;
  const { mimeType } = validation;

  let ai;
  try {
    ai = createGenAIClient();
  } catch (initErr) {
    console.error('[PilahIn Server] Error inisialisasi Gemini client:', initErr);
    return res.status(500).json({
      error: 'Konfigurasi kredensial Gemini di server belum siap.',
      detail: initErr instanceof Error ? `${initErr.name}: ${initErr.message}` : String(initErr),
    });
  }

  let lastError;
  for (let attempt = 0; attempt <= MAX_RETRIES; attempt += 1) {
    try {
      const result = await callGeminiOnce(ai, imageBase64, mimeType);
      return res.status(200).json(result);
    } catch (err) {
      lastError = err;
      console.error(
        `[PilahIn Server Error] Percobaan ${attempt + 1}/${MAX_RETRIES + 1} gagal:`,
        err instanceof Error ? { name: err.name, message: err.message, stack: err.stack } : err
      );

      if (attempt < MAX_RETRIES) {
        await new Promise((resolve) => setTimeout(resolve, 600));
      }
    }
  }

  const errorMessage = lastError instanceof Error ? lastError.message : String(lastError);
  const errorDetail = lastError instanceof Error ? `${lastError.name}: ${lastError.message}` : String(lastError);

  if (errorMessage.includes('GEMINI_TIMEOUT')) {
    return res.status(504).json({
      error: 'Analisis foto melebihi batas waktu 20 detik. Silakan coba lagi.',
      detail: errorDetail,
    });
  }

  return res.status(502).json({
    error: 'Gagal menganalisis foto sampah. Silakan coba beberapa saat lagi.',
    detail: errorDetail,
  });
});

// Path /api/* yang tidak dikenal harus selalu JSON, bukan HTML dari fallback SPA.
app.use('/api', (_req, res) => {
  res.status(404).json({ error: 'Endpoint tidak ditemukan.' });
});

// Serve frontend static build on the same port
app.use(express.static(DIST_DIR));
app.use((req, res, next) => {
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    return next();
  }
  if (!fs.existsSync(INDEX_HTML)) {
    return res
      .status(404)
      .type('text/plain')
      .send('Frontend belum di-build. Jalankan "npm run build" di folder frontend, atau pakai endpoint /api/*.');
  }
  return res.sendFile(INDEX_HTML);
});

// Penanganan error terakhir: body JSON rusak / terlalu besar harus dijawab JSON.
// eslint-disable-next-line no-unused-vars
app.use((err, _req, res, next) => {
  if (res.headersSent) {
    return next(err);
  }
  if (err && err.type === 'entity.too.large') {
    return res.status(413).json({ error: 'Ukuran data melebihi batas yang diizinkan.' });
  }
  if (err && (err.type === 'entity.parse.failed' || err instanceof SyntaxError)) {
    return res.status(400).json({ error: 'Body permintaan bukan JSON yang valid.' });
  }
  console.error('[PilahIn Server] Error tak terduga:', err);
  return res.status(500).json({ error: 'Terjadi kesalahan pada server.' });
});

const isMainModule =
  Boolean(process.argv[1]) && pathToFileURL(path.resolve(process.argv[1])).href === import.meta.url;

if (isMainModule) {
  app.listen(PORT, () => {
    console.log(`[PilahIn Server] Siap di port ${PORT}`);
    console.log(`[PilahIn Server] Health check: http://localhost:${PORT}/api/health`);
  });
}
