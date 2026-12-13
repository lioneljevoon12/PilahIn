import test from 'node:test';
import assert from 'node:assert/strict';
import { RESPONSE_SCHEMA, SYSTEM_INSTRUCTION } from '../lib/gemini-config.mjs';
import { MATERIALS } from '../lib/validation.mjs';

test('schema: semua properti ada di required dan propertyOrdering', () => {
  const props = Object.keys(RESPONSE_SCHEMA.properties).sort();
  assert.deepEqual([...RESPONSE_SCHEMA.required].sort(), props);
  assert.deepEqual([...RESPONSE_SCHEMA.propertyOrdering].sort(), props);
});

test('schema: field lama dan baru semuanya ada', () => {
  for (const field of [
    'item_name',
    'category',
    'confidence',
    'disposal_steps',
    'recycle_tips',
    'impact_fact',
    'material',
    'packaging',
    'upcycle_ideas',
  ]) {
    assert.ok(RESPONSE_SCHEMA.properties[field], `field ${field} hilang`);
  }
});

test('schema: enum material sama dengan daftar yang dipakai validator', () => {
  assert.deepEqual(RESPONSE_SCHEMA.properties.material.enum, MATERIALS);
});

test('schema: packaging boleh null dan resin_code boleh null', () => {
  assert.equal(RESPONSE_SCHEMA.properties.packaging.nullable, true);
  assert.equal(RESPONSE_SCHEMA.properties.packaging.properties.resin_code.nullable, true);
});

test('schema: ide kreasi punya judul dan langkah', () => {
  const item = RESPONSE_SCHEMA.properties.upcycle_ideas.items;
  assert.deepEqual([...item.required].sort(), ['steps', 'title']);
});

test('prompt: memuat aturan kemasan, material, dan kreasi', () => {
  assert.match(SYSTEM_INSTRUCTION, /kode daur ulang|simbol daur ulang/i);
  assert.match(SYSTEM_INSTRUCTION, /jangan menebak kode/i);
  assert.match(SYSTEM_INSTRUCTION, /sachet/i);
  assert.match(SYSTEM_INSTRUCTION, /is_multilayer/);
  assert.match(SYSTEM_INSTRUCTION, /'residu'/);
  assert.match(SYSTEM_INSTRUCTION, /upcycle_ideas/);
  assert.match(SYSTEM_INSTRUCTION, /HANYA untuk kategori 'anorganik'/);
  assert.match(SYSTEM_INSTRUCTION, /array kosong/);
  assert.match(SYSTEM_INSTRUCTION, /pestisida/);
});

test('prompt: tetap memuat aturan lama (B3 dan tidak_yakin)', () => {
  assert.match(SYSTEM_INSTRUCTION, /B3/);
  assert.match(SYSTEM_INSTRUCTION, /tidak_yakin/);
  assert.match(SYSTEM_INSTRUCTION, /Bahasa Indonesia/);
});

test('prompt: daftar material di prompt cocok dengan enum', () => {
  for (const m of MATERIALS.filter((x) => x !== 'none')) {
    assert.ok(SYSTEM_INSTRUCTION.includes(m), `material ${m} tidak disebut di prompt`);
  }
});
