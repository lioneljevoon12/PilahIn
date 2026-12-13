// Data harga sampah daur ulang: validasi, penggabungan sumber data, dan pemuatan berkas.
//
// ATURAN PENTING: angka harga TIDAK PERNAH ditulis di kode. Harga hanya datang dari
//   (1) data/prices.json yang dibuat skrip `npm run prices:refresh` dari hasil pencarian
//       bersumber, atau
//   (2) data/prices.fallback.json yang diisi pemilik proyek secara manual.
// Angka di berkas ini hanya BATAS KEWAJARAN (penjaga dari data ngawur), bukan harga.

import fs from 'node:fs/promises';
import path from 'node:path';

/** Bahan yang punya harga. `lainnya` dan `none` sengaja tidak termasuk. */
export const PRICE_MATERIALS = [
  'pet',
  'hdpe',
  'pp',
  'ps',
  'ldpe_film',
  'kardus',
  'kertas',
  'kaleng_aluminium',
  'logam_lain',
  'kaca',
];

/** Kota yang didukung. Menambah kota cukup menambah baris di sini dan di berkas data. */
export const SUPPORTED_CITIES = [{ id: 'surabaya', name: 'Surabaya' }];
export const DEFAULT_CITY = 'surabaya';

/**
 * Batas kewajaran harga (Rp per kg) per bahan. Harga di luar rentang ini ditolak.
 * Ini penjaga terhadap angka ngawur dari model/pengetikan, bukan acuan harga.
 */
export const PRICE_BOUNDS_RP_PER_KG = {
  pet: [500, 15000],
  hdpe: [500, 15000],
  pp: [300, 10000],
  ps: [100, 5000],
  ldpe_film: [100, 8000],
  kardus: [200, 5000],
  kertas: [200, 6000],
  kaleng_aluminium: [2000, 30000],
  logam_lain: [500, 60000],
  kaca: [50, 3000],
};

/** Batas kewajaran berat satu benda tipikal (gram). Juga penjaga, bukan data. */
export const WEIGHT_BOUNDS_G = {
  pet: [5, 100],
  hdpe: [10, 300],
  pp: [2, 300],
  ps: [1, 100],
  ldpe_film: [1, 100],
  kardus: [20, 1500],
  kertas: [1, 500],
  kaleng_aluminium: [5, 100],
  logam_lain: [20, 5000],
  kaca: [50, 1500],
};

export const MAX_SOURCES = 5;
const MAX_SOURCE_TITLE_LENGTH = 120;

/** Mengembalikan id kota yang didukung, atau null. */
export function normalizeCityId(raw) {
  if (typeof raw !== 'string') return null;
  const id = raw.trim().toLowerCase();
  if (!/^[a-z0-9-]{1,40}$/.test(id)) return null;
  return SUPPORTED_CITIES.some((c) => c.id === id) ? id : null;
}

function isFiniteNumber(value) {
  return typeof value === 'number' && Number.isFinite(value);
}

function within(value, [lo, hi]) {
  return value >= lo && value <= hi;
}

/** Sumber: judul teks dan URL http(s) yang valid. Kembar (URL sama) dibuang. */
export function normalizeSources(raw) {
  if (!Array.isArray(raw)) return [];
  const seen = new Set();
  const out = [];
  for (const item of raw) {
    if (!item || typeof item !== 'object') continue;
    const url = typeof item.url === 'string' ? item.url.trim() : '';
    let parsed;
    try {
      parsed = new URL(url);
    } catch {
      continue;
    }
    if (parsed.protocol !== 'https:' && parsed.protocol !== 'http:') continue;
    if (seen.has(parsed.href)) continue;
    seen.add(parsed.href);

    const rawTitle = typeof item.title === 'string' ? item.title.replace(/\s+/g, ' ').trim() : '';
    const title = (rawTitle || parsed.hostname).slice(0, MAX_SOURCE_TITLE_LENGTH);
    out.push({ title, url: parsed.href });
    if (out.length >= MAX_SOURCES) break;
  }
  return out;
}

function normalizeDate(raw) {
  if (typeof raw !== 'string') return null;
  const time = Date.parse(raw);
  return Number.isNaN(time) ? null : new Date(time).toISOString();
}

