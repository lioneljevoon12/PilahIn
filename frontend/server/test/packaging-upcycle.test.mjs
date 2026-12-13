import test from 'node:test';
import assert from 'node:assert/strict';
import {
  MATERIALS,
  normalizeAndValidateResult,
  normalizeMaterial,
  normalizePackaging,
  normalizeUpcycleIdeas,
} from '../lib/validation.mjs';

const base = (overrides = {}) => ({
  item_name: 'Botol plastik PET',
  category: 'anorganik',
  confidence: 'tinggi',
  material: 'pet',
  packaging: { resin_code: '1 (PET)', is_multilayer: false, note: '' },
  disposal_steps: ['Bilas.', 'Pipihkan.'],
  upcycle_ideas: [{ title: 'Pot tanaman', steps: ['Potong botol.', 'Isi tanah.'] }],
  recycle_tips: ['Setor ke bank sampah.'],
  impact_fact: 'Fakta.',
  ...overrides,
});

// ---------------------------------------------------------------- material

test('material: nilai valid pada anorganik diterima', () => {
  for (const m of MATERIALS.filter((x) => x !== 'none')) {
    assert.equal(normalizeMaterial(m, 'anorganik'), m);
  }
});

test('material: huruf besar dan spasi dinormalkan', () => {
  assert.equal(normalizeMaterial('  PET ', 'anorganik'), 'pet');
});

test('material: nilai tak dikenal, hilang, atau bukan string menjadi none', () => {
  assert.equal(normalizeMaterial('titanium', 'anorganik'), 'none');
  assert.equal(normalizeMaterial(undefined, 'anorganik'), 'none');
  assert.equal(normalizeMaterial(42, 'anorganik'), 'none');
});

test('material: selain anorganik selalu none, apa pun jawaban model', () => {
  for (const category of ['organik', 'b3', 'residu', 'tidak_yakin']) {
    assert.equal(normalizeMaterial('pet', category), 'none', category);
  }
});

// --------------------------------------------------------------- packaging

test('packaging: kode resin valid diteruskan', () => {
  const p = normalizePackaging({ resin_code: '  1 (PET) ', is_multilayer: false, note: '' });
  assert.deepEqual(p, { resin_code: '1 (PET)', is_multilayer: false, note: '' });
});

test('packaging: sachet multilayer dengan catatan', () => {
  const p = normalizePackaging({
    resin_code: null,
    is_multilayer: true,
    note: 'Berlapis aluminium foil, tidak bisa didaur ulang.',
  });
  assert.equal(p.resin_code, null);
  assert.equal(p.is_multilayer, true);
  assert.match(p.note, /aluminium/);
});

test('packaging: bukan objek menjadi null', () => {
  for (const bad of [null, undefined, 'teks', 5, [], true]) {
    assert.equal(normalizePackaging(bad), null);
  }
});

test('packaging: tanpa isi yang berarti menjadi null', () => {
  assert.equal(normalizePackaging({ resin_code: null, is_multilayer: false, note: '' }), null);
  assert.equal(normalizePackaging({ resin_code: '  ', is_multilayer: false, note: '   ' }), null);
  assert.equal(normalizePackaging({}), null);
});

test('packaging: kode resin berisi kata "kosong" dianggap tidak ada', () => {
  for (const empty of ['null', 'None', 'N/A', '-', 'tidak terlihat', 'Tidak ada']) {
    const p = normalizePackaging({ resin_code: empty, is_multilayer: true, note: '' });
    assert.equal(p.resin_code, null, empty);
  }
});

test('packaging: is_multilayer hanya true jika boolean true', () => {
  assert.equal(normalizePackaging({ resin_code: '5 (PP)', is_multilayer: 'true' }).is_multilayer, false);
  assert.equal(normalizePackaging({ resin_code: '5 (PP)', is_multilayer: 1 }).is_multilayer, false);
  assert.equal(normalizePackaging({ resin_code: '5 (PP)', is_multilayer: true }).is_multilayer, true);
});

test('packaging: catatan dipotong 120 karakter dan kode resin 40 karakter', () => {
  const p = normalizePackaging({
    resin_code: 'X'.repeat(100),
    is_multilayer: true,
    note: 'a'.repeat(300),
  });
  assert.equal(p.note.length, 120);
  assert.equal(p.resin_code.length, 40);
});

// ----------------------------------------------------------- upcycle ideas

const idea = (title, steps) => ({ title, steps });

test('upcycle: ide valid pada anorganik diteruskan', () => {
  const ideas = normalizeUpcycleIdeas([idea('Pot', ['a', 'b', 'c'])], 'anorganik');
  assert.deepEqual(ideas, [{ title: 'Pot', steps: ['a', 'b', 'c'] }]);
});

