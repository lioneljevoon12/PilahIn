// Validasi murni (tanpa I/O) untuk server PilahIn, dipisah agar mudah dites.

export const ALLOWED_MIME_TYPES = new Set(['image/jpeg', 'image/png', 'image/webp']);
export const VALID_CATEGORIES = new Set(['organik', 'anorganik', 'b3', 'residu', 'tidak_yakin']);
export const VALID_CONFIDENCES = new Set(['tinggi', 'sedang', 'rendah']);

/** Jenis bahan. 'none' dipakai untuk benda yang tidak bisa dijual/didaur ulang. */
export const MATERIALS = [
  'pet',
  'hdpe',
  'pp',
  'ps',
  'ldpe_film',
  'kardus',
  'kertas',
  'kaleng_aluminium',
  'logam_lain',
  'kaca',
  'lainnya',
  'none',
];
const VALID_MATERIALS = new Set(MATERIALS);

export const MAX_IMAGE_BYTES = 10 * 1024 * 1024; // 10 MB
export const MIN_BASE64_LENGTH = 32;

export const MAX_DISPOSAL_STEPS = 4;
export const MAX_RECYCLE_TIPS = 3;

export const MAX_UPCYCLE_IDEAS = 2;
export const MAX_IDEA_TITLE_LENGTH = 60;
export const MIN_IDEA_STEPS = 2;
export const MAX_IDEA_STEPS = 4;
export const MAX_PACKAGING_NOTE_LENGTH = 120;
export const MAX_RESIN_CODE_LENGTH = 40;

/**
 * Membuang pembungkus ```json ... ``` atau teks di luar objek JSON.
 */
export function stripJsonFences(raw) {
  const trimmed = String(raw || '').trim();
  const match = trimmed.match(/^```(?:json)?\s*([\s\S]*?)\s*```$/i);
  if (match && match[1]) {
    return match[1].trim();
  }
  const first = trimmed.indexOf('{');
  const last = trimmed.lastIndexOf('}');
  if (first !== -1 && last > first) {
    return trimmed.slice(first, last + 1);
  }
  return trimmed;
}

function isPlainObject(value) {
  return Boolean(value) && typeof value === 'object' && !Array.isArray(value);
}

function cleanStringList(value, max) {
  if (!Array.isArray(value)) return [];
  return value
    .filter((s) => typeof s === 'string' && s.trim().length > 0)
    .map((s) => s.trim())
    .slice(0, max);
}

function truncate(text, max) {
  const trimmed = text.trim();
  return trimmed.length > max ? trimmed.slice(0, max).trim() : trimmed;
}

/**
 * Jenis bahan hanya berlaku untuk kategori anorganik (benda yang bisa dijual/didaur ulang).
 * Nilai tak dikenal menjadi 'none'.
 */
export function normalizeMaterial(raw, category) {
  if (category !== 'anorganik') return 'none';
  if (typeof raw !== 'string') return 'none';
  const normalized = raw.trim().toLowerCase();
  return VALID_MATERIALS.has(normalized) ? normalized : 'none';
}

const EMPTY_RESIN_CODE = /^(null|none|n\/a|-|tidak\s+(terlihat|ada|diketahui))$/i;

/**
 * Info kemasan. Mengembalikan null jika bukan objek atau tidak ada isi yang berarti.
 */
export function normalizePackaging(raw) {
  if (!isPlainObject(raw)) return null;

  let resinCode = null;
  if (typeof raw.resin_code === 'string') {
    const trimmed = raw.resin_code.trim();
    if (trimmed.length > 0 && !EMPTY_RESIN_CODE.test(trimmed)) {
      resinCode = truncate(trimmed, MAX_RESIN_CODE_LENGTH);
    }
  }

  const isMultilayer = raw.is_multilayer === true;
  const note = typeof raw.note === 'string' ? truncate(raw.note, MAX_PACKAGING_NOTE_LENGTH) : '';

  if (resinCode === null && !isMultilayer && note.length === 0) return null;

  return { resin_code: resinCode, is_multilayer: isMultilayer, note };
}

