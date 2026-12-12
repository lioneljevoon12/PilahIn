# PilahIn — Foto, pilah, selamatkan bumi

PilahIn adalah aplikasi web mobile-first yang membantu masyarakat Indonesia memilah sampah dengan benar. Cukup ambil foto atau unggah gambar sampah dari galeri, dan AI akan mengidentifikasi kategorinya (Organik, Anorganik, B3, atau Residu), memberikan langkah pembuangan yang tepat, tips daur ulang, serta fakta dampak lingkungannya.

Selaras dengan **SDG 11 (Kota dan Pemukiman yang Berkelanjutan)** dan **SDG 12 (Konsumsi dan Produksi yang Bertanggung Jawab)**. Dibuat untuk **DevFest 2026 Surabaya**.

## Fitur Utama
- **Dua input terpisah**: tombol **Ambil Foto** (langsung membuka kamera belakang di HP) dan **Unggah dari Galeri**.
- **Validasi & kompresi otomatis di perangkat**: hanya menerima JPG, PNG, WebP (maks. 10 MB) dan mengompres sisi terpanjang maks. 1024px (JPEG kualitas 0.8) sebelum dikirim.
- **Klasifikasi 5 kategori**: Organik, Anorganik, Sampah B3 (dengan banner peringatan keselamatan oranye), Residu, dan Tidak Yakin.
- **Panduan praktis Bahasa Indonesia**: langkah membuang bernomor, tips daur ulang, dan fakta dampak lingkungan.
- **Penghitung sesi di memori**: menampilkan jumlah sampah yang berhasil dipilah selama sesi aktif tanpa database.
- **Ketahanan API**: batas waktu 20 detik, retry otomatis 1 kali, validasi JSON ketat, serta rate limit 20 permintaan/menit per IP di backend.

## Tech Stack
- **Frontend**: React, TypeScript, Vite, Tailwind CSS, `lucide-react`, `framer-motion`
- **Backend**: Node.js, Express (`POST /api/classify`, `GET /api/health`)
- **AI**: Google Gemini API (`gemini-2.5-flash`) dengan Structured Output JSON (`responseMimeType: application/json` + `responseSchema`, `temperature: 0.2`)
- **Deploy**: Docker (multi-stage build) & Google Cloud Run

## Menjalankan Secara Lokal

1. Salin file contoh environment variable:
   ```bash
   cp .env.example .env
   ```
2. Isi `GEMINI_API_KEY` di file `.env` (jangan pernah memasukkan API key ke kode frontend atau Git).
3. Pasang dependensi:
   ```bash
   npm install
   ```
4. Build frontend dan jalankan server:
   ```bash
   npm run build
   GEMINI_API_KEY=your_api_key_here npm start
   ```
   Atau untuk mode pengembangan:
   - Terminal 1 (backend di port 8080): `GEMINI_API_KEY=your_api_key_here npm start`
   - Terminal 2 (frontend Vite): `npm run dev`
5. Cek kesehatan server:
   ```bash
   curl http://localhost:8080/api/health
   # Output: {"status":"ok"}
   ```

## Variabel Lingkungan (Environment Variables)
| Variabel | Wajib | Default | Keterangan |
|---|---|---|---|
| `GEMINI_API_KEY` | Ya | - | API key Gemini untuk backend Express (tidak pernah dikirim ke frontend) |
| `PORT` | Tidak | `8080` | Port HTTP server (otomatis disediakan oleh Cloud Run) |

## Deploy ke Google Cloud Run

1. Pastikan Google Cloud CLI (`gcloud`) sudah terpasang dan terautentikasi.
2. Deploy langsung dari source menggunakan `Dockerfile`:
   ```bash
   gcloud run deploy pilahin \
     --source . \
     --region asia-southeast2 \
     --allow-unauthenticated \
     --set-env-vars GEMINI_API_KEY="MASUKKAN_API_KEY_DI_SINI"
   ```
   *(Disarankan menggunakan Secret Manager di produksi dengan `--set-secrets GEMINI_API_KEY=gemini-api-key:latest`.)*

## Menjalankan via Docker Lokal
```bash
docker build -t pilahin .
docker run -p 8080:8080 -e GEMINI_API_KEY="MASUKKAN_API_KEY_DI_SINI" pilahin
```

## Catatan Privasi
- **Foto tidak disimpan** di server, browser storage, maupun database.
- Foto hanya diproses sementara di memori untuk klasifikasi oleh Gemini API, lalu dibuang.
- Foto dan API key **tidak pernah dicatat di log**.
- Aplikasi berjalan tanpa login, tanpa akun, dan tanpa pelacakan pengguna.
