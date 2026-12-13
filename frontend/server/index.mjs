import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import express from 'express';
import {
  AUDIT_RESPONSE_SCHEMA,
  AUDIT_SYSTEM_INSTRUCTION,
  normalizeAudit,
  validateAuditRequest,
} from './lib/audit.mjs';
import { createGenAIClient } from './lib/genai-client.mjs';
import { DEFAULT_CITY, SUPPORTED_CITIES, getPricesForCity, normalizeCityId } from './lib/prices.mjs';
import {
  TEXT_SYSTEM_INSTRUCTION,
  buildClarificationPrompt,
  buildResponseSchema,
  buildSystemInstruction,
  buildTextPrompt,
} from './lib/gemini-config.mjs';
import {
  applyFollowUpPolicy,
  normalizeAndValidateResult,
  stripJsonFences,
  stripResinCode,
  validateClarification,
  validateClassifyRequest,
  validateClassifyTextRequest,
} from './lib/validation.mjs';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const DIST_DIR = path.resolve(__dirname, '../dist');

/** Folder data harga. Bisa diganti lewat env PRICES_DIR (dipakai di tes). */
const pricesDir = () => process.env.PRICES_DIR || path.join(__dirname, 'data');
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

/** Hanya untuk tes: mengosongkan penghitung pembatas laju. */
export function resetRateLimitForTests() {
  rateLimitStore.clear();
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

// Pabrik klien Gemini. Bisa diganti di tes agar perilaku endpoint teruji tanpa memanggil model.
let clientFactory = createGenAIClient;

/** Hanya untuk tes: mengganti pabrik klien Gemini. Tanpa argumen mengembalikan yang asli. */
export function setGenAIClientFactoryForTests(factory) {
  clientFactory = factory || createGenAIClient;
}

async function callGeminiOnce(
  ai,
  { parts, systemInstruction, responseSchema, normalize = normalizeAndValidateResult }
) {
  const response = await withTimeout(
    ai.models.generateContent({
      model: process.env.GEMINI_MODEL || 'gemini-3.8-flash',
      contents: { role: 'user', parts },
      config: {
        systemInstruction,
        temperature: 0.2,
        responseMimeType: 'application/json',
        responseSchema,
      },
    }),
    REQUEST_TIMEOUT_MS
  );

  const rawText = response.text;
  if (!rawText) {
    throw new Error('EMPTY_GEMINI_RESPONSE: Tidak ada teks yang dikembalikan oleh model Gemini');
  }

  const parsed = JSON.parse(stripJsonFences(rawText));
  return normalize(parsed);
}

/**
 * Menjalankan klasifikasi ke Gemini (dengan satu kali retry) lalu menjawab request.
 * Dipakai bersama oleh jalur foto dan jalur teks.
 *
 * @param res            respons Express
 * @param options.parts  bagian isi pesan untuk Gemini
 * @param options.systemInstruction  instruksi sistem
 * @param options.postProcess        (opsional) penyesuaian hasil sebelum dikirim
 * @param options.normalize          (opsional) validator hasil model; bawaan: klasifikasi satu benda
 * @param options.finalize           (opsional) langkah terakhir sebelum dikirim; bawaan: kebijakan
 *                                   follow_up. Audit memakai identitas karena tidak punya follow_up.
 */
async function respondWithClassification(
  res,
  { parts, systemInstruction, responseSchema, postProcess, followUp = {}, normalize, finalize }
) {
  let ai;
  try {
    ai = clientFactory();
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
      const result = await callGeminiOnce(ai, { parts, systemInstruction, responseSchema, normalize });
      const processed = postProcess ? postProcess(result) : result;
      // Kebijakan follow_up selalu terakhir, apa pun jalurnya: tanpa permintaan, field dihapus.
      const finished = finalize ? finalize(processed) : applyFollowUpPolicy(processed, followUp);
      return res.status(200).json(finished);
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
      error: 'Analisis melebihi batas waktu 20 detik. Silakan coba lagi.',
      detail: errorDetail,
    });
  }

  return res.status(502).json({
    error: 'Gagal menganalisis sampah. Silakan coba beberapa saat lagi.',
    detail: errorDetail,
  });
}

export const app = express();
app.disable('x-powered-by');
app.set('trust proxy', 1);
app.use(express.json({ limit: '15mb' }));

// Health check endpoint
app.get('/api/health', (_req, res) => {
  res.status(200).json({ status: 'ok' });
});

