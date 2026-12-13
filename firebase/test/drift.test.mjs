// Memastikan aturan Firestore tidak menyimpang dari model di app. Tidak butuh emulator: hanya
// membaca berkas, jadi bisa dijalankan kapan saja dengan `node --test firebase/test/drift.test.mjs`.

import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const RULES_PATH = path.resolve(here, '../firestore.rules');
const ROOT = path.resolve(here, '../..');

function enumValues(file, enumName) {
  const source = fs.readFileSync(path.join(ROOT, file), 'utf8');
  const block = source.match(new RegExp(`enum\\s+${enumName}\\s*\\{([\\s\\S]*?);`));
  assert.ok(block, `enum ${enumName} tidak ditemukan di ${file}`);
  return [...block[1].matchAll(/\('([a-z0-9_]+)'\)/g)].map((m) => m[1]);
}

function ruleList(source, field) {
  const match = source.match(new RegExp(`data\\.${field} in \\[([\\s\\S]*?)\\]`));
  assert.ok(match, `daftar ${field} tidak ditemukan di firestore.rules`);
  return [...match[1].matchAll(/'([a-z0-9_]+)'/g)].map((m) => m[1]);
}

test('nilai di aturan sama dengan enum di app (tidak menyimpang)', () => {
  const rules = fs.readFileSync(RULES_PATH, 'utf8');
  const categories = enumValues('mobile/lib/models/enums.dart', 'WasteCategory').filter((c) => c !== 'tidak_yakin');
  assert.deepEqual([...ruleList(rules, 'category')].sort(), [...categories].sort());
  assert.deepEqual([...ruleList(rules, 'material')].sort(), [...enumValues('mobile/lib/models/enums.dart', 'WasteMaterial')].sort());
  assert.deepEqual([...ruleList(rules, 'source')].sort(), [...enumValues('mobile/lib/models/history_entry.dart', 'HistorySource')].sort());
});

test('field di aturan sama dengan yang ditulis app', () => {
  const rules = fs.readFileSync(RULES_PATH, 'utf8');
  const app = fs.readFileSync(path.join(ROOT, 'mobile/lib/services/cloud_history_store.dart'), 'utf8');
  const writtenEntry = [...app.match(/static Map<String, Object\?> documentFromEntry[\s\S]*?\};/)[0].matchAll(/'([a-z_]+)':/g)].map((m) => m[1]);
  const ruleEntry = rules.match(/function validEntry[\s\S]*?hasOnly\(\[([^\]]*)\]/)[1].match(/'([a-z_]+)'/g).map((s) => s.replaceAll("'", ''));
  assert.deepEqual([...writtenEntry].sort(), [...ruleEntry].sort());
});
