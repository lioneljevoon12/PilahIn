// Validasi murni (tanpa I/O) untuk server PilahIn, dipisah agar mudah dites.

export const ALLOWED_MIME_TYPES = new Set(['image/jpeg', 'image/png', 'image/webp']);
export const VALID_CATEGORIES = new Set(['organik', 'anorganik', 'b3', 'residu', 'tidak_yakin']);
export const VALID_CONFIDENCES = new Set(['tinggi', 'sedang', 'rendah']);

export const MAX_IMAGE_BYTES = 10 * 1024 * 1024; // 10 MB
export const MIN_BASE64_LENGTH = 32;

export const MAX_DISPOSAL_STEPS = 4;
export const MAX_RECYCLE_TIPS = 3;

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

function cleanStringList(value, max) {
  if (!Array.isArray(value)) return [];
  return value
    .filter((s) => typeof s === 'string' && s.trim().length > 0)
    .map((s) => s.trim())
    .slice(0, max);
}

/**
 * Memvalidasi dan menormalkan hasil klasifikasi dari model.
 * Melempar Error jika item_name kosong atau kategori tidak dikenal.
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
    disposal_steps:
      disposalSteps.length > 0
        ? disposalSteps
        : [
            'Pisahkan benda ini dari jenis sampah lain.',
            'Buang ke wadah sampah yang sesuai dengan kategorinya.',
          ],
    recycle_tips: recycleTips,
    impact_fact:
      impactFact ||
      'Memilah sampah dari rumah membantu menekan jumlah sampah yang berakhir di TPA.',
  };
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
