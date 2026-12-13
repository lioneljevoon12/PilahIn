import test, { before, after, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import {
  app,
  resetRateLimitForTests,
  setAuthVerifiersForTests,
  setGenAIClientFactoryForTests,
} from '../index.mjs';

// End-to-end: urutan verifyAuth → rateLimit → handler pada tiga endpoint AI, dengan verifikator
// Firebase dan Gemini palsu. Konfigurasi dibaca dari process.env pada tiap permintaan.

const TOKEN = {
  alice: 'tok.ALICE-SECRET.sig',
  bob: 'tok.BOB-SECRET.sig',
  expired: 'tok.EXPIRED-SECRET.sig',
};
const APPCHECK = { good: 'ac.GOOD-SECRET.sig', bad: 'ac.BAD-SECRET.sig' };

const ENV_KEYS = ['REQUIRE_AUTH', 'APPCHECK_ENFORCE', 'RATE_LIMIT_PER_MIN', 'DAILY_QUOTA_PER_UID', 'FIREBASE_PROJECT_ID'];
const savedEnv = {};

let server;
let base;
let modelCalls;
let idVerifications;
let capturedLogs;
const originalWarn = console.warn;
const originalError = console.error;
const originalLog = console.log;

const photoBody = () => ({ imageBase64: 'A'.repeat(64), mimeType: 'image/jpeg' });
const classifyPayload = {
  item_name: 'Botol plastik',
  category: 'anorganik',
  confidence: 'tinggi',
  material: 'pet',
  packaging: null,
  disposal_steps: ['Bilas.'],
  upcycle_ideas: [],
  recycle_tips: [],
  impact_fact: 'Fakta.',
};
const auditPayload = {
  items: [{ item_name: 'Botol', category: 'anorganik', material: 'pet', note: '' }],
  summary: 'Satu botol.',
};

before(async () => {
  for (const k of ENV_KEYS) savedEnv[k] = process.env[k];
  setGenAIClientFactoryForTests(() => ({
    models: {
      generateContent: async (request) => {
        modelCalls.push(request);
        const schema = JSON.stringify(request.config.responseSchema || {});
        const isAudit = schema.includes('"items"') && schema.includes('"summary"');
        return { text: JSON.stringify(isAudit ? auditPayload : classifyPayload) };
      },
    },
  }));
  setAuthVerifiersForTests({
    verifyIdToken: async (token) => {
      idVerifications.push(token);
      if (token === TOKEN.alice) return { uid: 'uid-alice' };
      if (token === TOKEN.bob) return { uid: 'uid-bob' };
      throw new Error('auth/id-token-expired');
    },
    verifyAppCheck: async (token) => {
      if (token !== APPCHECK.good) throw new Error('app-check/invalid');
    },
  });
  await new Promise((resolve) => {
    server = app.listen(0, '127.0.0.1', resolve);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  console.warn = originalWarn;
  console.error = originalError;
  console.log = originalLog;
  for (const k of ENV_KEYS) {
    if (savedEnv[k] === undefined) delete process.env[k];
    else process.env[k] = savedEnv[k];
  }
  setGenAIClientFactoryForTests(null);
  setAuthVerifiersForTests(null);
  await new Promise((resolve) => server.close(resolve));
});

beforeEach(() => {
  for (const k of ENV_KEYS) delete process.env[k];
  resetRateLimitForTests();
  modelCalls = [];
  idVerifications = [];
  capturedLogs = [];
  const capture = (...args) => capturedLogs.push(args.map(String).join(' '));
  console.warn = capture;
  console.error = capture;
  console.log = capture;
});

const post = (path, { token, appCheck, body } = {}) =>
  fetch(`${base}${path}`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(appCheck ? { 'X-Firebase-AppCheck': appCheck } : {}),
    },
    body: JSON.stringify(body ?? photoBody()),
  });

const ENDPOINTS = ['/api/classify', '/api/audit', '/api/classify-text'];
const bodyFor = (path) => (path === '/api/classify-text' ? { text: 'botol plastik' } : photoBody());

const requireAuth = () => {
  process.env.REQUIRE_AUTH = 'true';
};

// ------------------------------------------------------------------ REQUIRE_AUTH=false (bawaan)

for (const path of ENDPOINTS) {
  test(`REQUIRE_AUTH tidak aktif: ${path} berjalan persis seperti sebelumnya tanpa token`, async () => {
    const res = await post(path, { body: bodyFor(path) });
    assert.equal(res.status, 200);
    assert.equal(idVerifications.length, 0);
  });
}

test('REQUIRE_AUTH tidak aktif: token yang dikirim diabaikan sepenuhnya (tidak diverifikasi)', async () => {
  const res = await post('/api/classify', { token: 'sampah-bukan-token', appCheck: 'x' });
  assert.equal(res.status, 200);
  assert.equal(idVerifications.length, 0);
});

test('REQUIRE_AUTH tidak aktif: batas laju tetap per IP, 20 per menit', async () => {
  for (let i = 0; i < 20; i += 1) assert.equal((await post('/api/classify')).status, 200);
  const res = await post('/api/classify');
  assert.equal(res.status, 429);
  assert.equal((await res.json()).code, 'rate_limit');
});

test('REQUIRE_AUTH tidak aktif: tidak ada kuota harian', async () => {
  process.env.DAILY_QUOTA_PER_UID = '1';
  for (let i = 0; i < 5; i += 1) assert.equal((await post('/api/classify', { token: TOKEN.alice })).status, 200);
});

// ------------------------------------------------------------------ REQUIRE_AUTH=true

for (const path of ENDPOINTS) {
  test(`REQUIRE_AUTH aktif: ${path} tanpa token → 401 JSON, model tidak dipanggil`, async () => {
    requireAuth();
    const res = await post(path, { body: bodyFor(path) });
    assert.equal(res.status, 401);
    const body = await res.json();
    assert.equal(body.code, 'unauthorized');
    assert.equal(body.error, 'Tidak bisa memverifikasi aplikasi. Coba lagi nanti.');
    assert.equal(modelCalls.length, 0);
  });

  test(`REQUIRE_AUTH aktif: ${path} dengan token valid → 200`, async () => {
    requireAuth();
    const res = await post(path, { token: TOKEN.alice, body: bodyFor(path) });
    assert.equal(res.status, 200);
    assert.equal(modelCalls.length, 1);
  });

  test(`REQUIRE_AUTH aktif: ${path} dengan token kedaluwarsa → 401, model tidak dipanggil`, async () => {
    requireAuth();
    const res = await post(path, { token: TOKEN.expired, body: bodyFor(path) });
    assert.equal(res.status, 401);
    assert.equal(modelCalls.length, 0);
  });
}

test('REQUIRE_AUTH aktif: validasi body tetap berjalan setelah auth (400, bukan 401)', async () => {
  requireAuth();
  const res = await post('/api/classify', { token: TOKEN.alice, body: { imageBase64: 'abc' } });
  assert.equal(res.status, 400);
});

test('REQUIRE_AUTH aktif: /api/health dan /api/prices tetap publik', async () => {
  requireAuth();
  assert.equal((await fetch(`${base}/api/health`)).status, 200);
  assert.equal((await fetch(`${base}/api/prices`)).status, 200);
});

test('REQUIRE_AUTH aktif: endpoint yang bukan POST AI tidak terkunci', async () => {
  requireAuth();
  const res = await fetch(`${base}/api/tidak-ada`);
  assert.equal(res.status, 404);
});

// ------------------------------------------------------------------ App Check

test('App Check tidak ditegakkan: tanpa token App Check tetap 200', async () => {
  requireAuth();
  assert.equal((await post('/api/classify', { token: TOKEN.alice })).status, 200);
  assert.ok(capturedLogs.some((l) => l.includes('[appcheck] token tidak ada')));
});

test('App Check tidak ditegakkan: token App Check salah tetap 200 dan dicatat', async () => {
  requireAuth();
  assert.equal((await post('/api/classify', { token: TOKEN.alice, appCheck: APPCHECK.bad })).status, 200);
  assert.ok(capturedLogs.some((l) => l.includes('[appcheck] token tidak valid')));
});

test('App Check ditegakkan: tanpa token → 401; salah → 401; benar → 200', async () => {
  requireAuth();
  process.env.APPCHECK_ENFORCE = 'true';
  assert.equal((await post('/api/classify', { token: TOKEN.alice })).status, 401);
  assert.equal((await post('/api/classify', { token: TOKEN.alice, appCheck: APPCHECK.bad })).status, 401);
  assert.equal((await post('/api/classify', { token: TOKEN.alice, appCheck: APPCHECK.good })).status, 200);
  assert.equal(modelCalls.length, 1);
});

// ------------------------------------------------------------------ batas per pengguna

test('dua pengguna di IP yang sama punya batas laju terpisah', async () => {
  requireAuth();
  process.env.RATE_LIMIT_PER_MIN = '2';
  assert.equal((await post('/api/classify', { token: TOKEN.alice })).status, 200);
  assert.equal((await post('/api/classify', { token: TOKEN.alice })).status, 200);
  const limited = await post('/api/classify', { token: TOKEN.alice });
  assert.equal(limited.status, 429);
  assert.equal((await limited.json()).code, 'rate_limit');
  assert.equal((await post('/api/classify', { token: TOKEN.bob })).status, 200, 'bob tidak ikut terkena');
});

test('batas laju dan kuota dipakai bersama oleh ketiga endpoint', async () => {
  requireAuth();
  process.env.RATE_LIMIT_PER_MIN = '3';
  assert.equal((await post('/api/classify', { token: TOKEN.alice })).status, 200);
  assert.equal((await post('/api/audit', { token: TOKEN.alice })).status, 200);
  assert.equal((await post('/api/classify-text', { token: TOKEN.alice, body: { text: 'botol' } })).status, 200);
  assert.equal((await post('/api/audit', { token: TOKEN.alice })).status, 429);
});

test('kuota harian habis → 429 daily_quota dengan pesan jelas; pengguna lain tidak terpengaruh', async () => {
  requireAuth();
  process.env.DAILY_QUOTA_PER_UID = '2';
  assert.equal((await post('/api/classify', { token: TOKEN.alice })).status, 200);
  assert.equal((await post('/api/classify', { token: TOKEN.alice })).status, 200);
  const res = await post('/api/classify', { token: TOKEN.alice });
  assert.equal(res.status, 429);
  const body = await res.json();
  assert.equal(body.code, 'daily_quota');
  assert.match(body.error, /Batas pemakaian harian \(2 permintaan\) sudah tercapai/);
  assert.equal(modelCalls.length, 2, 'permintaan ke-3 tidak sampai ke model');
  assert.equal((await post('/api/classify', { token: TOKEN.bob })).status, 200);
});

// ------------------------------------------------------------------ tanpa kebocoran token

test('token tidak pernah muncul di log server maupun di respons galat', async () => {
  requireAuth();
  process.env.RATE_LIMIT_PER_MIN = '1';
  const responses = [];
  for (const opts of [
    { token: TOKEN.alice, appCheck: APPCHECK.bad },
    { token: TOKEN.alice, appCheck: APPCHECK.good },
    { token: TOKEN.expired, appCheck: APPCHECK.good },
    { token: TOKEN.bob },
    {},
  ]) {
    const res = await post('/api/classify', opts);
    responses.push(await res.text());
  }
  const everything = capturedLogs.join('\n') + responses.join('\n');
  for (const secret of ['ALICE-SECRET', 'BOB-SECRET', 'EXPIRED-SECRET', 'GOOD-SECRET', 'BAD-SECRET']) {
    assert.equal(everything.includes(secret), false, `${secret} bocor`);
  }
  assert.equal(everything.includes('uid-alice'), false, 'uid asli bocor');
});

// ------------------------------------------------------------------ verifikator tidak siap

test('REQUIRE_AUTH aktif tetapi verifikator gagal dimuat: 500 (tertutup), bukan dilewatkan', async () => {
  requireAuth();
  setAuthVerifiersForTests(null); // pakai verifikator asli, tanpa FIREBASE_PROJECT_ID
  try {
    const res = await post('/api/classify', { token: TOKEN.alice });
    assert.equal(res.status, 500);
    assert.equal((await res.json()).code, 'auth_not_configured');
    assert.equal(modelCalls.length, 0);
  } finally {
    setAuthVerifiersForTests({
      verifyIdToken: async (token) => {
        idVerifications.push(token);
        if (token === TOKEN.alice) return { uid: 'uid-alice' };
        if (token === TOKEN.bob) return { uid: 'uid-bob' };
        throw new Error('auth/id-token-expired');
      },
      verifyAppCheck: async (token) => {
        if (token !== APPCHECK.good) throw new Error('app-check/invalid');
      },
    });
  }
});
