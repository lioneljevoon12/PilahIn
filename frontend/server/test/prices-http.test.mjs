import test, { before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { app } from '../index.mjs';

// CATATAN: angka di berkas tes ini adalah FIXTURE uji, bukan data harga.

let server;
let base;
let dir;

const src = { title: 'Contoh', url: 'https://contoh.test/a' };
const write = (name, data) => fs.writeFile(path.join(dir, name), typeof data === 'string' ? data : JSON.stringify(data));

before(async () => {
  await new Promise((resolve) => {
    server = app.listen(0, '127.0.0.1', resolve);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  delete process.env.PRICES_DIR;
  await new Promise((resolve) => server.close(resolve));
});

beforeEach(async () => {
  dir = await fs.mkdtemp(path.join(os.tmpdir(), 'pilahin-http-'));
  process.env.PRICES_DIR = dir;
});

test('GET /api/prices tanpa data → 200 dengan prices kosong dan daftar kota', async () => {
  const res = await fetch(`${base}/api/prices?city=surabaya`);
  assert.equal(res.status, 200);
  assert.match(res.headers.get('content-type') || '', /application\/json/);
  assert.deepEqual(await res.json(), {
    city: 'surabaya',
    cities: [{ id: 'surabaya', name: 'Surabaya' }],
    prices: {},
  });
});

test('GET /api/prices tanpa parameter city memakai kota bawaan', async () => {
  const body = await (await fetch(`${base}/api/prices`)).json();
  assert.equal(body.city, 'surabaya');
});

test('GET /api/prices menyajikan data valid beserta sumber dan label asal', async () => {
  await write('prices.json', { cities: { surabaya: { pet: { min: 2000, max: 3500, weight_g_per_item: 20, updated_at: '2026-12-10T00:00:00Z', sources: [src] } } } });
  await write('prices.fallback.json', { cities: { surabaya: { kardus: { min: 500, max: 900, sources: [] } } } });

  const body = await (await fetch(`${base}/api/prices?city=surabaya`)).json();
  assert.deepEqual(Object.keys(body.prices).sort(), ['kardus', 'pet']);
  assert.equal(body.prices.pet.origin, 'grounding');
  assert.equal(body.prices.pet.updated_at, '2026-12-10T00:00:00.000Z');
  assert.deepEqual(body.prices.pet.sources, [src]);
  assert.equal(body.prices.kardus.origin, 'manual');
  assert.equal(body.prices.kardus.weight_g_per_item, null);
});

test('GET /api/prices membuang entri yang tidak valid dan tidak membocorkan bidang lain', async () => {
  await write('prices.json', {
    _petunjuk: 'rahasia',
    cities: { surabaya: { pet: { min: 99999, max: 999999 }, kaca: { min: 100, max: 400, secret: 'x', sources: [] } } },
  });
  const text = await (await fetch(`${base}/api/prices`)).text();
  const body = JSON.parse(text);
  assert.deepEqual(Object.keys(body.prices), ['kaca']);
  assert.ok(!text.includes('rahasia') && !text.includes('secret'));
});

test('GET /api/prices dengan berkas rusak tetap 200', async () => {
  await write('prices.json', '{ rusak');
  await write('prices.fallback.json', '[');
  const res = await fetch(`${base}/api/prices`);
  assert.equal(res.status, 200);
  assert.deepEqual((await res.json()).prices, {});
});

test('GET /api/prices kota tak dikenal → 404 JSON dengan daftar kota', async () => {
  const res = await fetch(`${base}/api/prices?city=atlantis`);
  assert.equal(res.status, 404);
  assert.match(res.headers.get('content-type') || '', /application\/json/);
  const body = await res.json();
  assert.match(body.error, /Kota tidak tersedia/);
  assert.deepEqual(body.cities, [{ id: 'surabaya', name: 'Surabaya' }]);
});

test('GET /api/prices menolak parameter berbahaya atau ganda', async () => {
  for (const q of ['city=../../etc/passwd', 'city=surabaya&city=jakarta', 'city=', 'city=%00']) {
    const res = await fetch(`${base}/api/prices?${q}`);
    assert.equal(res.status, 404, q);
  }
});

test('GET /api/prices mengabaikan nama parameter lain dan memakai kota bawaan', async () => {
  const res = await fetch(`${base}/api/prices?kota=jakarta&city[]=x`);
  assert.equal(res.status, 200);
  assert.equal((await res.json()).city, 'surabaya');
});

test('GET /api/prices huruf besar pada kota diterima', async () => {
  const res = await fetch(`${base}/api/prices?city=Surabaya`);
  assert.equal(res.status, 200);
  assert.equal((await res.json()).city, 'surabaya');
});

test('GET /api/prices boleh di-cache sebentar oleh klien', async () => {
  const res = await fetch(`${base}/api/prices`);
  assert.match(res.headers.get('cache-control') || '', /max-age=\d+/);
});
