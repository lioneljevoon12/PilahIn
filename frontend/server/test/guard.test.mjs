import test from 'node:test';
import assert from 'node:assert/strict';
import {
  DEFAULT_DAILY_QUOTA_PER_UID,
  DEFAULT_RATE_LIMIT_PER_MIN,
  RATE_LIMIT_WINDOW_MS,
  UNAUTHORIZED_MESSAGE,
  createGuard,
  extractBearerToken,
  hashUid,
  readGuardConfig,
} from '../lib/guard.mjs';

// ------------------------------------------------------------------ alat bantu

const SECRET_ID_TOKEN = 'eyJ.SECRET-ID-TOKEN.sig';
const SECRET_APPCHECK = 'eyJ.SECRET-APPCHECK.sig';

function makeRes() {
  return {
    statusCode: 200,
    body: undefined,
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(payload) {
      this.body = payload;
      return this;
    },
  };
}

/** Menjalankan satu middleware dan melaporkan hasilnya. */
async function run(middleware, req) {
  const res = makeRes();
  let nexted = false;
  await middleware(req, res, () => {
    nexted = true;
  });
  return { res, nexted, status: res.statusCode, body: res.body };
}

const request = (headers = {}, ip = '1.2.3.4') => ({ headers, ip });
const authed = (uid, ip = '1.2.3.4') => ({ headers: {}, ip, auth: { uid } });

function verifiersFor({ uid = 'uid-A', idOk = true, appOk = true } = {}) {
  const calls = { id: [], app: [] };
  return {
    calls,
    verifyIdToken: async (token) => {
      calls.id.push(token);
      if (!idOk) throw new Error('auth/id-token-expired');
      return { uid };
    },
    verifyAppCheck: async (token) => {
      calls.app.push(token);
      if (!appOk) throw new Error('app-check/invalid');
    },
  };
}

function makeGuard({ env = {}, verifiers, now, logs = [] } = {}) {
  const guard = createGuard({
    getConfig: () => readGuardConfig(env),
    getVerifiers: async () => {
      if (verifiers instanceof Error) throw verifiers;
      return verifiers;
    },
    now: now || (() => Date.now()),
    log: (message) => logs.push(message),
  });
  return { guard, logs };
}

const bearer = (token = SECRET_ID_TOKEN) => ({ authorization: `Bearer ${token}` });

// ------------------------------------------------------------------ konfigurasi

test('konfigurasi bawaan: tanpa auth, 20/menit, 150/hari', () => {
  const c = readGuardConfig({});
  assert.equal(c.requireAuth, false);
  assert.equal(c.appCheckEnforce, false);
  assert.equal(c.rateLimitPerMin, DEFAULT_RATE_LIMIT_PER_MIN);
  assert.equal(c.dailyQuotaPerUid, DEFAULT_DAILY_QUOTA_PER_UID);
  assert.equal(DEFAULT_RATE_LIMIT_PER_MIN, 20);
  assert.equal(DEFAULT_DAILY_QUOTA_PER_UID, 150);
});

test('REQUIRE_AUTH dan APPCHECK_ENFORCE hanya aktif untuk string "true" persis', () => {
  for (const v of ['1', 'TRUE', 'yes', 'on', ' true', '']) {
    assert.equal(readGuardConfig({ REQUIRE_AUTH: v }).requireAuth, false, `REQUIRE_AUTH=${JSON.stringify(v)}`);
    assert.equal(readGuardConfig({ APPCHECK_ENFORCE: v }).appCheckEnforce, false);
  }
  assert.equal(readGuardConfig({ REQUIRE_AUTH: 'true' }).requireAuth, true);
  assert.equal(readGuardConfig({ APPCHECK_ENFORCE: 'true' }).appCheckEnforce, true);
});

test('batas numerik dari env, dengan cadangan bawaan untuk nilai tak valid', () => {
  assert.equal(readGuardConfig({ RATE_LIMIT_PER_MIN: '5' }).rateLimitPerMin, 5);
  assert.equal(readGuardConfig({ DAILY_QUOTA_PER_UID: '10' }).dailyQuotaPerUid, 10);
  for (const bad of ['0', '-3', 'abc', '2.5', 'NaN', 'Infinity']) {
    assert.equal(readGuardConfig({ RATE_LIMIT_PER_MIN: bad }).rateLimitPerMin, 20, bad);
    assert.equal(readGuardConfig({ DAILY_QUOTA_PER_UID: bad }).dailyQuotaPerUid, 150, bad);
  }
});

