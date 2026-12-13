import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import { app } from '../index.mjs';

// File terpisah supaya penghitung rate limit (state modul) tidak dibagi dengan tes lain.

let server;
let base;

before(async () => {
  await new Promise((resolve) => {
    server = app.listen(0, '127.0.0.1', resolve);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});

after(async () => {
  await new Promise((resolve) => server.close(resolve));
});

test('request ke-21 dalam satu menit dari IP yang sama → 429 JSON', async () => {
  const send = () =>
    fetch(`${base}/api/classify`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({}), // ditolak 400 oleh validasi, tapi tetap dihitung rate limiter
    });

  for (let i = 0; i < 20; i += 1) {
    const res = await send();
    assert.equal(res.status, 400, `request ke-${i + 1} seharusnya lolos rate limit`);
  }

  const limited = await send();
  assert.equal(limited.status, 429);
  const body = await limited.json();
  assert.match(body.error, /terlalu banyak permintaan/i);
});