/**
 * Ide kreasi dari bekas. Hanya untuk kategori anorganik; selain itu selalu kosong,
 * apa pun yang dijawab model (jaring pengaman di luar prompt).
 * Ide tanpa judul atau dengan kurang dari 2 langkah dibuang.
 */
export function normalizeUpcycleIdeas(raw, category) {
  if (category !== 'anorganik') return [];
  if (!Array.isArray(raw)) return [];

  const ideas = [];
  for (const item of raw) {
    if (!isPlainObject(item)) continue;
    const title = typeof item.title === 'string' ? truncate(item.title, MAX_IDEA_TITLE_LENGTH) : '';
    const steps = cleanStringList(item.steps, MAX_IDEA_STEPS);
    if (title.length === 0 || steps.length < MIN_IDEA_STEPS) continue;
    ideas.push({ title, steps });
    if (ideas.length >= MAX_UPCYCLE_IDEAS) break;
  }
  return ideas;
}

/**
 * Memvalidasi dan menormalkan hasil klasifikasi dari model.
 * Melempar Error jika item_name kosong atau kategori tidak dikenal.
 * Field tambahan (material, packaging, upcycle_ideas) bersifat toleran: salah bentuk
 * tidak menggagalkan hasil, melainkan diberi nilai bawaan.
 */
export function normalizeAndValidateResult(payload) {
  if (!payload || typeof payload !== 'object' || Array.isArray(payload)) {
    throw new Error('INVALID_JSON_PAYLOAD: Hasil respons model bukan objek JSON valid');
  }

  const itemName = typeof payload.item_name === 'string' ? payload.item_name.trim() : '';
  const category =
    typeof payload.category === 'string' ? payload.category.trim().toLowerCase() : '';
  const rawConfidence =
    typeof payload.confidence === 'string' ? payload.confidence.trim().toLowerCase() : '';
  const impactFact =
    typeof payload.impact_fact === 'string' ? payload.impact_fact.trim() : '';

  if (!itemName || !VALID_CATEGORIES.has(category)) {
    throw new Error(
      `INVALID_JSON_FIELDS: item_name="${itemName}", category="${category}" (wajib: ${Array.from(
        VALID_CATEGORIES
      ).join(', ')})`
    );
  }

  const confidence = VALID_CONFIDENCES.has(rawConfidence) ? rawConfidence : 'sedang';
  const disposalSteps = cleanStringList(payload.disposal_steps, MAX_DISPOSAL_STEPS);
  const recycleTips = cleanStringList(payload.recycle_tips, MAX_RECYCLE_TIPS);

  return {
    item_name: itemName,
    category,
    confidence,
    material: normalizeMaterial(payload.material, category),
    packaging: normalizePackaging(payload.packaging),
    disposal_steps:
      disposalSteps.length > 0
        ? disposalSteps
        : [
            'Pisahkan benda ini dari jenis sampah lain.',
            'Buang ke wadah sampah yang sesuai dengan kategorinya.',
          ],
    upcycle_ideas: normalizeUpcycleIdeas(payload.upcycle_ideas, category),
    recycle_tips: recycleTips,
    follow_up: normalizeFollowUp(payload.follow_up),
    impact_fact:
      impactFact ||
      'Memilah sampah dari rumah membantu menekan jumlah sampah yang berakhir di TPA.',
  };
}

// ---------------------------------------------------------------- pertanyaan lanjutan

export const MAX_FOLLOW_UP_QUESTION_LENGTH = 100;
export const MIN_FOLLOW_UP_OPTIONS = 2;
export const MAX_FOLLOW_UP_OPTIONS = 4;
export const MAX_FOLLOW_UP_OPTION_LENGTH = 40;
export const MAX_CLARIFICATION_ANSWER_LENGTH = 100;