test('Project ID dari FIREBASE_PROJECT_ID, cadangan GOOGLE_CLOUD_PROJECT', () => {
  assert.equal(readGuardConfig({ FIREBASE_PROJECT_ID: 'a', GOOGLE_CLOUD_PROJECT: 'b' }).projectId, 'a');
  assert.equal(readGuardConfig({ GOOGLE_CLOUD_PROJECT: 'b' }).projectId, 'b');
  assert.equal(readGuardConfig({}).projectId, '');
});

test('extractBearerToken', () => {
  assert.equal(extractBearerToken('Bearer abc.def'), 'abc.def');
  assert.equal(extractBearerToken('bearer abc'), 'abc');
  assert.equal(extractBearerToken('Bearer    abc  '), 'abc');
  for (const bad of [undefined, null, '', 'abc', 'Basic abc', 'Bearer', 'Bearer ', 'Bearer a b', ['Bearer abc'], 5]) {
    assert.equal(extractBearerToken(bad), null, JSON.stringify(bad));
  }
});

test('hashUid: pendek, stabil, dan bukan uid asli', () => {
  assert.equal(hashUid('uid-A'), hashUid('uid-A'));
  assert.notEqual(hashUid('uid-A'), hashUid('uid-B'));
  assert.equal(hashUid('uid-A').length, 8);
  assert.equal(hashUid('uid-A').includes('uid-A'), false);
});

// ------------------------------------------------------------------ REQUIRE_AUTH=false

test('REQUIRE_AUTH tidak aktif: lolos tanpa verifikasi, walau ada token', async () => {
  const verifiers = verifiersFor();
  const { guard } = makeGuard({ verifiers });
  for (const headers of [{}, bearer(), { ...bearer(), 'x-firebase-appcheck': SECRET_APPCHECK }]) {
    const req = request(headers);
    const r = await run(guard.verifyAuth, req);
    assert.equal(r.nexted, true);
    assert.equal(req.auth, null);
  }
  assert.equal(verifiers.calls.id.length, 0, 'verifikator tidak pernah dipanggil');
  assert.equal(verifiers.calls.app.length, 0);
});

test('REQUIRE_AUTH tidak aktif: tidak mencoba memuat verifikator sama sekali', async () => {
  let loaded = 0;
  const guard = createGuard({
    getConfig: () => readGuardConfig({}),
    getVerifiers: async () => {
      loaded += 1;
      return verifiersFor();
    },
    log: () => {},
  });
  await run(guard.verifyAuth, request(bearer()));
  assert.equal(loaded, 0);
});

// ------------------------------------------------------------------ REQUIRE_AUTH=true

const ON = { REQUIRE_AUTH: 'true' };

test('tanpa token: 401 JSON dengan pesan dan kode, verifikator tidak dipanggil', async () => {
  const verifiers = verifiersFor();
  const { guard } = makeGuard({ env: ON, verifiers });
  const r = await run(guard.verifyAuth, request({}));
  assert.equal(r.nexted, false);
  assert.equal(r.status, 401);
  assert.deepEqual(r.body, { error: UNAUTHORIZED_MESSAGE, code: 'unauthorized' });
  assert.equal(verifiers.calls.id.length, 0);
});

test('header Authorization bukan Bearer: 401', async () => {
  const { guard } = makeGuard({ env: ON, verifiers: verifiersFor() });
  for (const authorization of ['Basic abc', 'abc', 'Bearer', 'Bearer ']) {
    const r = await run(guard.verifyAuth, request({ authorization }));
    assert.equal(r.status, 401, authorization);
    assert.equal(r.nexted, false);
  }
});

