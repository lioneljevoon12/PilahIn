import test from 'node:test';
import assert from 'node:assert/strict';
import {
  MAX_IMAGE_BYTES,
  normalizeAndValidateResult,
  stripJsonFences,
  validateClassifyRequest,
} from '../lib/validation.mjs';

const validPayload = () => ({
  item_name: 'Botol plastik PET',
  category: 'anorganik',
  confidence: 'tinggi',
  disposal_steps: ['Kosongkan isi botol.', 'Bilas.', 'Pipihkan.', 'Setor ke bank sampah.'],
  recycle_tips: ['Jadikan pot tanaman.'],
  impact_fact: 'Plastik butuh ratusan tahun untuk terurai.',
});

test('normalizeAndValidateResult: payload valid diteruskan apa adanya', () => {
  const result = normalizeAndValidateResult(validPayload());
  assert.equal(result.item_name, 'Botol plastik PET');
  assert.equal(result.category, 'anorganik');
  assert.equal(result.confidence, 'tinggi');
  assert.equal(result.disposal_steps.length, 4);
  assert.deepEqual(result.recycle_tips, ['Jadikan pot tanaman.']);
});

test('normalizeAndValidateResult: kategori valid dengan huruf besar dinormalkan', () => {
  const result = normalizeAndValidateResult({ ...validPayload(), category: '  B3 ' });
  assert.equal(result.category, 'b3');
});

test('normalizeAndValidateResult: semua kategori yang dikenal diterima', () => {
  for (const category of ['organik', 'anorganik', 'b3', 'residu', 'tidak_yakin']) {
    assert.equal(normalizeAndValidateResult({ ...validPayload(), category }).category, category);
  }
});

test('normalizeAndValidateResult: kategori tak dikenal ditolak', () => {
  assert.throws(
    () => normalizeAndValidateResult({ ...validPayload(), category: 'logam' }),
    /INVALID_JSON_FIELDS/
  );
});

test('normalizeAndValidateResult: item_name kosong ditolak', () => {
  assert.throws(
    () => normalizeAndValidateResult({ ...validPayload(), item_name: '   ' }),
    /INVALID_JSON_FIELDS/
  );
});

test('normalizeAndValidateResult: payload bukan objek ditolak', () => {
  for (const bad of [null, undefined, 'teks', 42, []]) {
    assert.throws(() => normalizeAndValidateResult(bad), /INVALID_JSON_PAYLOAD/);
  }
});

test('normalizeAndValidateResult: confidence tak dikenal menjadi "sedang"', () => {
  const result = normalizeAndValidateResult({ ...validPayload(), confidence: 'pasti' });
  assert.equal(result.confidence, 'sedang');
});

test('normalizeAndValidateResult: disposal_steps dipotong maksimal 4', () => {
  const steps = ['1', '2', '3', '4', '5', '6'];
  const result = normalizeAndValidateResult({ ...validPayload(), disposal_steps: steps });
  assert.deepEqual(result.disposal_steps, ['1', '2', '3', '4']);
});

test('normalizeAndValidateResult: recycle_tips dipotong maksimal 3', () => {
  const tips = ['a', 'b', 'c', 'd'];
  const result = normalizeAndValidateResult({ ...validPayload(), recycle_tips: tips });
  assert.deepEqual(result.recycle_tips, ['a', 'b', 'c']);
});

test('normalizeAndValidateResult: elemen bukan string atau kosong dibuang', () => {
  const result = normalizeAndValidateResult({
    ...validPayload(),
    disposal_steps: ['  Bilas  ', '', 7, null, 'Setor'],
  });
  assert.deepEqual(result.disposal_steps, ['Bilas', 'Setor']);
});

test('normalizeAndValidateResult: disposal_steps hilang → langkah bawaan', () => {
  const payload = validPayload();
  delete payload.disposal_steps;
  const result = normalizeAndValidateResult(payload);
  assert.equal(result.disposal_steps.length, 2);
});

