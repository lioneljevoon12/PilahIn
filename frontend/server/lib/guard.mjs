// Penjaga endpoint AI: verifikasi identitas (Firebase Auth + App Check), batas laju per menit,
// dan kuota harian. Semua endpoint yang memanggil Gemini (berbiaya) lewat sini.
//
// Urutan middleware: verifyAuth → rateLimit (kunci uid, cadangan IP) → handler.
//
// Aturan penting:
// - REQUIRE_AUTH tidak true (bawaan): TIDAK ada verifikasi sama sekali, perilaku persis seperti
//   sebelum Fase 7 (kunci laju = IP). Klien web lama tidak terpengaruh.
// - Token (ID token maupun App Check) tidak pernah dicatat di log. Yang boleh dicatat hanya
//   hash singkat dari uid.
// - Penghitung ada di memori: hilang saat server restart dan tidak dibagi antar instance.

import crypto from 'node:crypto';

export const DEFAULT_RATE_LIMIT_PER_MIN = 20;
export const DEFAULT_DAILY_QUOTA_PER_UID = 150;
export const RATE_LIMIT_WINDOW_MS = 60 * 1000;

export const UNAUTHORIZED_MESSAGE = 'Tidak bisa memverifikasi aplikasi. Coba lagi nanti.';
export const RATE_LIMIT_MESSAGE = 'Terlalu banyak permintaan. Tunggu satu menit lalu coba lagi.';

function positiveInt(raw, fallback) {
  if (raw === undefined || raw === null || raw === '') return fallback;
  const n = Number(raw);
  return Number.isInteger(n) && n > 0 ? n : fallback;
}

/**
 * Membaca konfigurasi dari environment. Dibaca setiap permintaan (murah), supaya tes dan
 * operator bisa mengubahnya tanpa memulai ulang modul.
 */
export function readGuardConfig(env = process.env) {
  return {
    requireAuth: env.REQUIRE_AUTH === 'true',
    appCheckEnforce: env.APPCHECK_ENFORCE === 'true',
    rateLimitPerMin: positiveInt(env.RATE_LIMIT_PER_MIN, DEFAULT_RATE_LIMIT_PER_MIN),
    dailyQuotaPerUid: positiveInt(env.DAILY_QUOTA_PER_UID, DEFAULT_DAILY_QUOTA_PER_UID),
    projectId: env.FIREBASE_PROJECT_ID || env.GOOGLE_CLOUD_PROJECT || '',
  };
}

/** Mengambil token dari header `Authorization: Bearer <token>`. `null` jika tidak ada/salah bentuk. */
export function extractBearerToken(header) {
  if (typeof header !== 'string') return null;
  const match = header.match(/^Bearer\s+(\S+)\s*$/i);
  return match ? match[1] : null;
}

function singleHeader(value) {
  if (typeof value === 'string') return value.trim() || null;
  return null;
}

/** Hash singkat uid untuk log. Bukan uid asli. */
export function hashUid(uid) {
  return crypto.createHash('sha256').update(String(uid)).digest('hex').slice(0, 8);
}

function clientIp(req) {
  const forwarded = req.headers['x-forwarded-for'];
  return typeof forwarded === 'string' && forwarded.length > 0
    ? forwarded.split(',')[0].trim()
    : req.ip || 'unknown';
}

function utcDay(ms) {
  return new Date(ms).toISOString().slice(0, 10);
}

let cachedVerifiers;

/**
 * Verifikator Firebase bawaan, dibuat malas (firebase-admin baru dimuat bila REQUIRE_AUTH=true).
 * Memakai Application Default Credentials bila tersedia; selain itu hanya Project ID.
 */
export async function defaultGetVerifiers(config) {
  if (!config.projectId) {
    throw new Error('FIREBASE_PROJECT_ID belum diatur');
  }
  if (!cachedVerifiers) {
    cachedVerifiers = (async () => {
      const { getApps, initializeApp } = await import('firebase-admin/app');
      const { getAuth } = await import('firebase-admin/auth');
      const { getAppCheck } = await import('firebase-admin/app-check');
      const app = getApps()[0] ?? initializeApp({ projectId: config.projectId });
      return {
        async verifyIdToken(token) {
          const decoded = await getAuth(app).verifyIdToken(token);
          return { uid: decoded.uid };
        },
        async verifyAppCheck(token) {
          await getAppCheck(app).verifyToken(token);
        },
      };
    })().catch((err) => {
      cachedVerifiers = undefined; // izinkan percobaan ulang pada permintaan berikutnya
      throw err;
    });
  }
  return cachedVerifiers;
}