test('token valid: lolos dan uid tersedia di req.auth', async () => {
  const { guard } = makeGuard({
    env: ON,
    verifiers: verifiersFor({ uid: 'uid-123' }),
  });
  const req = request({ ...bearer(), 'x-firebase-appcheck': SECRET_APPCHECK });
  const r = await run(guard.verifyAuth, req);
  assert.equal(r.nexted, true);
  assert.deepEqual(req.auth, { uid: 'uid-123' });
});

test('token kedaluwarsa/tidak valid: 401, req.auth tetap null, tidak lolos', async () => {
  const { guard } = makeGuard({ env: ON, verifiers: verifiersFor({ idOk: false }) });
  const req = request(bearer());
  const r = await run(guard.verifyAuth, req);
  assert.equal(r.status, 401);
  assert.equal(r.body.code, 'unauthorized');
  assert.equal(r.nexted, false);
  assert.equal(req.auth, null);
});

test('verifikator mengembalikan uid kosong/aneh: ditolak', async () => {
  for (const verified of [{}, { uid: '' }, { uid: 5 }, null, undefined]) {
    const guard = createGuard({
      getConfig: () => readGuardConfig(ON),
      getVerifiers: async () => ({ verifyIdToken: async () => verified, verifyAppCheck: async () => {} }),
      log: () => {},
    });
    const r = await run(guard.verifyAuth, request(bearer()));
    assert.equal(r.status, 401, JSON.stringify(verified));
  }
});

test('verifikator gagal dimuat: ditutup rapat (500), bukan dilewatkan', async () => {
  const { guard, logs } = makeGuard({ env: ON, verifiers: new Error('FIREBASE_PROJECT_ID belum diatur') });
  const r = await run(guard.verifyAuth, request(bearer()));
  assert.equal(r.status, 500);
  assert.equal(r.nexted, false);
  assert.equal(r.body.code, 'auth_not_configured');
  assert.ok(logs.some((l) => l.includes('FIREBASE_PROJECT_ID')));
});

// ------------------------------------------------------------------ App Check

test('App Check tidak ditegakkan: token tidak ada → tetap lolos, pelanggaran dicatat', async () => {
  const { guard, logs } = makeGuard({ env: ON, verifiers: verifiersFor() });
  const r = await run(guard.verifyAuth, request(bearer()));
  assert.equal(r.nexted, true);
  assert.equal(logs.length, 1);
  assert.match(logs[0], /\[appcheck\] token tidak ada/);
  assert.match(logs[0], /enforce=false/);
});

test('App Check tidak ditegakkan: token tidak valid → tetap lolos, dicatat', async () => {
  const { guard, logs } = makeGuard({ env: ON, verifiers: verifiersFor({ appOk: false }) });
  const r = await run(guard.verifyAuth, request({ ...bearer(), 'x-firebase-appcheck': SECRET_APPCHECK }));
  assert.equal(r.nexted, true);
  assert.match(logs[0], /token tidak valid/);
});

test('App Check valid: lolos tanpa catatan pelanggaran', async () => {
  const { guard, logs } = makeGuard({ env: ON, verifiers: verifiersFor() });
  const r = await run(guard.verifyAuth, request({ ...bearer(), 'x-firebase-appcheck': SECRET_APPCHECK }));
  assert.equal(r.nexted, true);
  assert.equal(logs.length, 0);
});

test('App Check ditegakkan: tanpa token → 401', async () => {
  const { guard } = makeGuard({ env: { ...ON, APPCHECK_ENFORCE: 'true' }, verifiers: verifiersFor() });
  const r = await run(guard.verifyAuth, request(bearer()));
  assert.equal(r.status, 401);
  assert.equal(r.nexted, false);
});

test('App Check ditegakkan: token tidak valid → 401', async () => {
  const { guard } = makeGuard({
    env: { ...ON, APPCHECK_ENFORCE: 'true' },
    verifiers: verifiersFor({ appOk: false }),
  });
  const r = await run(guard.verifyAuth, request({ ...bearer(), 'x-firebase-appcheck': SECRET_APPCHECK }));
  assert.equal(r.status, 401);
  assert.equal(r.nexted, false);
});