// Klasifikasi dari foto.
//
// Opsional: `allowFollowUp: true` mengizinkan satu pertanyaan klarifikasi (klien baru saja;
// klien lama tidak mengirimnya sehingga tidak pernah melihat field follow_up), dan
// `clarification: { question, answer }` menandai putaran kedua yang wajib berakhir final.
app.post('/api/classify', checkRateLimit, async (req, res) => {
  const validation = validateClassifyRequest(req.body);
  if (!validation.ok) {
    return res.status(400).json({ error: validation.error, detail: validation.detail });
  }

  const clarificationCheck = validateClarification(req.body.clarification);
  if (!clarificationCheck.ok) {
    return res
      .status(400)
      .json({ error: clarificationCheck.error, detail: clarificationCheck.detail });
  }

  const allowFollowUp = req.body.allowFollowUp === true;
  const clarification = clarificationCheck.clarification;
  const mode = { allowFollowUp, clarified: clarification !== null };

  const parts = [
    { inlineData: { mimeType: validation.mimeType, data: req.body.imageBase64 } },
    {
      text: 'Identifikasi sampah utama pada foto ini dan kembalikan hasilnya dalam format JSON sesuai skema.',
    },
  ];
  if (clarification) {
    parts.push({ text: buildClarificationPrompt(clarification) });
  }

  return respondWithClassification(res, {
    parts,
    systemInstruction: buildSystemInstruction(mode),
    responseSchema: buildResponseSchema(mode),
    followUp: mode,
  });
});

// Klasifikasi dari teks (tanpa foto). Memakai pembatas laju yang sama dengan jalur foto.
app.post('/api/classify-text', checkRateLimit, async (req, res) => {
  const validation = validateClassifyTextRequest(req.body);
  if (!validation.ok) {
    return res.status(400).json({ error: validation.error, detail: validation.detail });
  }

  return respondWithClassification(res, {
    parts: [{ text: buildTextPrompt(validation.text) }],
    systemInstruction: TEXT_SYSTEM_INSTRUCTION,
    responseSchema: buildResponseSchema(),
    // Tanpa foto, kode resin tidak mungkin terbaca, jadi tidak boleh ada.
    postProcess: stripResinCode,
  });
});

// Audit isi tong sampah: daftar benda yang terlihat jelas pada satu foto (maks 8), dengan
// penanda benda yang tidak cocok dengan jenis kantong yang dinyatakan pengguna.
// Penanda `misplaced` dihitung di server dari kategori benda, bukan diambil dari model, dan
// jenis kantong tidak dikirim ke model. Tanpa pertanyaan lanjutan. Pembatas laju sama.
app.post('/api/audit', checkRateLimit, async (req, res) => {
  const validation = validateAuditRequest(req.body);
  if (!validation.ok) {
    return res.status(400).json({ error: validation.error, detail: validation.detail });
  }

  const { declaredBin } = validation;
  return respondWithClassification(res, {
    parts: [
      { inlineData: { mimeType: validation.mimeType, data: req.body.imageBase64 } },
      {
        text: 'Daftar benda sampah yang terlihat jelas pada foto ini dan kembalikan hasilnya dalam format JSON sesuai skema.',
      },
    ],
    systemInstruction: AUDIT_SYSTEM_INSTRUCTION,
    responseSchema: AUDIT_RESPONSE_SCHEMA,
    normalize: (payload) => normalizeAudit(payload, declaredBin),
    finalize: (result) => result,
  });
});

// Harga sampah daur ulang per bahan untuk satu kota. Publik (hanya membaca berkas data).
// Data berasal dari skrip pengisi (prices.json) atau cadangan manual (prices.fallback.json);
// bahan tanpa harga valid tidak muncul di `prices`, sehingga klien menyembunyikan kartunya.
app.get('/api/prices', async (req, res) => {
  const requested = req.query.city;
  const city = requested === undefined ? DEFAULT_CITY : normalizeCityId(String(requested));
  if (!city) {
    return res.status(404).json({ error: 'Kota tidak tersedia.', cities: SUPPORTED_CITIES });
  }

  try {
    const body = await getPricesForCity(city, { dir: pricesDir() });
    res.set('Cache-Control', 'public, max-age=300');
    return res.status(200).json(body);
  } catch (err) {
    console.error('[PilahIn Server] Gagal membaca data harga:', err);
    return res.status(500).json({ error: 'Data harga tidak dapat dibaca.' });
  }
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
