import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {
  FALLBACK_FILE,
  PRICES_FILE,
  PRICE_BOUNDS_RP_PER_KG,
  PRICE_MATERIALS,
  WEIGHT_BOUNDS_G,
  getPricesForCity,
  normalizeCityId,
  normalizeSources,
  resolveCityPrices,
  validatePrice,
  validateWeight,
  writeJsonAtomic,
} from '../lib/prices.mjs';

// CATATAN: semua angka di berkas tes ini adalah FIXTURE uji, bukan data harga.

const src = (url = 'https://contoh.test/a', title = 'Contoh') => ({ title, url });
const entry = (overrides = {}) => ({ min: 2000, max: 3500, weight_g_per_item: 20, sources: [src()], ...overrides });

// ------------------------------------------------------------------- kota

test('normalizeCityId: kota yang didukung diterima, huruf besar dan spasi dirapikan', () => {
  assert.equal(normalizeCityId('surabaya'), 'surabaya');
  assert.equal(normalizeCityId('  Surabaya '), 'surabaya');
  assert.equal(normalizeCityId('SURABAYA'), 'surabaya');
});

test('normalizeCityId: tak dikenal, bukan string, atau berbahaya → null', () => {
  for (const bad of ['jakarta', '', ' ', '../etc', 'surabaya/../x', 'a'.repeat(100), null, undefined, 5, ['surabaya'], {}]) {
    assert.equal(normalizeCityId(bad), null, JSON.stringify(bad));
  }
});

// ---------------------------------------------------------------- sumber

test('normalizeSources: sumber valid diteruskan', () => {
  assert.deepEqual(normalizeSources([src('https://a.test/x', 'Judul')]), [{ title: 'Judul', url: 'https://a.test/x' }]);
});

test('normalizeSources: hanya http(s); skema berbahaya dan URL rusak dibuang', () => {
  const out = normalizeSources([
    src('javascript:alert(1)'),
    src('ftp://a.test/x'),
    src('file:///etc/passwd'),
    src('bukan url'),
    src(''),
    { title: 'x' },
    null,
    'teks',
    src('http://aman.test/'),
  ]);
  assert.deepEqual(out.map((s) => s.url), ['http://aman.test/']);
});

test('normalizeSources: URL kembar dibuang dan maksimal 5', () => {
  const dup = normalizeSources([src('https://a.test/x'), src('https://a.test/x', 'Lain')]);
  assert.equal(dup.length, 1);
  const many = normalizeSources(Array.from({ length: 12 }, (_, i) => src(`https://a.test/${i}`)));
  assert.equal(many.length, 5);
});

test('normalizeSources: judul kosong memakai nama host; judul panjang dipotong', () => {
  assert.equal(normalizeSources([{ title: '  ', url: 'https://detik.test/berita' }])[0].title, 'detik.test');
  assert.equal(normalizeSources([src('https://a.test/', 'J'.repeat(500))])[0].title.length, 120);
});

test('normalizeSources: bukan array → kosong', () => {
  for (const bad of [null, undefined, 'x', 5, {}]) assert.deepEqual(normalizeSources(bad), []);
});

// ----------------------------------------------------------- validatePrice

test('validatePrice: entri wajar diterima dan dinormalkan', () => {
  const r = validatePrice('pet', entry({ updated_at: '2026-12-13T03:00:00Z' }));
  assert.equal(r.ok, true);
  assert.equal(r.value.min, 2000);
  assert.equal(r.value.max, 3500);
  assert.equal(r.value.unit, 'kg');
  assert.equal(r.value.updated_at, '2026-12-13T03:00:00.000Z');
  assert.equal(r.value.sources.length, 1);
});

test('validatePrice: batas kewajaran berlaku tepat di tepinya untuk setiap bahan', () => {
  for (const material of PRICE_MATERIALS) {
    const [lo, hi] = PRICE_BOUNDS_RP_PER_KG[material];
    assert.equal(validatePrice(material, { min: lo, max: hi }).ok, true, `${material} tepat di batas`);
    assert.equal(validatePrice(material, { min: lo - 1, max: hi }).ok, false, `${material} di bawah batas`);
    assert.equal(validatePrice(material, { min: lo, max: hi + 1 }).ok, false, `${material} di atas batas`);
  }
});

test('validatePrice: min lebih besar dari max ditolak', () => {
  const r = validatePrice('pet', { min: 3000, max: 2000 });
  assert.equal(r.ok, false);
  assert.match(r.reason, /lebih besar/);
});