test('normalizeAndValidateResult: recycle_tips hilang → array kosong', () => {
  const payload = validPayload();
  delete payload.recycle_tips;
  assert.deepEqual(normalizeAndValidateResult(payload).recycle_tips, []);
});

test('normalizeAndValidateResult: impact_fact kosong → teks bawaan', () => {
  const result = normalizeAndValidateResult({ ...validPayload(), impact_fact: '' });
  assert.ok(result.impact_fact.length > 0);
});

test('stripJsonFences: membuang pembungkus markdown', () => {
  assert.equal(stripJsonFences('```json\n{"a":1}\n```'), '{"a":1}');
  assert.equal(stripJsonFences('```\n{"a":1}\n```'), '{"a":1}');
});

test('stripJsonFences: mengambil objek dari teks di sekitarnya', () => {
  assert.equal(stripJsonFences('Ini hasilnya: {"a":1} semoga membantu'), '{"a":1}');
});

test('stripJsonFences: JSON polos tidak berubah', () => {
  assert.equal(stripJsonFences('{"a":1}'), '{"a":1}');
});

const okBase64 = 'A'.repeat(64);

test('validateClassifyRequest: request valid', () => {
  const result = validateClassifyRequest({ imageBase64: okBase64, mimeType: 'image/jpeg' });
  assert.deepEqual(result, { ok: true, mimeType: 'image/jpeg' });
});

test('validateClassifyRequest: MIME huruf besar dinormalkan', () => {
  const result = validateClassifyRequest({ imageBase64: okBase64, mimeType: 'IMAGE/PNG' });
  assert.deepEqual(result, { ok: true, mimeType: 'image/png' });
});

test('validateClassifyRequest: MIME tidak diizinkan ditolak', () => {
  for (const mimeType of ['image/gif', 'application/pdf', 'text/html', '']) {
    const result = validateClassifyRequest({ imageBase64: okBase64, mimeType });
    assert.equal(result.ok, false, `seharusnya ditolak: ${mimeType}`);
  }
});

test('validateClassifyRequest: image/jpg (tanpa jpeg) ditolak sesuai allow-list server', () => {
  assert.equal(validateClassifyRequest({ imageBase64: okBase64, mimeType: 'image/jpg' }).ok, false);
});

test('validateClassifyRequest: body kosong atau field hilang ditolak', () => {
  assert.equal(validateClassifyRequest(undefined).ok, false);
  assert.equal(validateClassifyRequest({}).ok, false);
  assert.equal(validateClassifyRequest({ mimeType: 'image/jpeg' }).ok, false);
  assert.equal(validateClassifyRequest({ imageBase64: okBase64 }).ok, false);
});

test('validateClassifyRequest: base64 terlalu pendek ditolak', () => {
  assert.equal(validateClassifyRequest({ imageBase64: 'abc', mimeType: 'image/jpeg' }).ok, false);
});

test('validateClassifyRequest: tipe data salah ditolak', () => {
  assert.equal(validateClassifyRequest({ imageBase64: 123, mimeType: 'image/jpeg' }).ok, false);
  assert.equal(validateClassifyRequest({ imageBase64: okBase64, mimeType: 5 }).ok, false);
});

test('validateClassifyRequest: ukuran > 10 MB ditolak', () => {
  const tooBigLength = Math.ceil((MAX_IMAGE_BYTES * 4) / 3) + 100;
  const result = validateClassifyRequest({
    imageBase64: 'A'.repeat(tooBigLength),
    mimeType: 'image/jpeg',
  });
  assert.equal(result.ok, false);
  assert.match(result.error, /10 MB/);
});

test('validateClassifyRequest: tepat di bawah batas 10 MB diterima', () => {
  const okLength = Math.floor((MAX_IMAGE_BYTES * 4) / 3) - 10;
  const result = validateClassifyRequest({
    imageBase64: 'A'.repeat(okLength),
    mimeType: 'image/webp',
  });
  assert.equal(result.ok, true);
});
