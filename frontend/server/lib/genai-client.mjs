import { GoogleGenAI } from '@google/genai';

/**
 * Membuat klien Gemini dari environment.
 * - GEMINI_API_KEY → Gemini API biasa.
 * - Jika tidak ada, GOOGLE_CLOUD_PROJECT (+ GOOGLE_CLOUD_LOCATION, default "global") → Vertex AI
 *   dengan Application Default Credentials.
 *
 * Dipakai bersama oleh server dan skrip pengisi harga.
 */
export function createGenAIClient(env = process.env) {
  const geminiKey = env.GEMINI_API_KEY;
  if (geminiKey) {
    return new GoogleGenAI({ apiKey: geminiKey });
  }

  const project = env.GOOGLE_CLOUD_PROJECT;
  if (!project) {
    throw new Error(
      'Kredensial Gemini belum diatur. Isi GEMINI_API_KEY, atau GOOGLE_CLOUD_PROJECT (dan GOOGLE_CLOUD_LOCATION) untuk Vertex AI.'
    );
  }

  return new GoogleGenAI({
    vertexai: true,
    project,
    location: env.GOOGLE_CLOUD_LOCATION || 'global',
  });
}