test('validatePrice: bukan angka, kosong, NaN, Infinity ditolak', () => {
  for (const bad of [null, undefined, '2000', NaN, Infinity, -Infinity, {}, []]) {
    assert.equal(validatePrice('pet', { min: bad, max: 3000 }).ok, false, `min=${String(bad)}`);
    assert.equal(validatePrice('pet', { min: 2000, max: bad }).ok, false, `max=${String(bad)}`);
  }
});

test('validatePrice: bahan tanpa harga ditolak', () => {
  for (const material of ['lainnya', 'none', 'titanium', undefined]) {
    assert.equal(validatePrice(material, { min: 2000, max: 3000 }).ok, false, String(material));
  }
});

test('validatePrice: bukan objek ditolak', () => {
  for (const bad of [null, undefined, 'x', 5]) assert.equal(validatePrice('pet', bad).ok, false);
});

test('validatePrice: requireSources mewajibkan minimal satu sumber valid', () => {
  assert.equal(validatePrice('pet', { min: 2000, max: 3000 }, { requireSources: true }).ok, false);
  assert.equal(validatePrice('pet', { min: 2000, max: 3000, sources: [src('javascript:1')] }, { requireSources: true }).ok, false);
  assert.equal(validatePrice('pet', { min: 2000, max: 3000, sources: [src()] }, { requireSources: true }).ok, true);
  assert.equal(validatePrice('pet', { min: 2000, max: 3000 }).ok, true, 'tanpa requireSources boleh tanpa sumber');
});

test('validatePrice: tanggal rusak menjadi null, bukan menggagalkan', () => {
  assert.equal(validatePrice('pet', entry({ updated_at: 'kemarin' })).value.updated_at, null);
});

test('validateWeight: dalam batas diterima, di luar batas atau bukan angka → null', () => {
  for (const material of PRICE_MATERIALS) {
    const [lo, hi] = WEIGHT_BOUNDS_G[material];
    assert.equal(validateWeight(material, lo), lo);
    assert.equal(validateWeight(material, hi), hi);
    assert.equal(validateWeight(material, lo - 0.5), null);
    assert.equal(validateWeight(material, hi + 1), null);
  }
  for (const bad of [null, undefined, '20', NaN, Infinity]) assert.equal(validateWeight('pet', bad), null);
  assert.equal(validateWeight('lainnya', 20), null);
});

// ------------------------------------------------------- resolveCityPrices

const file = (city, material, e) => ({ cities: { [city]: { [material]: e } } });

test('resolve: data skrip dipakai dan diberi label grounding', () => {
  const out = resolveCityPrices(file('surabaya', 'pet', entry()), null, 'surabaya');
  assert.equal(out.pet.origin, 'grounding');
  assert.equal(out.pet.min, 2000);
  assert.equal(out.pet.weight_g_per_item, 20);
});

test('resolve: cadangan manual dipakai jika data skrip tidak ada, diberi label manual', () => {
  const out = resolveCityPrices(null, file('surabaya', 'pet', entry()), 'surabaya');
  assert.equal(out.pet.origin, 'manual');
});

test('resolve: data skrip diutamakan atas cadangan manual', () => {
  const out = resolveCityPrices(
    file('surabaya', 'pet', entry({ min: 2000, max: 3000 })),
    file('surabaya', 'pet', entry({ min: 1000, max: 1500 })),
    'surabaya'
  );
  assert.equal(out.pet.min, 2000);
  assert.equal(out.pet.origin, 'grounding');
});

test('resolve: data skrip tidak valid jatuh ke cadangan manual yang valid', () => {
  const out = resolveCityPrices(
    file('surabaya', 'pet', entry({ min: 99999, max: 999999 })),
    file('surabaya', 'pet', entry({ min: 1000, max: 1500 })),
    'surabaya'
  );
  assert.equal(out.pet.min, 1000);
  assert.equal(out.pet.origin, 'manual');
});

test('resolve: keduanya tidak valid atau kosong → bahan tidak muncul', () => {
  assert.deepEqual(resolveCityPrices(null, null, 'surabaya'), {});
  assert.deepEqual(resolveCityPrices({}, {}, 'surabaya'), {});
  assert.deepEqual(
    resolveCityPrices(file('surabaya', 'pet', { min: null, max: null, weight_g_per_item: null, sources: [] }), null, 'surabaya'),
    {}
  );
});

test('resolve: berat dipilih terpisah dari harga', () => {
  const out = resolveCityPrices(
    file('surabaya', 'pet', { min: 2000, max: 3000, sources: [src()], weight_g_per_item: null }),
    file('surabaya', 'pet', { min: null, max: null, weight_g_per_item: 25 }),
    'surabaya'
  );
  assert.equal(out.pet.min, 2000);
  assert.equal(out.pet.origin, 'grounding');
  assert.equal(out.pet.weight_g_per_item, 25);
});