function collapse(text) {
  // eslint-disable-next-line no-control-regex
  return text.replace(/[\u0000-\u001F\u007F]+/g, ' ').replace(/\s+/g, ' ').trim();
}

/**
 * Pertanyaan lanjutan dari model: satu pertanyaan dengan 2 sampai 4 pilihan jawaban singkat
 * yang saling berbeda. Mengembalikan null jika tidak layak (pertanyaan kosong atau
 * pilihan kurang dari 2 setelah dirapikan).
 */
export function normalizeFollowUp(raw) {
  if (!isPlainObject(raw)) return null;

  const question =
    typeof raw.question === 'string' ? truncate(collapse(raw.question), MAX_FOLLOW_UP_QUESTION_LENGTH) : '';
  if (question.length === 0) return null;

  const seen = new Set();
  const options = [];
  if (Array.isArray(raw.options)) {
    for (const item of raw.options) {
      if (typeof item !== 'string') continue;
      const option = truncate(collapse(item), MAX_FOLLOW_UP_OPTION_LENGTH);
      if (option.length === 0) continue;
      const key = option.toLowerCase();
      if (seen.has(key)) continue;
      seen.add(key);
      options.push(option);
      if (options.length >= MAX_FOLLOW_UP_OPTIONS) break;
    }
  }
  if (options.length < MIN_FOLLOW_UP_OPTIONS) return null;

  return { question, options };
}

/**
 * Kebijakan akhir untuk `follow_up`, dijalankan di server apa pun jawaban model.
 *
 * - Klien tidak meminta (`allowFollowUp` bukan true): field **dihapus** sepenuhnya, sehingga
 *   klien lama (web) tidak pernah melihatnya.
 * - Putaran klarifikasi (`clarified`): selalu null. Maksimal satu putaran.
 * - Selain itu hanya dipertahankan jika benda dikenali sebagai sampah (bukan tidak_yakin)
 *   dan keyakinan sedang atau rendah. Foto buram/bukan sampah tidak pernah memicu pertanyaan.
 */
export function applyFollowUpPolicy(result, { allowFollowUp = false, clarified = false } = {}) {
  if (!result) return result;
  const { follow_up: followUp, ...rest } = result;

  if (allowFollowUp !== true) return rest;
  if (clarified) return { ...rest, follow_up: null };

  const eligible =
    rest.category !== 'tidak_yakin' && (rest.confidence === 'sedang' || rest.confidence === 'rendah');
  return { ...rest, follow_up: eligible ? normalizeFollowUp(followUp) : null };
}

/**
 * Memvalidasi klarifikasi dari klien: pertanyaan yang tadi diajukan dan jawaban yang dipilih.
 * Keduanya hanya data; panjangnya dibatasi.
 * @returns {{ ok: true, clarification: {question: string, answer: string} | null } | { ok: false, error: string, detail: string }}
 */
export function validateClarification(raw) {
  if (raw === undefined || raw === null) return { ok: true, clarification: null };

  if (!isPlainObject(raw) || typeof raw.question !== 'string' || typeof raw.answer !== 'string') {
    return {
      ok: false,
      error: 'Klarifikasi tidak valid. Sertakan pertanyaan dan jawaban berupa teks.',
      detail: 'clarification harus berbentuk { question: string, answer: string }',
    };
  }

  const question = collapse(raw.question);
  const answer = collapse(raw.answer);

  if (question.length === 0 || answer.length === 0) {
    return {
      ok: false,
      error: 'Klarifikasi tidak valid. Pertanyaan dan jawaban tidak boleh kosong.',
      detail: `Panjang pertanyaan: ${question.length}, jawaban: ${answer.length}`,
    };
  }

  if (
    question.length > MAX_FOLLOW_UP_QUESTION_LENGTH ||
    answer.length > MAX_CLARIFICATION_ANSWER_LENGTH
  ) {
    return {
      ok: false,
      error: 'Klarifikasi terlalu panjang.',
      detail: `Maksimal ${MAX_FOLLOW_UP_QUESTION_LENGTH} karakter untuk pertanyaan dan ${MAX_CLARIFICATION_ANSWER_LENGTH} untuk jawaban.`,
    };
  }

  return { ok: true, clarification: { question, answer } };
}

