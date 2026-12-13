import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import { app } from '../index.mjs';

// Tes HTTP tanpa memanggil Gemini: hanya jalur yang selesai sebelum/tanpa panggilan model.

let server;
let base;

before(async () => {
  // Pastikan tidak ada kredensial dari lingkungan lokal (.env dimuat saat import).
  delete process.env.GEMINI_API_KEY;
  delete process.env.GOOGLE_CLOUD_PROJECT;

  await new Promise((resolve) => {
    server = app.listen(0, '127.0.0.1', resolve);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  await new Promise((resolve) => server.close(resolve));
});

const postJson = (path, body) =>
  fetch(`${base}${path}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: typeof body === 'string' ? body : JSON.stringify(body),
  });

test('GET /api/health → 200 {"status":"ok"}', async () => {
  const res = await fetch(`${base}/api/health`);
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { status: 'ok' });
});

test('GET /api/tidak-ada → 404 JSON (bukan HTML)', async () => {
  const res = await fetch(`${base}/api/tidak-ada`);
  assert.equal(res.status, 404);
  assert.match(res.headers.get('content-type') || '', /application\/json/);
  const body = await res.json();
  assert.equal(typeof body.error, 'string');
});

test('POST /api/tidak-ada → 404 JSON', async () => {
  const res = await postJson('/api/tidak-ada', {});
  assert.equal(res.status, 404);
  assert.match(res.headers.get('content-type') || '', /application\/json/);
});

test('POST /api/classify dengan MIME salah → 400 JSON', async () => {
  const res = await postJson('/api/classify', {
    imageBase64: 'A'.repeat(64),
    mimeType: 'application/pdf',
  });
  assert.equal(res.status, 400);
  assert.match(res.headers.get('content-type') || '', /application\/json/);
  const body = await res.json();
  assert.match(body.error, /tidak valid/i);
});

test('POST /api/classify tanpa body → 400 JSON', async () => {
  const res = await postJson('/api/classify', {});
  assert.equal(res.status, 400);
  assert.match(res.headers.get('content-type') || '', /application\/json/);
});

test('POST /api/classify dengan ukuran > 10 MB → 400 JSON', async () => {
  const res = await postJson('/api/classify', {
    imageBase64: 'A'.repeat(Math.ceil((10 * 1024 * 1024 * 4) / 3) + 100),
    mimeType: 'image/jpeg',
  });
  assert.equal(res.status, 400);
  const body = await res.json();
  assert.match(body.error, /10 MB/);
});

test('POST /api/classify dengan JSON rusak → 400 JSON', async () => {
  const res = await postJson('/api/classify', '{ ini bukan json');
  assert.equal(res.status, 400);
  assert.match(res.headers.get('content-type') || '', /application\/json/);
});

test('POST /api/classify tanpa kredensial Gemini → 500 dengan pesan jelas', async () => {
  const res = await postJson('/api/classify', {
    imageBase64: 'A'.repeat(64),
    mimeType: 'image/jpeg',
  });
  assert.equal(res.status, 500);
  const body = await res.json();
  assert.match(body.error, /kredensial/i);
  assert.match(body.detail, /GEMINI_API_KEY|GOOGLE_CLOUD_PROJECT/);
});