/**
 * Membuat penjaga. Semua ketergantungan bisa diganti (untuk tes):
 * - getConfig: () => konfigurasi
 * - getVerifiers: async (config) => { verifyIdToken(token) → {uid}, verifyAppCheck(token) }
 * - now: () => ms
 * - log: (pesan) => void   (TIDAK pernah menerima token)
 */
export function createGuard({
  getConfig = () => readGuardConfig(),
  getVerifiers = defaultGetVerifiers,
  now = () => Date.now(),
  log = (message) => console.warn(message),
} = {}) {
  const rateStore = new Map(); // kunci → { count, resetAt }
  const quotaStore = new Map(); // uid → { day, count }

  function deny(res) {
    return res.status(401).json({ error: UNAUTHORIZED_MESSAGE, code: 'unauthorized' });
  }

  async function verifyAuth(req, res, next) {
    req.auth = null;
    const config = getConfig();
    if (!config.requireAuth) return next();

    const idToken = extractBearerToken(req.headers.authorization);
    if (!idToken) return deny(res);

    let verifiers;
    try {
      verifiers = await getVerifiers(config);
    } catch (err) {
      log(`[auth] Verifikator belum siap: ${err instanceof Error ? err.message : 'galat tak dikenal'}`);
      return res.status(500).json({
        error: 'Konfigurasi autentikasi di server belum siap.',
        code: 'auth_not_configured',
      });
    }

    let uid;
    try {
      const verified = await verifiers.verifyIdToken(idToken);
      uid = verified && verified.uid;
    } catch {
      log('[auth] ID token ditolak');
      return deny(res);
    }
    if (typeof uid !== 'string' || uid.length === 0) return deny(res);

    const appCheckToken = singleHeader(req.headers['x-firebase-appcheck']);
    let appCheckOk = false;
    if (appCheckToken) {
      try {
        await verifiers.verifyAppCheck(appCheckToken);
        appCheckOk = true;
      } catch {
        appCheckOk = false;
      }
    }
    if (!appCheckOk) {
      log(
        `[appcheck] ${appCheckToken ? 'token tidak valid' : 'token tidak ada'} ` +
          `uid=${hashUid(uid)} enforce=${config.appCheckEnforce}`
      );
      if (config.appCheckEnforce) return deny(res);
    }

    req.auth = { uid };
    return next();
  }

  function rateLimit(req, res, next) {
    const config = getConfig();
    const t = now();
    const uid = req.auth && req.auth.uid;
    const key = uid ? `uid:${uid}` : `ip:${clientIp(req)}`;

    const entry = rateStore.get(key);
    if (!entry || t > entry.resetAt) {
      rateStore.set(key, { count: 1, resetAt: t + RATE_LIMIT_WINDOW_MS });
    } else if (entry.count >= config.rateLimitPerMin) {
      return res.status(429).json({ error: RATE_LIMIT_MESSAGE, code: 'rate_limit' });
    } else {
      entry.count += 1;
    }

    // Kuota harian hanya untuk pengguna yang teridentifikasi.
    if (uid) {
      const day = utcDay(t);
      const quota = quotaStore.get(uid);
      if (!quota || quota.day !== day) {
        quotaStore.set(uid, { day, count: 1 });
      } else if (quota.count >= config.dailyQuotaPerUid) {
        return res.status(429).json({
          error: `Batas pemakaian harian (${config.dailyQuotaPerUid} permintaan) sudah tercapai. Coba lagi besok.`,
          code: 'daily_quota',
        });
      } else {
        quota.count += 1;
      }
    }

    return next();
  }

  /** Hanya untuk tes: mengosongkan semua penghitung. */
  function reset() {
    rateStore.clear();
    quotaStore.clear();
  }

  // Membuang entri yang sudah kedaluwarsa agar memori tidak membengkak.
  const sweeper = setInterval(() => {
    const t = now();
    for (const [key, entry] of rateStore.entries()) {
      if (t > entry.resetAt) rateStore.delete(key);
    }
    const today = utcDay(t);
    for (const [uid, quota] of quotaStore.entries()) {
      if (quota.day !== today) quotaStore.delete(uid);
    }
  }, RATE_LIMIT_WINDOW_MS);
  sweeper.unref();

  return { verifyAuth, rateLimit, reset };
}
