// Server DEMO: kode server PilahIn yang ASLI (validasi, aturan audit, /api/prices dengan data
// harga sungguhan, batas laju, dll.), tetapi Gemini diganti jawaban SIMULASI.
//
// Untuk mencoba app tanpa kredensial atau kuota Gemini. Isi hasil AI (nama benda, langkah,
// tips) adalah data contoh, BUKAN keluaran model. Jangan dipakai di produksi.
//
//   npm run server:demo            (port 8082; ubah dengan DEMO_PORT)

import { app, setGenAIClientFactoryForTests } from '../index.mjs';
import { AUDIT_RESULT, pickDemoResult } from '../lib/demo-data.mjs';

const PORT = Number(process.env.DEMO_PORT) || 8082;
let counter = 0;

setGenAIClientFactoryForTests(() => ({
  models: {
    generateContent: async (request) => {
      const parts = request.contents.parts;
      const schema = JSON.stringify(request.config?.responseSchema || {});
      const isAudit = schema.includes('"items"') && schema.includes('"summary"');
      if (isAudit) return { text: JSON.stringify(AUDIT_RESULT) };

      const hasImage = parts.some((p) => p.inlineData);
      const text = parts.filter((p) => typeof p.text === 'string').map((p) => p.text).join(' ');
      const result = pickDemoResult({ hasImage, text, counter });
      counter += 1;
      return { text: JSON.stringify(result) };
    },
  },
}));

app.listen(PORT, '0.0.0.0', () => {
  console.log('');
  console.log('=== SERVER DEMO PilahIn ===');
  console.log(`Berjalan di port ${PORT} (semua antarmuka jaringan).`);
  console.log('Jawaban AI adalah SIMULASI, bukan keluaran Gemini. Data harga dan aturan server asli.');
  console.log('Hentikan dengan Ctrl+C.');
});