export const MIN_TEXT_LENGTH = 2;
export const MAX_TEXT_LENGTH = 200;
// Batas kasar sebelum teks dirapikan, agar string raksasa tidak diproses sama sekali.
const MAX_RAW_TEXT_LENGTH = 2000;

/**
 * Memvalidasi body request /api/classify-text.
 * Teks dirapikan: karakter kontrol dan spasi/baris baru beruntun menjadi satu spasi.
 * @returns {{ ok: true, text: string } | { ok: false, error: string, detail: string }}
 */
export function validateClassifyTextRequest(body) {
  const raw = body && typeof body === 'object' ? body.text : undefined;

  if (typeof raw !== 'string') {
    return {
      ok: false,
      error: 'Teks tidak valid. Tulis nama benda yang ingin dipilah.',
      detail: `Tipe text: ${raw === undefined ? 'tidak ada' : typeof raw}`,
    };
  }

  if (raw.length > MAX_RAW_TEXT_LENGTH) {
    return {
      ok: false,
      error: `Teks terlalu panjang. Maksimal ${MAX_TEXT_LENGTH} karakter.`,
      detail: `Panjang: ${raw.length}`,
    };
  }

  // eslint-disable-next-line no-control-regex
  const text = raw.replace(/[\u0000-\u001F\u007F]+/g, ' ').replace(/\s+/g, ' ').trim();

  if (text.length < MIN_TEXT_LENGTH) {
    return {
      ok: false,
      error: `Teks terlalu pendek. Tulis minimal ${MIN_TEXT_LENGTH} karakter.`,
      detail: `Panjang: ${text.length}`,
    };
  }

  if (text.length > MAX_TEXT_LENGTH) {
    return {
      ok: false,
      error: `Teks terlalu panjang. Maksimal ${MAX_TEXT_LENGTH} karakter.`,
      detail: `Panjang: ${text.length}`,
    };
  }

  return { ok: true, text };
}

/**
 * Hasil dari teks tidak boleh memuat kode resin: tanpa foto, tidak ada yang bisa "dibaca".
 * Jika setelah itu info kemasan tidak berisi apa pun, packaging menjadi null.
 */
export function stripResinCode(result) {
  if (!result || !result.packaging) return result;
  return { ...result, packaging: normalizePackaging({ ...result.packaging, resin_code: null }) };
}

/**
 * Memvalidasi body request /api/classify.
 * @returns {{ ok: true, mimeType: string } | { ok: false, error: string, detail: string }}
 */
export function validateClassifyRequest(body) {
  const { imageBase64, mimeType } = body || {};

  if (
    typeof imageBase64 !== 'string' ||
    imageBase64.length < MIN_BASE64_LENGTH ||
    typeof mimeType !== 'string' ||
    !ALLOWED_MIME_TYPES.has(mimeType.toLowerCase())
  ) {
    return {
      ok: false,
      error: 'Data foto tidak valid. Gunakan gambar JPG, PNG, atau WebP.',
      detail: `MimeType: ${mimeType || 'kosong'}, Ukuran base64: ${
        typeof imageBase64 === 'string' ? imageBase64.length : 0
      }`,
    };
  }

  const estimatedBytes = Math.floor((imageBase64.length * 3) / 4);
  if (estimatedBytes > MAX_IMAGE_BYTES) {
    return {
      ok: false,
      error: 'Ukuran foto melebihi batas maksimal 10 MB.',
      detail: `Ukuran: ${(estimatedBytes / (1024 * 1024)).toFixed(2)} MB`,
    };
  }

  return { ok: true, mimeType: mimeType.toLowerCase() };
}
