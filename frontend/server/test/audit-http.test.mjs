import test, { before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { app, resetRateLimitForTests, setGenAIClientFactoryForTests } from '../index.mjs';
import { AUDIT_RESPONSE_SCHEMA, AUDIT_SYSTEM_INSTRUCTION } from '../lib/audit.mjs';

// Tes end-to-end /api/audit dengan Gemini palsu: memeriksa apa yang DIKIRIM ke model
// dan apa yang DIKEMBALIKAN ke klien. Pembatas laju direset sebelum tiap tes.

let server;
let base;
let modelPayload;
let modelCalls;
let modelBehavior;

const it = (overrides = {}) => ({
  item_name: 'Botol plastik',
  category: 'anorganik',
  material: 'pet',
  note: '',
  ...overrides,
});

before(async () => {
  setGenAIClientFactoryForTests(() => ({
    models: {
      generateContent: async (request) => {
        modelCalls.push(request);
        if (modelBehavior) return modelBehavior(request);
        return { text: JSON.stringify(modelPayload) };
      },
    },
  }));
  await new Promise((resolve) => {
    server = app.listen(0, '127.0.0.1', resolve);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  setGenAIClientFactoryForTests(null);
  await new Promise((resolve) => server.close(resolve));
});

beforeEach(() => {
  resetRateLimitForTests();
  modelPayload = { items: [it()], summary: 'Satu botol plastik.' };
  modelCalls = [];
  modelBehavior = null;
});

const audit = (extra = {}, raw) =>
  fetch(`${base}/api/audit`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: raw ?? JSON.stringify({ imageBase64: 'A'.repeat(64), mimeType: 'image/jpeg', ...extra }),
  });

const lastCall = () => modelCalls[modelCalls.length - 1];

// ------------------------------------------------------------------ permintaan

test('permintaan valid: 200 dengan bentuk respons sesuai kontrak', async () => {
  const res = await audit();
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.deepEqual(Object.keys(body).sort(), ['declared_bin', 'items', 'misplaced', 'summary']);
  assert.equal(body.declared_bin, null);
  assert.deepEqual(body.misplaced, []);
  assert.equal(body.items[0].item_name, 'Botol plastik');
});

test('respons audit tidak pernah memuat follow_up', async () => {
  modelPayload = { items: [it()], summary: 's', follow_up: { question: 'x', options: ['a', 'b'] } };
  const body = await (await audit({ allowFollowUp: true })).json();
  assert.equal('follow_up' in body, false);
});

test('foto tidak valid: 400 tanpa memanggil model', async () => {
  const res = await audit({ imageBase64: 'abc' });
  assert.equal(res.status, 400);
  assert.equal(modelCalls.length, 0);
});

test('mime tidak didukung: 400', async () => {
  const res = await audit({ mimeType: 'image/gif' });
  assert.equal(res.status, 400);
  assert.equal(modelCalls.length, 0);
});

test('declaredBin tidak dikenal: 400 tanpa memanggil model', async () => {
  const res = await audit({ declaredBin: 'plastik' });
  assert.equal(res.status, 400);
  assert.match((await res.json()).error, /Jenis kantong tidak valid/);
  assert.equal(modelCalls.length, 0);
});

test('body bukan JSON: ditangani sebagai error biasa, server tetap hidup', async () => {
  const res = await audit({}, '{rusak');
  assert.ok(res.status >= 400 && res.status < 500);
  assert.equal((await fetch(`${base}/api/health`)).status, 200);
});

// ------------------------------------------------------------------ yang dikirim ke model

test('model menerima foto, instruksi audit, dan schema audit', async () => {
  await audit();
  assert.equal(modelCalls.length, 1);
  const call = lastCall();
  assert.equal(call.config.systemInstruction, AUDIT_SYSTEM_INSTRUCTION);
  assert.equal(call.config.responseSchema, AUDIT_RESPONSE_SCHEMA);
  assert.equal(call.contents.parts[0].inlineData.mimeType, 'image/jpeg');
  assert.equal(call.contents.parts[0].inlineData.data, 'A'.repeat(64));
});

test('jenis kantong TIDAK dikirim ke model (tidak ada permukaan injeksi)', async () => {
  await audit({ declaredBin: 'organik' });
  const sent = JSON.stringify(lastCall());
  assert.equal(sent.includes('declaredBin'), false);
  assert.equal(sent.includes('"organik"') && /declared/i.test(sent), false);
  const texts = lastCall().contents.parts.filter((p) => typeof p.text === 'string').map((p) => p.text);
  for (const t of texts) assert.equal(/kantong (organik|anorganik|residu)/i.test(t), false);
});

test('audit tidak memakai pertanyaan lanjutan di prompt maupun schema', async () => {
  await audit({ allowFollowUp: true });
  const call = lastCall();
  assert.equal(/follow_up|klarifikasi/i.test(call.config.systemInstruction), false);
  assert.equal('follow_up' in call.config.responseSchema.properties, false);
});

// ------------------------------------------------------------------ kriteria penerimaan

test('kantong organik: botol plastik dan baterai salah tempat, baterai tetap b3', async () => {
  modelPayload = {
    items: [
      it({ item_name: 'Kulit pisang', category: 'organik', material: 'none' }),
      it({ item_name: 'Botol plastik', category: 'anorganik', material: 'pet' }),
      it({ item_name: 'Baterai bekas', category: 'b3', material: 'none', note: 'Bawa ke titik pengumpulan B3.' }),
    ],
    summary: 'Sisa makanan, botol, dan baterai.',
  };
  const body = await (await audit({ declaredBin: 'organik' })).json();
  assert.equal(body.declared_bin, 'organik');
  assert.deepEqual(body.misplaced, [1, 2]);
  assert.equal(body.items[2].category, 'b3');
  assert.match(body.items[2].note, /B3/);
});

test('tanpa declaredBin: misplaced kosong walau ada campuran', async () => {
  modelPayload = {
    items: [it({ category: 'organik', material: 'none' }), it({ category: 'b3', material: 'none' })],
    summary: 's',
  };
  const body = await (await audit()).json();
  assert.deepEqual(body.misplaced, []);
});

test('declaredBin "lainnya": tidak ada yang ditandai salah tempat', async () => {
  modelPayload = {
    items: [it({ category: 'organik', material: 'none' }), it({ category: 'b3', material: 'none' })],
    summary: 's',
  };
  const body = await (await audit({ declaredBin: 'lainnya' })).json();
  assert.equal(body.declared_bin, 'lainnya');
  assert.deepEqual(body.misplaced, []);
});

test('model mengirim 15 benda: klien menerima paling banyak 8', async () => {
  modelPayload = {
    items: Array.from({ length: 15 }, (_, i) => it({ item_name: `Benda ${i}` })),
    summary: 's',
  };
  const body = await (await audit()).json();
  assert.equal(body.items.length, 8);
});

test('model mengirim "misplaced" sendiri: diabaikan', async () => {
  modelPayload = { items: [it({ category: 'organik', material: 'none' })], summary: 's', misplaced: [0] };
  const body = await (await audit({ declaredBin: 'organik' })).json();
  assert.deepEqual(body.misplaced, []);
});

test('foto tanpa benda terlihat: 200 dengan items kosong', async () => {
  modelPayload = { items: [], summary: 'Foto terlalu gelap.' };
  const res = await audit({ declaredBin: 'organik' });
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.deepEqual(body.items, []);
  assert.deepEqual(body.misplaced, []);
});

// ------------------------------------------------------------------ respons salah bentuk

test('respons model salah bentuk: error biasa 502, bukan hasil palsu', async () => {
  modelPayload = { hasil: 'ngawur' };
  const res = await audit();
  assert.equal(res.status, 502);
  const body = await res.json();
  assert.ok(body.error);
  assert.equal('items' in body, false);
  assert.equal(modelCalls.length, 2, 'satu retry seperti jalur lain');
});

test('respons model bukan JSON: error biasa 502', async () => {
  modelBehavior = async () => ({ text: 'maaf saya tidak bisa' });
  const res = await audit();
  assert.equal(res.status, 502);
});

test('respons model kosong: error biasa 502', async () => {
  modelBehavior = async () => ({ text: '' });
  const res = await audit();
  assert.equal(res.status, 502);
});

test('gagal sekali lalu berhasil pada retry: 200', async () => {
  let n = 0;
  modelBehavior = async () => {
    n += 1;
    if (n === 1) throw new Error('sementara gagal');
    return { text: JSON.stringify(modelPayload) };
  };
  const res = await audit();
  assert.equal(res.status, 200);
  assert.equal(n, 2);
});

test('JSON dibungkus ```json dari model tetap terbaca', async () => {
  modelBehavior = async () => ({ text: '```json\n' + JSON.stringify(modelPayload) + '\n```' });
  const res = await audit();
  assert.equal(res.status, 200);
});

// ------------------------------------------------------------------ pembatas laju dan jalur lain

test('pembatas laju yang sama berlaku: permintaan ke-21 dalam semenit ditolak 429', async () => {
  for (let i = 0; i < 20; i += 1) {
    assert.equal((await audit()).status, 200, `permintaan ${i + 1}`);
  }
  assert.equal((await audit()).status, 429);
});

test('/api/classify tidak terpengaruh: tetap memakai validator klasifikasi', async () => {
  modelPayload = {
    item_name: 'Botol',
    category: 'anorganik',
    confidence: 'tinggi',
    material: 'pet',
    packaging: null,
    disposal_steps: ['Bilas.'],
    upcycle_ideas: [],
    recycle_tips: [],
    impact_fact: 'Fakta.',
  };
  const res = await fetch(`${base}/api/classify`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ imageBase64: 'A'.repeat(64), mimeType: 'image/jpeg' }),
  });
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.item_name, 'Botol');
  assert.equal('follow_up' in body, false);
});
