import { GoogleGenAI, Type } from '@google/genai';
import {
  GEMINI_SYSTEM_INSTRUCTION,
  MAX_RETRIES,
  REQUEST_TIMEOUT_MS,
} from '../constants';
import {
  ClassificationResult,
  ConfidenceLevel,
  ErrorKind,
  PreparedImage,
  WasteCategory,
} from '../types';

export class ClassifyServiceError extends Error {
  public readonly kind: ErrorKind;
  public readonly title: string;
  public readonly detail?: string;

  constructor(kind: ErrorKind, title: string, message: string, detail?: string) {
    super(message);
    this.name = 'ClassifyServiceError';
    this.kind = kind;
    this.title = title;
    this.detail = detail;
  }
}

const VALID_CATEGORIES = new Set<string>(Object.values(WasteCategory));
const VALID_CONFIDENCES = new Set<string>(Object.values(ConfidenceLevel));

const CLASSIFICATION_RESPONSE_SCHEMA = {
  type: Type.OBJECT,
  properties: {
    item_name: {
      type: Type.STRING,
      description: 'Nama benda utama pada foto, mis. Botol plastik PET',
    },
    category: {
      type: Type.STRING,
      description: 'Kategori sampah di Indonesia: organik, anorganik, b3, residu, atau tidak_yakin',
    },
    confidence: {
      type: Type.STRING,
      description: 'Tingkat keyakinan: tinggi, sedang, atau rendah',
    },
    disposal_steps: {
      type: Type.ARRAY,
      items: { type: Type.STRING },
      description: 'Maksimal 4 langkah singkat cara membuang yang benar',
    },
    recycle_tips: {
      type: Type.ARRAY,
      items: { type: Type.STRING },
      description: 'Maksimal 3 tips daur ulang, boleh kosong untuk residu atau b3',
    },
    impact_fact: {
      type: Type.STRING,
      description: 'Satu fakta singkat dampak lingkungan',
    },
  },
  required: [
    'item_name',
    'category',
    'confidence',
    'disposal_steps',
    'recycle_tips',
    'impact_fact',
  ],
  propertyOrdering: [
    'item_name',
    'category',
    'confidence',
    'disposal_steps',
    'recycle_tips',
    'impact_fact',
  ],
};

function stripJsonFences(raw: string): string {
  const trimmed = raw.trim();
  const fencedMatch = trimmed.match(/^```(?:json)?\s*([\s\S]*?)\s*```$/i);
  if (fencedMatch && fencedMatch[1]) {
    return fencedMatch[1].trim();
  }
  const firstBrace = trimmed.indexOf('{');
  const lastBrace = trimmed.lastIndexOf('}');
  if (firstBrace !== -1 && lastBrace > firstBrace) {
    return trimmed.slice(firstBrace, lastBrace + 1);
  }
  return trimmed;
}

export function validateClassificationPayload(data: unknown): ClassificationResult {
  if (!data || typeof data !== 'object') {
    throw new ClassifyServiceError(
      'invalid_response',
      'Hasil AI tidak terbaca',
      'Format jawaban dari sistem tidak sesuai. Silakan coba lagi.'
    );
  }

  const record = data as Record<string, unknown>;
  const itemName =
    typeof record.item_name === 'string' ? record.item_name.trim() : '';
  const rawCategory =
    typeof record.category === 'string' ? record.category.trim().toLowerCase() : '';
  const rawConfidence =
    typeof record.confidence === 'string'
      ? record.confidence.trim().toLowerCase()
      : '';
  const impactFact =
    typeof record.impact_fact === 'string' ? record.impact_fact.trim() : '';

  if (!itemName || !VALID_CATEGORIES.has(rawCategory)) {
    throw new ClassifyServiceError(
      'invalid_response',
      'Hasil AI tidak lengkap',
      'Kami belum bisa membaca hasil identifikasi dengan benar. Coba foto ulang atau ulangi.'
    );
  }

  const confidence: ConfidenceLevel = VALID_CONFIDENCES.has(rawConfidence)
    ? (rawConfidence as ConfidenceLevel)
    : ConfidenceLevel.SEDANG;

  const disposalSteps = Array.isArray(record.disposal_steps)
    ? record.disposal_steps
        .filter((item): item is string => typeof item === 'string' && item.trim().length > 0)
        .map((item) => item.trim())
        .slice(0, 4)
    : [];

  const recycleTips = Array.isArray(record.recycle_tips)
    ? record.recycle_tips
        .filter((item): item is string => typeof item === 'string' && item.trim().length > 0)
        .map((item) => item.trim())
        .slice(0, 3)
    : [];

  const safeDisposalSteps =
    disposalSteps.length > 0
      ? disposalSteps
      : [
          'Pastikan sampah bersih dan terpisah dari jenis sampah lainnya.',
          'Buang pada tempat sampah sesuai kategori yang tersedia.',
        ];

  const safeImpactFact =
    impactFact ||
    'Memilah sampah dari sumbernya membantu mengurangi timbunan sampah di TPA dan memudahkan proses daur ulang.';

  return {
    item_name: itemName,
    category: rawCategory as WasteCategory,
    confidence,
    disposal_steps: safeDisposalSteps,
    recycle_tips: recycleTips,
    impact_fact: safeImpactFact,
  };
}

