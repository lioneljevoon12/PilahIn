import test from 'node:test';
import assert from 'node:assert/strict';
import { AUDIT_RESULT, PHOTO_RESULTS, TEXT_KEYWORDS, pickDemoResult } from '../lib/demo-data.mjs';
import { applyFollowUpPolicy, normalizeAndValidateResult } from '../lib/validation.mjs';
import { normalizeAudit } from '../lib/audit.mjs';

// Data simulasi harus selalu lolos validator server yang SAMA dengan jalur sungguhan, supaya
// server demo tidak pernah mengembalikan sesuatu yang akan ditolak di produksi.

const allResults = [...new Set([...PHOTO_RESULTS, ...TEXT_KEYWORDS.map(([, r]) => r)])];

test('setiap hasil simulasi lolos validator klasifikasi tanpa diubah', () => {
  for (const r of allResults) {
    const normalized = normalizeAndValidateResult(r);
    assert.equal(normalized.item_name, r.item_name);
    assert.equal(normalized.category, r.category);
    assert.equal(normalized.material, r.material, `${r.item_name}: bahan tidak boleh dinormalkan menjadi none`);
    assert.equal(normalized.upcycle_ideas.length, r.upcycle_ideas.length, `${r.item_name}: ide kreasi utuh`);
  }
});

test('kebijakan server tetap berlaku: tanpa allowFollowUp, follow_up dihapus', () => {
  for (const r of allResults) {
    const out = applyFollowUpPolicy(normalizeAndValidateResult(r), {});
    assert.equal('follow_up' in out, false);
  }
});

test('hasil dengan pertanyaan lanjutan lolos kebijakan saat diizinkan', () => {
  const withFollowUp = allResults.filter((r) => r.follow_up);
  assert.ok(withFollowUp.length >= 1, 'harus ada satu untuk mencoba alur klarifikasi');
  for (const r of withFollowUp) {
    const out = applyFollowUpPolicy(normalizeAndValidateResult(r), { allowFollowUp: true });
    assert.ok(out.follow_up, 'follow_up dipertahankan');
    assert.notEqual(out.confidence, 'tinggi');
  }
});

test('hasil audit simulasi lolos normalizeAudit utuh dan memuat B3', () => {
  const out = normalizeAudit(AUDIT_RESULT, 'organik');
  assert.equal(out.items.length, AUDIT_RESULT.items.length, 'tidak ada benda yang dibuang');
  assert.ok(out.items.some((i) => i.category === 'b3'));
  assert.ok(out.misplaced.length > 0, 'ada yang salah tempat untuk kantong organik');
});

test('foto bergilir melewati semua kategori', () => {
  const seen = new Set();
  for (let i = 0; i < PHOTO_RESULTS.length; i += 1) {
    seen.add(pickDemoResult({ hasImage: true, text: '', counter: i }).category);
  }
  assert.deepEqual([...seen].sort(), ['anorganik', 'b3', 'organik', 'residu']);
});

test('teks dipilih lewat kata kunci, dan teks lain tetap mendapat hasil', () => {
  assert.equal(pickDemoResult({ hasImage: false, text: 'baterai hp bekas', counter: 0 }).category, 'b3');
  assert.equal(pickDemoResult({ hasImage: false, text: 'kardus pizza', counter: 0 }).material, 'kardus');
  assert.equal(pickDemoResult({ hasImage: false, text: 'kulit pisang', counter: 0 }).category, 'organik');
  assert.ok(pickDemoResult({ hasImage: false, text: 'benda aneh', counter: 3 }));
  assert.ok(pickDemoResult({ hasImage: false, text: undefined, counter: 0 }));
});
