import express from 'express';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { GoogleGenAI, Type } from '@google/genai';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const DIST_DIR = path.resolve(__dirname, '../dist');

const PORT = Number(process.env.PORT) || 8080;
const REQUEST_TIMEOUT_MS = 20000;
const MAX_RETRIES = 1;
const RATE_LIMIT_WINDOW_MS = 60 * 1000;
const RATE_LIMIT_MAX_REQUESTS = 20;

const ALLOWED_MIME_TYPES = new Set(['image/jpeg', 'image/png', 'image/webp']);
const VALID_CATEGORIES = new Set(['organik', 'anorganik', 'b3', 'residu', 'tidak_yakin']);
const VALID_CONFIDENCES = new Set(['tinggi', 'sedang', 'rendah']);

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

function stripJsonFences(raw) {
  const trimmed = String(raw || '').trim();
  const match = trimmed.match(/^```(?:json)?\s*([\s\S]*?)\s*```$/i);
  if (match && match[1]) {
    return match[1].trim();
  }
  const first = trimmed.indexOf('{');
  const last = trimmed.lastIndexOf('}');
  if (first !== -1 && last > first) {
    return trimmed.slice(first, last + 1);
  }
  return trimmed;
}

function normalizeAndValidateResult(payload) {
  if (!payload || typeof payload !== 'object') {
    throw new Error('INVALID_JSON_PAYLOAD: Hasil respons model bukan objek JSON valid');
  }

  const itemName = typeof payload.item_name === 'string' ? payload.item_name.trim() : '';
  const category =
    typeof payload.category === 'string' ? payload.category.trim().toLowerCase() : '';
  const rawConfidence =
    typeof payload.confidence === 'string' ? payload.confidence.trim().toLowerCase() : '';
  const impactFact =
    typeof payload.impact_fact === 'string' ? payload.impact_fact.trim() : '';

  if (!itemName || !VALID_CATEGORIES.has(category)) {
    throw new Error(
      `INVALID_JSON_FIELDS: item_name="${itemName}", category="${category}" (wajib: ${Array.from(
        VALID_CATEGORIES
      ).join(', ')})`
    );
  }

  const confidence = VALID_CONFIDENCES.has(rawConfidence) ? rawConfidence : 'sedang';

  const disposalSteps = Array.isArray(payload.disposal_steps)
    ? payload.disposal_steps
        .filter((s) => typeof s === 'string' && s.trim().length > 0)
        .map((s) => s.trim())
        .slice(0, 4)
    : [];

  const recycleTips = Array.isArray(payload.recycle_tips)
    ? payload.recycle_tips
        .filter((s) => typeof s === 'string' && s.trim().length > 0)
        .map((s) => s.trim())
        .slice(0, 3)
    : [];

  return {
    item_name: itemName,
    category,
    confidence,
    disposal_steps:
      disposalSteps.length > 0
        ? disposalSteps
        : [
            'Pisahkan benda ini dari jenis sampah lain.',
            'Buang ke wadah sampah yang sesuai dengan kategorinya.',
          ],
    recycle_tips: recycleTips,
    impact_fact:
      impactFact ||
      'Memilah sampah dari rumah membantu menekan jumlah sampah yang berakhir di TPA.',
  };
}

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

function createGenAIClient() {
  const geminiKey = process.env.GEMINI_API_KEY;
  if (geminiKey) {
    return new GoogleGenAI({ apiKey: geminiKey });
  }
  return new GoogleGenAI({
    vertexai: true,
    project: process.env.GOOGLE_CLOUD_PROJECT || 'gdp-event-yi5x6h',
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

const app = express();
app.disable('x-powered-by');
app.set('trust proxy', 1);
app.use(express.json({ limit: '15mb' }));

// Health check endpoint
app.get('/api/health', (_req, res) => {
  res.status(200).json({ status: 'ok' });
});

// Classification endpoint
app.post('/api/classify', checkRateLimit, async (req, res) => {
  const { imageBase64, mimeType } = req.body || {};

  if (
    typeof imageBase64 !== 'string' ||
    imageBase64.length < 32 ||
    typeof mimeType !== 'string' ||
    !ALLOWED_MIME_TYPES.has(mimeType.toLowerCase())
  ) {
    return res.status(400).json({
      error: 'Data foto tidak valid. Gunakan gambar JPG, PNG, atau WebP.',
      detail: `MimeType: ${mimeType || 'kosong'}, Ukuran base64: ${imageBase64?.length || 0}`,
    });
  }

  const estimatedBytes = Math.floor((imageBase64.length * 3) / 4);
  if (estimatedBytes > 10 * 1024 * 1024) {
    return res.status(400).json({
      error: 'Ukuran foto melebihi batas maksimal 10 MB.',
      detail: `Ukuran: ${(estimatedBytes / (1024 * 1024)).toFixed(2)} MB`,
    });
  }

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
      const result = await callGeminiOnce(ai, imageBase64, mimeType.toLowerCase());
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

// Serve frontend static build on the same port
app.use(express.static(DIST_DIR));
app.get('*', (_req, res) => {
  res.sendFile(path.join(DIST_DIR, 'index.html'));
});

app.listen(PORT, () => {
  console.log(`[PilahIn Server] Siap di port ${PORT}`);
  console.log(`[PilahIn Server] Health check: http://localhost:${PORT}/api/health`);
});