async function withTimeout<T,>(promise: Promise<T>, timeoutMs: number): Promise<T> {
  let timeoutId: ReturnType<typeof setTimeout> | undefined;
  const timeoutPromise = new Promise<never>((_, reject) => {
    timeoutId = setTimeout(() => {
      reject(
        new ClassifyServiceError(
          'timeout',
          'Waktu analisis habis',
          'Koneksi sedang lambat sehingga analisis melebihi 20 detik. Silakan coba lagi.'
        )
      );
    }, timeoutMs);
  });

  try {
    return await Promise.race([promise, timeoutPromise]);
  } finally {
    if (timeoutId !== undefined) {
      clearTimeout(timeoutId);
    }
  }
}

/**
 * Attempts to classify via the relative backend endpoint /api/classify.
 * Returns null if the endpoint is not available (e.g. 404 in static preview).
 * Throws on network failure or server error.
 */
async function classifyViaBackend(image: PreparedImage): Promise<ClassificationResult | null> {
  const controller = new AbortController();
  const timeoutId = setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS);

  try {
    const response = await fetch('/api/classify', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        imageBase64: image.base64,
        mimeType: image.mimeType,
      }),
      signal: controller.signal,
    });

    const contentType = response.headers.get('content-type') || '';

    // If endpoint not found or returns HTML (static preview environment), return null for direct fallback
    if (
      response.status === 404 ||
      (response.ok && !contentType.includes('application/json'))
    ) {
      return null;
    }

    if (response.status === 429) {
      throw new ClassifyServiceError(
        'rate_limit',
        'Terlalu banyak permintaan',
        'Kamu mengirim terlalu banyak foto dalam satu menit. Tunggu sebentar lalu coba lagi.'
      );
    }

    if (!response.ok) {
      let serverMsg = 'Server mengalami kendala saat menganalisis foto.';
      let serverDetail: string | undefined;

      if (contentType.includes('application/json')) {
        try {
          const errJson = (await response.json()) as { error?: string; detail?: string };
          if (errJson && typeof errJson.error === 'string' && errJson.error.trim()) {
            serverMsg = errJson.error.trim();
          }
          if (errJson && typeof errJson.detail === 'string' && errJson.detail.trim()) {
            serverDetail = errJson.detail.trim();
          }
        } catch {
          // ignore parsing error
        }
      }

      if (response.status === 400) {
        throw new ClassifyServiceError('invalid_file', 'Foto tidak valid', serverMsg, serverDetail);
      }

      if (response.status === 504) {
        throw new ClassifyServiceError(
          'timeout',
          'Waktu analisis habis',
          'Analisis AI melebihi batas waktu 20 detik. Silakan coba lagi.',
          serverDetail
        );
      }

      throw new ClassifyServiceError('server_error', 'Gagal menganalisis foto', serverMsg, serverDetail);
    }

    const data: unknown = await response.json();
    return validateClassificationPayload(data);
  } finally {
    clearTimeout(timeoutId);
  }
}

/**
 * Direct client call using the official @google/genai SDK in preview / client environments
 */