/**
 * Memvalidasi bagian HARGA sebuah entri (min, max, tanggal, sumber).
 * @param {{requireSources?: boolean}} options  skrip pengisi mewajibkan sumber
 * @returns {{ ok: true, value: object } | { ok: false, reason: string }}
 */
export function validatePrice(material, entry, { requireSources = false } = {}) {
  const bounds = PRICE_BOUNDS_RP_PER_KG[material];
  if (!bounds) return { ok: false, reason: `bahan "${material}" tidak punya harga` };
  if (!entry || typeof entry !== 'object') return { ok: false, reason: 'entri bukan objek' };

  const { min, max } = entry;
  if (!isFiniteNumber(min) || !isFiniteNumber(max)) return { ok: false, reason: 'min/max kosong atau bukan angka' };
  if (min > max) return { ok: false, reason: `min (${min}) lebih besar dari max (${max})` };
  if (!within(min, bounds) || !within(max, bounds)) {
    return { ok: false, reason: `di luar batas kewajaran ${bounds[0]}-${bounds[1]} Rp/kg: ${min}-${max}` };
  }

  const sources = normalizeSources(entry.sources);
  if (requireSources && sources.length === 0) return { ok: false, reason: 'tanpa sumber' };

  return {
    ok: true,
    value: { min, max, unit: 'kg', updated_at: normalizeDate(entry.updated_at), sources },
  };
}

/** Memvalidasi berat tipikal satu benda. null berarti tidak ada. */
export function validateWeight(material, weight) {
  const bounds = WEIGHT_BOUNDS_G[material];
  if (!bounds || !isFiniteNumber(weight) || !within(weight, bounds)) return null;
  return weight;
}

/**
 * Menggabungkan data skrip ([primary]) dengan cadangan manual ([fallback]) untuk satu kota.
 * Harga diambil dari entri valid pertama (skrip lebih dulu); berat dipilih terpisah.
 * Entri tanpa harga valid tidak muncul sama sekali, jadi klien menyembunyikan kartunya.
 */
export function resolveCityPrices(primary, fallback, city) {
  const prices = {};
  for (const material of PRICE_MATERIALS) {
    const candidates = [
      { entry: primary?.cities?.[city]?.[material], origin: 'grounding' },
      { entry: fallback?.cities?.[city]?.[material], origin: 'manual' },
    ];

    let price = null;
    let weight = null;
    for (const { entry, origin } of candidates) {
      if (!entry) continue;
      if (price === null) {
        const checked = validatePrice(material, entry);
        if (checked.ok) price = { ...checked.value, origin };
      }
      if (weight === null) weight = validateWeight(material, entry.weight_g_per_item);
    }

    if (price) prices[material] = { ...price, weight_g_per_item: weight };
  }
  return prices;
}

/** Membaca satu berkas JSON. null jika tidak ada atau rusak (tidak melempar). */
export async function readJsonFile(file) {
  try {
    const parsed = JSON.parse(await fs.readFile(file, 'utf8'));
    return parsed && typeof parsed === 'object' ? parsed : null;
  } catch {
    return null;
  }
}

export const PRICES_FILE = 'prices.json';
export const FALLBACK_FILE = 'prices.fallback.json';

/** Respons untuk `GET /api/prices`. */
export async function getPricesForCity(city, { dir }) {
  const [primary, fallback] = await Promise.all([
    readJsonFile(path.join(dir, PRICES_FILE)),
    readJsonFile(path.join(dir, FALLBACK_FILE)),
  ]);
  return {
    city,
    cities: SUPPORTED_CITIES,
    prices: resolveCityPrices(primary, fallback, city),
  };
}

/** Menulis berkas JSON secara atomik (tulis ke berkas sementara lalu ganti nama). */
export async function writeJsonAtomic(file, data) {
  const tmp = `${file}.${process.pid}.tmp`;
  await fs.mkdir(path.dirname(file), { recursive: true });
  await fs.writeFile(tmp, `${JSON.stringify(data, null, 2)}\n`, 'utf8');
  await fs.rename(tmp, file);
}