test('upcycle: WAJIB kosong untuk kategori selain anorganik (jaring pengaman)', () => {
  const dangerous = [idea('Wadah minum dari botol pestisida', ['a', 'b'])];
  for (const category of ['organik', 'b3', 'residu', 'tidak_yakin']) {
    assert.deepEqual(normalizeUpcycleIdeas(dangerous, category), [], category);
  }
});

test('upcycle: maksimal 2 ide', () => {
  const ideas = normalizeUpcycleIdeas(
    [idea('A', ['1', '2']), idea('B', ['1', '2']), idea('C', ['1', '2'])],
    'anorganik'
  );
  assert.deepEqual(ideas.map((i) => i.title), ['A', 'B']);
});

test('upcycle: langkah dipotong maksimal 4', () => {
  const ideas = normalizeUpcycleIdeas([idea('A', ['1', '2', '3', '4', '5', '6'])], 'anorganik');
  assert.equal(ideas[0].steps.length, 4);
});

test('upcycle: judul dipotong 60 karakter', () => {
  const ideas = normalizeUpcycleIdeas([idea('J'.repeat(200), ['1', '2'])], 'anorganik');
  assert.equal(ideas[0].title.length, 60);
});

test('upcycle: ide tanpa judul atau kurang dari 2 langkah dibuang', () => {
  const ideas = normalizeUpcycleIdeas(
    [
      idea('', ['1', '2']),
      idea('Satu langkah', ['1']),
      idea('Langkah kosong', ['1', '', '  ']),
      idea('Valid', ['1', '2']),
    ],
    'anorganik'
  );
  assert.deepEqual(ideas.map((i) => i.title), ['Valid']);
});

test('upcycle: elemen bukan objek dan bukan array diabaikan', () => {
  assert.deepEqual(normalizeUpcycleIdeas('teks', 'anorganik'), []);
  assert.deepEqual(normalizeUpcycleIdeas(undefined, 'anorganik'), []);
  assert.deepEqual(normalizeUpcycleIdeas([null, 'x', 3, idea('Valid', ['1', '2'])], 'anorganik').length, 1);
});

// ------------------------------------------------- normalizeAndValidateResult

test('hasil lengkap: field baru ikut diteruskan', () => {
  const r = normalizeAndValidateResult(base());
  assert.equal(r.material, 'pet');
  assert.equal(r.packaging.resin_code, '1 (PET)');
  assert.equal(r.upcycle_ideas.length, 1);
});

test('hasil lama tanpa field baru tetap valid dengan nilai bawaan', () => {
  const old = {
    item_name: 'Botol',
    category: 'anorganik',
    confidence: 'tinggi',
    disposal_steps: ['Bilas.'],
    recycle_tips: [],
    impact_fact: 'Fakta.',
  };
  const r = normalizeAndValidateResult(old);
  assert.equal(r.material, 'none');
  assert.equal(r.packaging, null);
  assert.deepEqual(r.upcycle_ideas, []);
});

test('baterai (B3): tidak ada kreasi dan material none', () => {
  const r = normalizeAndValidateResult(
    base({
      item_name: 'Baterai bekas',
      category: 'b3',
      material: 'logam_lain',
      upcycle_ideas: [{ title: 'Mainan dari baterai', steps: ['a', 'b'] }],
    })
  );
  assert.equal(r.category, 'b3');
  assert.deepEqual(r.upcycle_ideas, []);
  assert.equal(r.material, 'none');
});

test('sachet kopi (residu): multilayer dipertahankan, tanpa kreasi dan material', () => {
  const r = normalizeAndValidateResult(
    base({
      item_name: 'Sachet kopi',
      category: 'residu',
      material: 'ldpe_film',
      packaging: { resin_code: null, is_multilayer: true, note: 'Berlapis aluminium foil.' },
      upcycle_ideas: [{ title: 'Dompet dari sachet', steps: ['a', 'b'] }],
    })
  );
  assert.equal(r.category, 'residu');
  assert.equal(r.packaging.is_multilayer, true);
  assert.deepEqual(r.upcycle_ideas, []);
  assert.equal(r.material, 'none');
});

test('field baru yang rusak tidak menggagalkan seluruh hasil', () => {
  const r = normalizeAndValidateResult(
    base({ material: 123, packaging: 'oops', upcycle_ideas: { bukan: 'array' } })
  );
  assert.equal(r.item_name, 'Botol plastik PET');
  assert.equal(r.material, 'none');
  assert.equal(r.packaging, null);
  assert.deepEqual(r.upcycle_ideas, []);
});