test('App Check ditegakkan: token valid → lolos', async () => {
  const { guard } = makeGuard({ env: { ...ON, APPCHECK_ENFORCE: 'true' }, verifiers: verifiersFor() });
  const req = request({ ...bearer(), 'x-firebase-appcheck': SECRET_APPCHECK });
  const r = await run(guard.verifyAuth, req);
  assert.equal(r.nexted, true);
  assert.ok(req.auth);
});

test('APPCHECK_ENFORCE tanpa REQUIRE_AUTH tidak berpengaruh', async () => {
  const { guard } = makeGuard({ env: { APPCHECK_ENFORCE: 'true' }, verifiers: verifiersFor() });
  const r = await run(guard.verifyAuth, request({}));
  assert.equal(r.nexted, true);
});

test('header App Check ganda (array) diperlakukan sebagai tidak ada', async () => {
  const { guard, logs } = makeGuard({ env: ON, verifiers: verifiersFor() });
  const r = await run(guard.verifyAuth, request({ ...bearer(), 'x-firebase-appcheck': [SECRET_APPCHECK, 'x'] }));
  assert.equal(r.nexted, true);
  assert.match(logs[0], /token tidak ada/);
});

// ------------------------------------------------------------------ tanpa kebocoran token di log

test('token tidak pernah masuk log maupun respons, uid hanya berupa hash', async () => {
  const scenarios = [
    { verifiers: verifiersFor({ appOk: false }), headers: { ...bearer(), 'x-firebase-appcheck': SECRET_APPCHECK } },
    { verifiers: verifiersFor({ idOk: false }), headers: { ...bearer(), 'x-firebase-appcheck': SECRET_APPCHECK } },
    { verifiers: verifiersFor(), headers: bearer() },
    { verifiers: new Error(`gagal memuat untuk ${SECRET_ID_TOKEN}`.replace(SECRET_ID_TOKEN, 'x')), headers: bearer() },
  ];
  for (const { verifiers, headers } of scenarios) {
    for (const enforce of ['true', 'false']) {
      const { guard, logs } = makeGuard({ env: { ...ON, APPCHECK_ENFORCE: enforce }, verifiers });
      const r = await run(guard.verifyAuth, request(headers));
      const everything = JSON.stringify({ logs, body: r.body });
      assert.equal(everything.includes('SECRET-ID-TOKEN'), false, 'ID token bocor');
      assert.equal(everything.includes('SECRET-APPCHECK'), false, 'token App Check bocor');
      assert.equal(everything.includes('uid-A'), false, 'uid asli bocor');
    }
  }
});

test('log pelanggaran App Check memuat hash uid, bukan uid', async () => {
  const { guard, logs } = makeGuard({ env: ON, verifiers: verifiersFor({ uid: 'uid-rahasia' }) });
  await run(guard.verifyAuth, request(bearer()));
  assert.ok(logs[0].includes(`uid=${hashUid('uid-rahasia')}`));
  assert.equal(logs[0].includes('uid-rahasia'), false);
});

// ------------------------------------------------------------------ batas laju

test('tanpa auth: kunci IP, request ke-21 dalam semenit → 429 rate_limit', async () => {
  const { guard } = makeGuard();
  for (let i = 0; i < 20; i += 1) {
    assert.equal((await run(guard.rateLimit, request({}, '9.9.9.9'))).nexted, true, `ke-${i + 1}`);
  }
  const r = await run(guard.rateLimit, request({}, '9.9.9.9'));
  assert.equal(r.status, 429);
  assert.equal(r.body.code, 'rate_limit');
  assert.match(r.body.error, /Terlalu banyak permintaan/);
  assert.equal(r.nexted, false);
});

test('IP berbeda memakai penghitung berbeda', async () => {
  const { guard } = makeGuard({ env: { RATE_LIMIT_PER_MIN: '1' } });
  assert.equal((await run(guard.rateLimit, request({}, '1.1.1.1'))).nexted, true);
  assert.equal((await run(guard.rateLimit, request({}, '1.1.1.1'))).status, 429);
  assert.equal((await run(guard.rateLimit, request({}, '2.2.2.2'))).nexted, true);
});