async function classifyViaDirectGemini(image: PreparedImage): Promise<ClassificationResult> {
  const ai = new GoogleGenAI({ apiKey: process.env.API_KEY, vertexai: true });

  const response = await withTimeout(
    ai.models.generateContent({
      model: 'gemini-3.8-flash',
      contents: {
        role: 'user',
        parts: [
          {
            inlineData: {
              mimeType: image.mimeType,
              data: image.base64,
            },
          },
          {
            text: 'Identifikasi sampah utama pada gambar ini dan berikan panduan pemilahannya dalam JSON sesuai skema.',
          },
        ],
      },
      config: {
        systemInstruction: GEMINI_SYSTEM_INSTRUCTION,
        temperature: 0.2,
        responseMimeType: 'application/json',
        responseSchema: CLASSIFICATION_RESPONSE_SCHEMA,
      },
    }),
    REQUEST_TIMEOUT_MS
  );

  const rawText = response.text;
  if (!rawText) {
    throw new ClassifyServiceError(
      'invalid_response',
      'Respons AI kosong',
      'AI tidak mengembalikan hasil analisis. Silakan coba foto ulang.'
    );
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(stripJsonFences(rawText));
  } catch (parseErr) {
    throw new ClassifyServiceError(
      'invalid_response',
      'Hasil AI tidak valid',
      'Respons dari AI tidak dapat dibaca dengan benar. Silakan coba lagi.',
      parseErr instanceof Error ? parseErr.message : String(parseErr)
    );
  }

  return validateClassificationPayload(parsed);
}

async function executeSingleAttempt(image: PreparedImage): Promise<ClassificationResult> {
  if (typeof navigator !== 'undefined' && !navigator.onLine) {
    throw new ClassifyServiceError(
      'offline',
      'Tidak ada koneksi internet',
      'Pastikan perangkatmu terhubung ke internet lalu coba lagi.'
    );
  }

  // 1. Try relative backend endpoint (/api/classify)
  try {
    const backendResult = await classifyViaBackend(image);
    if (backendResult !== null) {
      return backendResult;
    }
  } catch (backendErr) {
    // If backend request failed because of network fetch error (e.g. TypeError: Failed to fetch in preview iframe),
    // automatically fall back to direct Gemini SDK call
    const isNetworkOrFetchError =
      backendErr instanceof TypeError ||
      (backendErr instanceof Error &&
        (backendErr.message.includes('Failed to fetch') ||
          backendErr.message.includes('NetworkError') ||
          backendErr.message.includes('Load failed')));

    if (isNetworkOrFetchError) {
      console.warn(
        '[PilahIn] Backend /api/classify tidak dapat dijangkau di preview ini. Beralih ke Gemini SDK langsung...',
        backendErr
      );
      return await classifyViaDirectGemini(image);
    }

    // If error was rate limit or invalid file from backend, don't fallback to direct client
    if (
      backendErr instanceof ClassifyServiceError &&
      (backendErr.kind === 'rate_limit' || backendErr.kind === 'invalid_file')
    ) {
      throw backendErr;
    }

    // Try direct Gemini as fallback
    try {
      return await classifyViaDirectGemini(image);
    } catch {
      throw backendErr;
    }
  }

  // 2. If endpoint returned 404 (static server preview), run direct Gemini call
  return await classifyViaDirectGemini(image);
}

export async function classifyWasteImage(image: PreparedImage): Promise<ClassificationResult> {
  let lastError: unknown;

  for (let attempt = 0; attempt <= MAX_RETRIES; attempt += 1) {
    try {
      return await executeSingleAttempt(image);
    } catch (err) {
      lastError = err;

      // Do not retry non-transient errors
      if (
        err instanceof ClassifyServiceError &&
        (err.kind === 'offline' || err.kind === 'invalid_file' || err.kind === 'rate_limit')
      ) {
        throw err;
      }

      if (attempt < MAX_RETRIES) {
        await new Promise((resolve) => setTimeout(resolve, 600));
      }
    }
  }

  if (lastError instanceof ClassifyServiceError) {
    throw lastError;
  }

  const detail = lastError instanceof Error ? `${lastError.name}: ${lastError.message}` : String(lastError);
  throw new ClassifyServiceError(
    'server_error',
    'Gagal menganalisis gambar',
    'Terjadi kendala saat menganalisis sampah. Silakan coba lagi.',
    detail
  );
}
