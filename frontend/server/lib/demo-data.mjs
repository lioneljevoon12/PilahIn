// Data SIMULASI untuk server demo (npm run server:demo). Bukan keluaran model sungguhan.
// Dipakai agar app bisa dicoba penuh tanpa kuota Gemini. Setiap entri dijaga tes agar selalu
// lolos validator server yang sama dengan jalur sungguhan (test/demo-data.test.mjs).

const pet = {
  item_name: 'Botol plastik PET (air mineral)',
  category: 'anorganik',
  confidence: 'tinggi',
  material: 'pet',
  packaging: { resin_code: '1 (PET)', is_multilayer: false, note: 'Kode daur ulang 1 terlihat di dasar botol.' },
  disposal_steps: ['Kosongkan sisa air, lepas tutup dan label.', 'Bilas singkat lalu pipihkan botol.', 'Setor ke bank sampah atau masukkan ke tempat sampah anorganik.'],
  upcycle_ideas: [{ title: 'Pot tanaman dari botol', steps: ['Potong botol pada bagian tengah.', 'Lubangi dasarnya untuk drainase.', 'Isi tanah lalu tanam bibit.'] }],
  recycle_tips: ['Tutup botol dikumpulkan terpisah karena bahannya berbeda.', 'Botol bening yang bersih biasanya lebih dihargai pengepul.'],
  impact_fact: 'Botol PET dapat didaur ulang menjadi serat kain dan botol baru.',
};

const kardus = {
  item_name: 'Kardus bekas',
  category: 'anorganik',
  confidence: 'tinggi',
  material: 'kardus',
  packaging: null,
  disposal_steps: ['Lipat dan ratakan kardus.', 'Jaga tetap kering.', 'Setor ke bank sampah atau pengepul.'],
  upcycle_ideas: [],
  recycle_tips: ['Kardus yang kering dan bersih lebih mudah didaur ulang.'],
  impact_fact: 'Daur ulang kardus mengurangi kebutuhan serat kayu baru.',
};

const baterai = {
  item_name: 'Baterai bekas',
  category: 'b3',
  confidence: 'tinggi',
  material: 'none',
  packaging: null,
  disposal_steps: ['Simpan terpisah di wadah tertutup.', 'Bawa ke titik pengumpulan limbah B3.'],
  upcycle_ideas: [],
  recycle_tips: [],
  impact_fact: 'Satu baterai bekas dapat mencemari air tanah jika dibuang sembarangan.',
};

const kulitPisang = {
  item_name: 'Kulit pisang',
  category: 'organik',
  confidence: 'tinggi',
  material: 'none',
  packaging: null,
  disposal_steps: ['Masukkan ke tempat sampah organik.', 'Atau jadikan kompos bersama sisa dapur lain.'],
  upcycle_ideas: [],
  recycle_tips: ['Potong kecil-kecil supaya cepat terurai menjadi kompos.'],
  impact_fact: 'Sampah organik yang dikomposkan tidak menghasilkan gas metana di TPA.',
};

const sachet = {
  item_name: 'Sachet kopi',
  category: 'residu',
  confidence: 'sedang',
  material: 'none',
  packaging: { resin_code: null, is_multilayer: true, note: 'Kemasan berlapis foil sulit didaur ulang.' },
  disposal_steps: ['Buang ke tempat sampah residu.', 'Kurangi pemakaian kemasan sachet bila bisa.'],
  upcycle_ideas: [],
  recycle_tips: [],
  impact_fact: 'Kemasan multilayer sulit dipisahkan sehingga jarang didaur ulang.',
};

/** Hasil dengan pertanyaan lanjutan (untuk mencoba alur klarifikasi di app). */
const botolRagu = {
  ...pet,
  confidence: 'sedang',
  follow_up: { question: 'Botolnya masih ada isinya?', options: ['Masih ada isi', 'Sudah kosong'] },
};

/** Urutan hasil untuk foto: bergilir supaya semua kategori bisa dilihat. */
export const PHOTO_RESULTS = [pet, baterai, kulitPisang, kardus, sachet, botolRagu];

/** Hasil untuk teks, dipilih lewat kata kunci; selain itu bergilir dari PHOTO_RESULTS. */
export const TEXT_KEYWORDS = [
  [/baterai|aki|lampu|obat/i, baterai],
  [/kardus|kertas|koran/i, kardus],
  [/pisang|sisa|nasi|sayur|buah|organik/i, kulitPisang],
  [/sachet|kemasan|tisu|popok|puntung/i, sachet],
  [/botol|plastik|gelas|pet/i, pet],
];

export const AUDIT_RESULT = {
  items: [
    { item_name: 'Botol plastik PET', category: 'anorganik', material: 'pet', note: 'Bilas dan pipihkan sebelum disetor.' },
    { item_name: 'Kulit pisang', category: 'organik', material: 'none', note: 'Bisa dikomposkan.' },
    { item_name: 'Baterai AA bekas', category: 'b3', material: 'none', note: 'Jangan dibuang ke tong biasa.' },
    { item_name: 'Sachet kopi', category: 'residu', material: 'none', note: 'Kemasan berlapis foil sulit didaur ulang.' },
  ],
  summary: 'Campuran botol plastik, sisa makanan, baterai, dan sachet.',
};

/** Memilih hasil untuk satu permintaan. [counter] membuat urutan foto bergilir. */
export function pickDemoResult({ hasImage, text, counter }) {
  if (hasImage) return PHOTO_RESULTS[counter % PHOTO_RESULTS.length];
  const t = typeof text === 'string' ? text : '';
  for (const [pattern, result] of TEXT_KEYWORDS) {
    if (pattern.test(t)) return result;
  }
  return PHOTO_RESULTS[counter % PHOTO_RESULTS.length];
}