test('X-Forwarded-For: yang dipakai alamat pertama', async () => {
  const { guard } = makeGuard({ env: { RATE_LIMIT_PER_MIN: '1' } });
  const hdr = (v) => ({ 'x-forwarded-for': v });
  assert.equal((await run(guard.rateLimit, request(hdr('5.5.5.5, 10.0.0.1'), 'proxy'))).nexted, true);
  assert.equal((await run(guard.rateLimit, request(hdr('5.5.5.5, 10.0.0.9'), 'proxy'))).status, 429);
  assert.equal((await run(guard.rateLimit, request(hdr('6.6.6.6'), 'proxy'))).nexted, true);
});

test('jendela satu menit: setelah lewat, penghitung mulai lagi', async () => {
  let t = 1_000_000;
  const { guard } = makeGuard({ env: { RATE_LIMIT_PER_MIN: '2' }, now: () => t });
  await run(guard.rateLimit, request({}));
  await run(guard.rateLimit, request({}));
  assert.equal((await run(guard.rateLimit, request({}))).status, 429);
  t += RATE_LIMIT_WINDOW_MS + 1;
  assert.equal((await run(guard.rateLimit, request({}))).nexted, true);
});

test('RATE_LIMIT_PER_MIN dapat diatur', async () => {
  const { guard } = makeGuard({ env: { RATE_LIMIT_PER_MIN: '3' } });
  for (let i = 0; i < 3; i += 1) assert.equal((await run(guard.rateLimit, request({}))).nexted, true);
  assert.equal((await run(guard.rateLimit, request({}))).status, 429);
});

test('dengan uid: kuncinya uid, bukan IP — satu IP, dua pengguna terpisah', async () => {
  const { guard } = makeGuard({ env: { RATE_LIMIT_PER_MIN: '1' } });
  assert.equal((await run(guard.rateLimit, authed('uid-A', '7.7.7.7'))).nexted, true);
  assert.equal((await run(guard.rateLimit, authed('uid-A', '7.7.7.7'))).status, 429);
  assert.equal((await run(guard.rateLimit, authed('uid-B', '7.7.7.7'))).nexted, true, 'uid lain di IP yang sama');
});

test('dengan uid: pindah IP tidak menghindari batas', async () => {
  const { guard } = makeGuard({ env: { RATE_LIMIT_PER_MIN: '1' } });
  assert.equal((await run(guard.rateLimit, authed('uid-A', '1.1.1.1'))).nexted, true);
  assert.equal((await run(guard.rateLimit, authed('uid-A', '2.2.2.2'))).status, 429);
});

test('penghitung uid dan penghitung IP tidak bercampur', async () => {
  const { guard } = makeGuard({ env: { RATE_LIMIT_PER_MIN: '1' } });
  assert.equal((await run(guard.rateLimit, authed('uid-A', '3.3.3.3'))).nexted, true);
  assert.equal((await run(guard.rateLimit, request({}, '3.3.3.3'))).nexted, true, 'IP tanpa auth masih punya jatah');
});

// ------------------------------------------------------------------ kuota harian

const DAY = 24 * 60 * 60 * 1000;
const T0 = Date.UTC(2026, 11, 13, 10, 0, 0);

/** Waktu maju satu jendela laju tiap permintaan, supaya hanya kuota harian yang menahan. */
function spreadClock(start = T0) {
  let t = start;
  return {
    now: () => t,
    tick: () => {
      t += RATE_LIMIT_WINDOW_MS + 1;
    },
  };
}

test('kuota harian bawaan 150: permintaan ke-151 → 429 daily_quota dengan pesan jelas', async () => {
  const clock = spreadClock();
  const { guard } = makeGuard({ now: clock.now });
  for (let i = 0; i < 150; i += 1) {
    assert.equal((await run(guard.rateLimit, authed('uid-A'))).nexted, true, `ke-${i + 1}`);
    clock.tick();
    // tetap di hari UTC yang sama
    assert.ok(clock.now() < T0 + DAY - 1, 'tes harus tetap dalam satu hari');
  }
  const r = await run(guard.rateLimit, authed('uid-A'));
  assert.equal(r.status, 429);
  assert.equal(r.body.code, 'daily_quota');
  assert.match(r.body.error, /Batas pemakaian harian \(150 permintaan\) sudah tercapai/);
  assert.match(r.body.error, /besok/);
  assert.equal(r.nexted, false);
});