test('resolve: hanya berat tanpa harga → tidak muncul', () => {
  const out = resolveCityPrices(null, file('surabaya', 'pet', { min: null, max: null, weight_g_per_item: 25 }), 'surabaya');
  assert.deepEqual(out, {});
});

test('resolve: berat di luar batas diabaikan, harga tetap ada', () => {
  const out = resolveCityPrices(file('surabaya', 'pet', entry({ weight_g_per_item: 99999 })), null, 'surabaya');
  assert.equal(out.pet.weight_g_per_item, null);
  assert.equal(out.pet.min, 2000);
});

test('resolve: kota lain atau bahan tak dikenal tidak ikut', () => {
  const data = { cities: { surabaya: { pet: entry(), lainnya: entry(), titanium: entry() }, lain: { kardus: entry() } } };
  const out = resolveCityPrices(data, null, 'surabaya');
  assert.deepEqual(Object.keys(out), ['pet']);
});

test('resolve: bentuk rusak tidak melempar', () => {
  for (const bad of ['x', 5, [], { cities: 'x' }, { cities: { surabaya: 'x' } }, { cities: { surabaya: { pet: 'x' } } }]) {
    assert.doesNotThrow(() => resolveCityPrices(bad, bad, 'surabaya'));
  }
});

test('resolve: bidang tambahan di berkas tidak bocor ke hasil', () => {
  const out = resolveCityPrices(file('surabaya', 'pet', { ...entry(), rahasia: 'x', origin: 'palsu' }), null, 'surabaya');
  assert.deepEqual(Object.keys(out.pet).sort(), ['max', 'min', 'origin', 'sources', 'unit', 'updated_at', 'weight_g_per_item']);
  assert.equal(out.pet.origin, 'grounding', 'label tidak bisa dipalsukan lewat berkas');
});

// ------------------------------------------------------------- berkas

async function tempDir() {
  return fs.mkdtemp(path.join(os.tmpdir(), 'pilahin-prices-'));
}

test('getPricesForCity: tanpa berkas → prices kosong dan daftar kota ada', async () => {
  const dir = await tempDir();
  const r = await getPricesForCity('surabaya', { dir });
  assert.deepEqual(r.prices, {});
  assert.equal(r.city, 'surabaya');
  assert.deepEqual(r.cities, [{ id: 'surabaya', name: 'Surabaya' }]);
});

test('getPricesForCity: berkas rusak tidak melempar', async () => {
  const dir = await tempDir();
  await fs.writeFile(path.join(dir, PRICES_FILE), '{ bukan json');
  await fs.writeFile(path.join(dir, FALLBACK_FILE), '[1,2');
  const r = await getPricesForCity('surabaya', { dir });
  assert.deepEqual(r.prices, {});
});

test('getPricesForCity: menggabungkan skrip dan cadangan dari disk', async () => {
  const dir = await tempDir();
  await fs.writeFile(path.join(dir, PRICES_FILE), JSON.stringify(file('surabaya', 'pet', entry())));
  await fs.writeFile(path.join(dir, FALLBACK_FILE), JSON.stringify(file('surabaya', 'kardus', entry({ min: 500, max: 900 }))));
  const r = await getPricesForCity('surabaya', { dir });
  assert.deepEqual(Object.keys(r.prices).sort(), ['kardus', 'pet']);
  assert.equal(r.prices.pet.origin, 'grounding');
  assert.equal(r.prices.kardus.origin, 'manual');
});

test('berkas cadangan di repo terbaca dan memuat semua bahan untuk Surabaya', async () => {
  const real = JSON.parse(await fs.readFile(new URL('../data/prices.fallback.json', import.meta.url), 'utf8'));
  for (const m of PRICE_MATERIALS) assert.ok(m in real.cities.surabaya, `bahan ${m} hilang dari berkas cadangan`);
});

test('writeJsonAtomic: menulis JSON valid dan tidak meninggalkan berkas sementara', async () => {
  const dir = await tempDir();
  const target = path.join(dir, 'sub', 'x.json');
  await writeJsonAtomic(target, { a: 1, b: [2] });
  assert.deepEqual(JSON.parse(await fs.readFile(target, 'utf8')), { a: 1, b: [2] });
  assert.deepEqual(await fs.readdir(path.join(dir, 'sub')), ['x.json']);
});