test('DAILY_QUOTA_PER_UID dapat diatur', async () => {
  const clock = spreadClock();
  const { guard } = makeGuard({ env: { DAILY_QUOTA_PER_UID: '2' }, now: clock.now });
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).nexted, true);
  clock.tick();
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).nexted, true);
  clock.tick();
  const r = await run(guard.rateLimit, authed('uid-A'));
  assert.equal(r.status, 429);
  assert.match(r.body.error, /\(2 permintaan\)/);
});

test('dua pengguna punya kuota terpisah', async () => {
  const clock = spreadClock();
  const { guard } = makeGuard({ env: { DAILY_QUOTA_PER_UID: '1' }, now: clock.now });
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).nexted, true);
  clock.tick();
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).body.code, 'daily_quota');
  assert.equal((await run(guard.rateLimit, authed('uid-B'))).nexted, true, 'uid-B masih punya kuota');
});

test('kuota kembali pada hari UTC berikutnya', async () => {
  let t = T0;
  const { guard } = makeGuard({ env: { DAILY_QUOTA_PER_UID: '1' }, now: () => t });
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).nexted, true);
  t += RATE_LIMIT_WINDOW_MS + 1;
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).status, 429);
  t = Date.UTC(2026, 11, 14, 0, 0, 1); // hari berikutnya
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).nexted, true);
});

test('tanpa uid tidak ada kuota harian (hanya batas laju IP)', async () => {
  const clock = spreadClock();
  const { guard } = makeGuard({ env: { DAILY_QUOTA_PER_UID: '1' }, now: clock.now });
  for (let i = 0; i < 5; i += 1) {
    assert.equal((await run(guard.rateLimit, request({}, '8.8.8.8'))).nexted, true);
    clock.tick();
  }
});

test('permintaan yang ditolak batas laju tidak memakan kuota harian', async () => {
  let t = T0;
  const { guard } = makeGuard({ env: { RATE_LIMIT_PER_MIN: '2', DAILY_QUOTA_PER_UID: '5' }, now: () => t });
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).nexted, true); // kuota 1
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).nexted, true); // kuota 2
  for (let i = 0; i < 10; i += 1) {
    assert.equal((await run(guard.rateLimit, authed('uid-A'))).body.code, 'rate_limit');
  }
  t += RATE_LIMIT_WINDOW_MS + 1;
  // Jika penolakan tadi memakan kuota, tersisa 0. Seharusnya masih tersisa 3.
  for (let i = 0; i < 2; i += 1) {
    assert.equal((await run(guard.rateLimit, authed('uid-A'))).nexted, true, `sisa kuota ke-${i + 1}`);
  }
  t += RATE_LIMIT_WINDOW_MS + 1;
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).nexted, true, 'kuota ke-5');
  t += RATE_LIMIT_WINDOW_MS + 1;
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).body.code, 'daily_quota');
});

test('reset mengosongkan penghitung laju dan kuota', async () => {
  const { guard } = makeGuard({ env: { RATE_LIMIT_PER_MIN: '1', DAILY_QUOTA_PER_UID: '1' } });
  await run(guard.rateLimit, authed('uid-A'));
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).status, 429);
  guard.reset();
  assert.equal((await run(guard.rateLimit, authed('uid-A'))).nexted, true);
});

// ------------------------------------------------------------------ urutan: auth → laju

test('urutan: auth yang ditolak tidak menghabiskan jatah laju', async () => {
  const { guard } = makeGuard({ env: { ...ON, RATE_LIMIT_PER_MIN: '1' }, verifiers: verifiersFor({ idOk: false }) });
  for (let i = 0; i < 5; i += 1) {
    const req = request(bearer(), '4.4.4.4');
    const a = await run(guard.verifyAuth, req);
    assert.equal(a.status, 401);
    // rantai berhenti di 401: batas laju tidak dijalankan
  }
  assert.equal((await run(guard.rateLimit, request({}, '4.4.4.4'))).nexted, true, 'jatah IP masih utuh');
});
