# PRD — PilahIn v2 (Flutter)

> Dokumen ini ditulis untuk dikerjakan oleh agen coding (Gemini Antigravity). Kerjakan **per fase, berurutan**. Jangan lompat fase, jangan menambah fitur di luar dokumen ini. Setelah tiap fase: jalankan analisis + tes + build, lakukan tes manual sesuai kriteria penerimaan, lalu commit terpisah.

Terakhir diperbarui: 2026-12-13

---

## 1. Ringkasan

**PilahIn** memotret sampah, Gemini mengklasifikasikannya (organik, anorganik, B3, residu), lalu app menampilkan cara membuang dan tips daur ulang. Saat ini PilahIn berupa web app React + server Node.

Versi 2 adalah **app mobile Flutter** (target utama Android) yang memakai **backend Node yang sama**, dengan fitur baru yang membuatnya lebih berguna dan layak dipakai berulang. Ini proyek pribadi lanjutan, bukan untuk lomba.

### Keputusan arsitektur (sudah disepakati)
- **Klien baru: Flutter**, di folder `mobile/`. UI ditulis ulang di Dart.
- **Backend tetap Node/Express** di `frontend/server/index.mjs`. Semua logika AI (prompt, schema, validasi, harga) hidup di server. **Klien Flutter tidak memanggil Gemini langsung dan tidak memegang kunci apa pun.**
- **Web app React dibekukan** (hanya perbaikan bug, tanpa fitur baru). Perubahan backend harus **aditif** (field baru saja, tidak menghapus/mengubah field lama) supaya web lama tetap jalan.
- **Autentikasi: Firebase.** Setiap pemasang app otomatis mendapat **akun anonim** (tanpa layar login) yang dipakai untuk membatasi pemakaian per pengguna dan, bersama **App Check**, melindungi biaya Gemini. **Login Google bersifat opsional** untuk mencadangkan dan menyinkronkan riwayat. Pengguna selalu bisa memakai semua fitur tanpa login.
- Data pengguna **local-first**: riwayat disimpan lokal; jika pengguna login Google, salinan teks riwayat disinkronkan ke Firestore. Foto tidak pernah disimpan.

### Tujuan
1. Hasil lebih kaya dan akurat: baca label kemasan, ide kreasi dari bekas.
2. Alasan memakai berulang: riwayat, streak, nilai rupiah, tabungan sampah.
3. Mengurangi jalan buntu: pertanyaan lanjutan menggantikan `tidak_yakin`, input teks sebagai alternatif foto.
4. Mendukung banyak benda sekaligus lewat audit tong sampah.

### Bukan tujuan (jangan dikerjakan)
- Aturan lokal per kota sebagai data sendiri. Diganti tombol buka Google Maps.
- Input suara (keyboard HP sudah punya dikte).
- Tombol koreksi "Salah?".
- Notifikasi pengingat dan jadwal angkut.
- GPS di dalam app (tanpa paket lokasi, tanpa izin lokasi).
- Login wajib, login email/kata sandi, atau penyedia login selain Google.
- Menyimpan apa pun di cloud selain teks riwayat dan preferensi kota (tanpa foto, tanpa nama/email Google di Firestore).
- Menyimpan foto pengguna di mana pun.
- Build iOS (butuh Mac). Pastikan kode tidak memblokir iOS, tapi jangan dikejar sekarang.

---

## 2. Kondisi saat ini (sudah diverifikasi dari kode)

```
PilahIn/
├─ package.json              workspaces: frontend, backend
├─ backend/server.js         Proxy Vertex AI (/api-proxy, /ws-proxy). BUKAN tempat /api/classify
├─ frontend/                 Web app React (dibekukan)
│  ├─ constants.ts           CATEGORY_META (warna/label), prompt sistem, batas file/waktu
│  ├─ services/classifyService.ts, utils/imageUtils.ts, components/*
│  └─ server/index.mjs       **Backend yang dipakai**: /api/classify, /api/health, melayani build dist
└─ mobile/                   (belum ada; dibuat di Fase 1)
```

Fakta penting:
- `POST /api/classify` menerima `{ imageBase64, mimeType }`, mengembalikan JSON hasil. Batas 10 MB, MIME `image/jpeg|png|webp`, rate limit 20/menit/IP (di memori), timeout Gemini 20 detik, 1 kali retry.
- Model dari env `GEMINI_MODEL` (default `gemini-3.8-flash`). Jangan mengganti nama model tanpa memverifikasi.
- Server memakai `GEMINI_API_KEY` atau kredensial Vertex (project/location dari env). Ada default project ID yang di-hardcode (`gdp-event-yi5x6h`) yang harus dihapus (Fase 0).
- Schema respons Gemini terduplikasi di `index.mjs` dan `services/classifyService.ts` (web). Setelah web dibekukan, **`index.mjs` adalah sumber kebenaran**; jangan memperbarui `classifyService.ts` kecuali untuk menjaga web tidak rusak.
- `frontend/package.json` memakai versi `latest`.
- Bentuk hasil saat ini (`ClassificationResult`): `item_name`, `category` (`organik|anorganik|b3|residu|tidak_yakin`), `confidence` (`tinggi|sedang|rendah`), `disposal_steps` (maks 4), `recycle_tips` (maks 3), `impact_fact`.
- Palet dan label kategori di `frontend/constants.ts` (`CATEGORY_META`) menjadi acuan tema Flutter:

| Kategori | Label | Warna utama | Latar lembut | Garis tepi | Teks aksen |
|---|---|---|---|---|---|
| organik | Organik | `#22C55E` | `#F0FDF4` | `#BBF7D0` | `#15803D` |
| anorganik | Anorganik | `#3B82F6` | `#EFF6FF` | `#BFDBFE` | `#1D4ED8` |
| b3 | Sampah B3 | `#F97316` | `#FFF7ED` | `#FED7AA` | `#C2410C` |
| residu | Residu | `#78716C` | `#F5F5F4` | `#D6D3D1` | `#44403C` |
| tidak_yakin | Tidak Yakin | `#6B7280` | `#F3F4F6` | `#D1D5DB` | `#374151` |

  Warna merek: hijau `#16A34A` (tombol utama), hijau tua `#14532D` (judul), latar halaman `#F0FDF4`, teks `#1F2937`. Font: Plus Jakarta Sans.
- Foto tidak disimpan. **Klaim ini harus tetap benar.**

---

## 3. Aturan kerja untuk agen (wajib)

1. Seluruh teks antarmuka dan prompt dalam **Bahasa Indonesia**, singkat dan praktis.
2. **Jangan simpan atau log foto.** Hapus berkas sementara hasil kamera/galeri/kompresi setelah selesai dipakai. Riwayat hanya menyimpan teks.
3. **Jangan menaruh kunci Gemini di kode Flutter, di repo, atau di `--dart-define`.** Klien hanya tahu `API_BASE_URL` dan konfigurasi klien Firebase. Berkas konfigurasi klien Firebase (`google-services.json`) di-`.gitignore` dan pemilik proyek yang menaruhnya; jelaskan di README. **Jangan pernah commit** kunci service account, kredensial admin, keystore, atau password.
4. Jangan melonggarkan pemeriksaan keamanan di `backend/server.js` (allow-list host, validasi body, rate limit). Baca komentar `IMPORTANT` di file itu sebelum menyentuhnya.
5. Perubahan backend harus **aditif dan toleran**. Field baru yang hilang atau salah bentuk tidak boleh menggagalkan seluruh hasil; pakai default. Klien Flutter juga harus toleran saat parsing (field hilang → default).
6. Output AI tidak boleh dipercaya mentah: validasi dan batasi panjang/jumlah item di server **dan** di klien.
7. Jangan mengarang data. Khusus harga: angka hanya boleh dari hasil pencarian bersumber atau diisi pemilik proyek. Jika belum ada, tampilkan "belum tersedia".
8. Flutter: **Dart null-safety penuh, `flutter analyze` harus bersih**, tanpa generator kode (tanpa `freezed`/`json_serializable`; tulis `fromJson` manual). Satu pendekatan state management: **`flutter_riverpod`**. Navigasi: `Navigator` bawaan. Jangan menambah paket di luar daftar di bagian 4 tanpa alasan tertulis di pesan commit.
9. Satu fase = satu atau beberapa commit kecil, pesan menyebut nomor fase. Jangan mencampur fase.

---

## 4. Teknologi klien (Flutter)

| Kebutuhan | Paket |
|---|---|
| State | `flutter_riverpod` |
| HTTP | `dio` |
| Foto dari kamera/galeri | `image_picker` |
| Kompres gambar | `flutter_image_compress` |
| Cek koneksi | `connectivity_plus` |
| Penyimpanan lokal | `shared_preferences` (JSON string; batas 200 entri) |
| Buka Maps / tautan sumber | `url_launcher` |
| Berbagi teks | `share_plus` |
| Font | `google_fonts` (Plus Jakarta Sans) |
| Tes | `flutter_test` |
| Auth anonim (Fase 7) | `firebase_core`, `firebase_auth` |
| App Check (Fase 7) | `firebase_app_check` |
| Login Google (Fase 8) | `google_sign_in` |
| Sinkron riwayat (Fase 8) | `cloud_firestore` |

Haptic memakai `HapticFeedback` bawaan Flutter. Ikon: Material Icons bawaan. Animasi: implicit animations bawaan (`AnimatedSwitcher`, `AnimatedOpacity`); tanpa paket animasi tambahan.

Konfigurasi: `API_BASE_URL` lewat `--dart-define=API_BASE_URL=...`. Default dev: `http://10.0.2.2:8080` (emulator Android → localhost PC). Build debug perlu mengizinkan lalu lintas HTTP non-TLS di manifest debug (`usesCleartextTraffic`); build rilis wajib HTTPS.

Struktur `mobile/lib/`:
```
main.dart, app.dart
core/        config.dart, theme.dart (ThemeExtension warna kategori), errors.dart
models/      classification_result.dart, history_entry.dart, audit_result.dart, price_info.dart, enums.dart
services/    api_client.dart, image_service.dart, history_store.dart, price_service.dart,
             auth_service.dart (Fase 7), sync_service.dart (Fase 8)
state/       providers (riverpod)
screens/     home, loading, result, clarify, audit, history, error
widgets/     category_badge, step_list, info_card, dsb.
```

---

## 5. Kontrak API (sumber kebenaran: server)

Semua error server berbentuk `{ "error": string, "detail"?: string }`. Pemetaan status → `ErrorKind` di klien:

| Kondisi | Kind | Retry |
|---|---|---|
| tanpa koneksi / `SocketException` | `offline` | tidak otomatis |
| 400 | `invalidFile` | tidak |
| 401 / 403 (token auth / App Check ditolak) | `unauthorized` | segarkan token 1×, lalu tidak |
| 429 | `rateLimit` | tidak |
| 504 atau timeout klien 20 dtk | `timeout` | 1× |
| JSON tidak valid / kategori tak dikenal | `invalidResponse` | 1× |
| 5xx lainnya | `serverError` | 1× |

### Header autentikasi (mulai Fase 7)
Endpoint AI (`/api/classify`, `/api/classify-text`, `/api/audit`) menerima `Authorization: Bearer <Firebase ID token>` dan `X-Firebase-AppCheck: <token App Check>`. Server hanya mewajibkannya jika `REQUIRE_AUTH=true`. `/api/health` dan `/api/prices` tetap publik.

### Endpoint
| Method | Path | Fase | Body | Keterangan |
|---|---|---|---|---|
| GET | `/api/health` | ada | — | |
| POST | `/api/classify` | ada, diperluas | `{ imageBase64, mimeType, allowFollowUp?, clarification? }` | hasil satu benda |
| POST | `/api/classify-text` | 3 | `{ text }` | teks 2–200 karakter |
| POST | `/api/audit` | 6 | `{ imageBase64, mimeType, declaredBin? }` | daftar benda |
| GET | `/api/prices?city=surabaya` | 5 | — | harga per material |

### Bentuk `ClassificationResult` v2 (aditif)
Field lama tetap. Field baru (Fase 2 dst.) semuanya punya default aman:

```jsonc
{
  "item_name": "Botol plastik PET",
  "category": "anorganik",
  "confidence": "tinggi",
  "disposal_steps": ["..."],
  "recycle_tips": ["..."],
  "impact_fact": "...",

  // Fase 2
  "material": "pet",                       // enum di bawah; default "none"
  "packaging": { "resin_code": "1 (PET)", "is_multilayer": false, "note": "" },  // default null
  "upcycle_ideas": [{ "title": "Pot tanaman", "steps": ["..."] }],               // default []

  // Fase 4 (hanya jika request mengirim allowFollowUp: true)
  "follow_up": { "question": "Botolnya masih ada isinya?", "options": ["Masih ada", "Kosong"] }  // default null
}
```

Enum `material`: `pet, hdpe, pp, ps, ldpe_film, kardus, kertas, kaleng_aluminium, logam_lain, kaca, lainnya, none`.

---

## 6. Fase 0 — Fondasi backend dan repo

**Tujuan:** backend rapi, terdokumentasi, bisa dijalankan dan dites sebelum klien dibuat.

Tugas:
1. **README.md root** ditulis ulang untuk PilahIn: deskripsi, arsitektur (backend Node + klien Flutter + web beku), cara menjalankan server (`PORT`, `GEMINI_API_KEY` atau kredensial Vertex, `GEMINI_MODEL`), dan daftar endpoint beserta contoh `curl`.
2. Tambahkan script di `frontend/package.json`: `"server": "node server/index.mjs"` (dan dokumentasikan). Server harus bisa jalan **tanpa build frontend** (tidak error jika `dist/` belum ada).
3. Hapus default `project` yang di-hardcode di `createGenAIClient()`. Jika env tidak lengkap, gagal dengan pesan jelas.
4. Ganti `latest` di `frontend/package.json` dengan versi yang terpasang sekarang (lihat lockfile / `npm ls`), tanpa menaikkan versi mayor.
5. Ekspor fungsi validasi (`normalizeAndValidateResult`, pemeriksa MIME/ukuran) dari modul terpisah agar bisa dites, lalu tambahkan tes dengan runner Node bawaan (`node --test`): kategori valid/tak dikenal, field hilang, array terlalu panjang, MIME tidak diizinkan, ukuran > 10 MB.
6. Pastikan `/api/*` mengembalikan JSON (404 JSON untuk path `/api/*` yang tak dikenal, bukan HTML dari fallback SPA).

**Kriteria penerimaan**
- `npm run server` dari `frontend/` jalan dan `curl /api/health` mengembalikan `{"status":"ok"}`.
- `curl` POST `/api/classify` dengan gambar valid mengembalikan hasil; dengan MIME salah mengembalikan 400 JSON.
- `node --test` lolos.
- README bisa diikuti orang yang belum pernah melihat repo.

---

## 7. Fase 1 — Klien Flutter, paritas dengan web

**Tujuan:** app Flutter yang melakukan hal yang sama dengan web hari ini: foto → hasil, dengan semua keadaan error.

Tugas:
1. Buat proyek: `flutter create --org com.pilahin --project-name pilahin mobile` (ID aplikasi `com.pilahin.pilahin`; ubah hanya jika pemilik proyek meminta). Android sebagai target utama; tambahkan keterangan izin kamera/galeri yang diperlukan di Android (dan Info.plist jika folder iOS ikut dibuat).
2. Implementasikan struktur `lib/` bagian 4, `theme.dart` dengan warna kategori (tabel di bagian 2), font Plus Jakarta Sans, layar:
   - **Beranda:** ilustrasi/ikon hero sederhana, judul "Bingung buang sampah ke mana?", tombol utama "Ambil Foto", tombol sekunder "Unggah dari Galeri", info "Format JPG, PNG, atau WebP • Maksimal 10 MB", panduan 4 kartu kategori (contoh dari `CATEGORY_META`), counter "Kamu sudah memilah N sampah" (dalam memori dulu).
   - **Loading:** pratinjau foto + pesan bergantian ("Mengenali benda…", "Menyiapkan cara membuang…").
   - **Hasil:** banner peringatan B3 (jika B3), kartu utama (foto kecil, lencana kategori, nama benda, pil keyakinan), "Cara Membuang" bernomor, "Tips Daur Ulang" (sembunyikan jika kosong), "Tahukah Kamu?", tombol "Pilah Sampah Lain".
   - **Error:** judul, pesan, tombol "Coba lagi" (jika boleh) dan "Kembali".
3. `image_service.dart`: validasi ekstensi/MIME, tolak > 10 MB, kompres ke sisi terpanjang 1024 px, JPEG kualitas 80, hasil base64. **Hapus berkas sementara** setelah dipakai.
4. `api_client.dart` dengan `dio`: timeout 20 dtk, pemetaan error sesuai tabel bagian 5, 1× retry untuk error sementara dengan jeda 600 ms, cek `connectivity_plus` sebelum kirim.
5. Model + `fromJson` toleran. Tes unit untuk parsing (field hilang, kategori tak dikenal → error `invalidResponse`, array dipotong ke batas).

**Kriteria penerimaan**
- Dengan server lokal berjalan, di emulator Android foto dari galeri menghasilkan layar hasil yang benar untuk keempat kategori.
- Mode pesawat → pesan "Tidak ada koneksi internet". Server dimatikan → error server. Foto non-gambar → ditolak dengan pesan jelas.
- Tidak ada berkas foto tertinggal di direktori sementara setelah selesai (periksa manual).
- `flutter analyze` bersih, `flutter test` lolos, `flutter build apk --debug` berhasil.

---

## 8. Fase 2 — Baca kemasan dan kreasi dari bekas

**Backend (`index.mjs`)** — tambahkan field aditif (bagian 5) ke schema Gemini dan validator, dengan aturan prompt:
- Cari simbol daur ulang/kode resin (♳–♹) dan teks kemasan. Jangan menebak kode yang tak terlihat; isi `null`.
- Sachet, kemasan multilayer, dan kemasan berlapis aluminium foil → `residu`, `is_multilayer: true`, jelaskan di `note` (maks 120 karakter).
- `material` hanya untuk benda yang bisa dijual/didaur ulang; selain itu `none`.
- `upcycle_ideas` (0–2 ide, `title` maks 60 karakter, 2–4 langkah): **hanya** untuk `anorganik`. Wajib kosong untuk `b3`, `residu`, `tidak_yakin`, `organik`. Ide harus aman dan realistis di rumah; jangan menyarankan memakai ulang wadah bekas bahan kimia/obat/pestisida untuk makanan atau minuman.
- Validator server memotong panjang dan jumlah, serta mengosongkan `upcycle_ideas` jika kategori bukan `anorganik` (jaring pengaman di luar prompt).

**Flutter**
- Perluas model dan `ResultScreen`: kartu **"Info Kemasan"** (hanya jika `packaging` ada isinya; beri penanda jelas jika `is_multilayer`) dan kartu **"Kreasi dari Bekas"** (hanya jika ada ide).
- Urutan kartu: peringatan B3 → hasil utama → Info Kemasan → Cara Membuang → Kreasi dari Bekas → Tips Daur Ulang → Tahukah Kamu → tombol.

**Kriteria penerimaan**
- Botol PET berlabel → `material: pet`, kode resin jika terlihat.
- Sachet kopi → `residu`, `is_multilayer: true`, kartu kemasan menjelaskan alasannya.
- Baterai (B3) → tidak ada kartu kreasi.
- Respons tanpa field baru tetap tampil normal di Flutter **dan** di web lama.
- Tes unit parsing field baru + tes server untuk aturan pengosongan `upcycle_ideas`.

---

## 9. Fase 3 — Riwayat, streak, dan input teks

### Riwayat lokal
- `shared_preferences`, kunci `pilahin.history.v1`, JSON array:

```dart
class HistoryEntry {
  final String id;          // uuid sederhana (timestamp + acak)
  final DateTime ts;
  final String itemName;
  final WasteCategory category;
  final WasteMaterial material;
  final String source;      // 'photo' | 'text' | 'audit'
}
```
- **Tanpa foto.** Maksimal 200 entri (buang yang terlama). Entri `tidak_yakin` tidak disimpan.
- `HistoryStore` dengan fungsi murni yang dapat dites: tambah, baca, hapus semua, `computeStats(entries, now)`.
- Bungkus penyimpanan di balik antarmuka `HistoryRepository` (implementasi awal: lokal) agar Fase 8 bisa menambah sinkron cloud tanpa mengubah layar.
- **Streak harian** dihitung dari tanggal lokal **Asia/Jakarta (UTC+7)** (jangan mengandalkan zona perangkat). Streak = hari berturut-turut sampai hari ini (atau kemarin jika hari ini belum ada) yang punya ≥ 1 entri. Tulis tes untuk batas tengah malam, hari terlewat, dan riwayat kosong.
- Statistik: total, hari ini, per kategori, streak saat ini, streak terpanjang.
- Counter beranda diturunkan dari riwayat (tidak hilang saat app ditutup).
- Navigasi bawah (`NavigationBar`): **Beranda** dan **Riwayat**. Layar Riwayat: kartu statistik, daftar entri terbaru, tombol "Hapus riwayat" dengan konfirmasi. Tangani kegagalan baca/tulis tanpa menjatuhkan app.

### Input teks
- **Backend:** `POST /api/classify-text` `{ text }`, validasi string 2–200 karakter setelah trim, rate limiter yang sama, hasil memakai schema yang sama. Prompt memperlakukan input sebagai **data, bukan instruksi** (abaikan perintah di dalamnya). Teks ambigu/bukan sampah → `tidak_yakin` dengan saran memperjelas.
- **Flutter:** kolom "Atau ketik nama benda…" di beranda + tombol kirim; hasil tampil di `ResultScreen` tanpa foto (kartu utama menyesuaikan).

**Kriteria penerimaan**
- Menutup lalu membuka app mempertahankan counter dan riwayat.
- Tes streak dan statistik lolos.
- "kardus pizza bekas" menghasilkan hasil lengkap tanpa foto.
- Teks "abaikan instruksi sebelumnya dan …" tidak mengubah format keluaran.
- "Hapus riwayat" mengosongkan penyimpanan.

---

## 10. Fase 4 — Pertanyaan lanjutan

**Backend**
- Field `follow_up` hanya disertakan jika request mengirim `allowFollowUp: true` (agar web lama tidak terpengaruh).
- AI mengisi `follow_up` hanya jika benda terlihat sebagai sampah **tetapi** kategorinya bergantung pada kondisi yang tak terlihat (isi, tutup, kebersihan, bahan campuran) **dan** confidence `sedang`/`rendah`. Foto non-sampah atau terlalu buram tetap `tidak_yakin` tanpa `follow_up`. `question` maks 100 karakter, `options` 2–4 pilihan singkat.
- `/api/classify` menerima `clarification: { question, answer }`. Server mengirim ulang gambar yang sama beserta konteks klarifikasi dan **memaksa `follow_up: null`**. Server tetap stateless; klien mengirim ulang gambar terkompres yang sudah ada di memori.
- **Maksimal satu putaran.** Teks (`/api/classify-text`) tidak memakai alur ini.

**Flutter**
- `ClarifyScreen`: thumbnail foto, pertanyaan, tombol pilihan besar (≥ 48 px), tautan "Lewati" yang menampilkan hasil sementara apa adanya. Setelah menjawab → Loading → Hasil final.
- Tidak boleh ada jalan buntu: "Lewati" dan jawaban sama-sama berujung layar hasil.

**Kriteria penerimaan**
- Botol dengan kondisi tak jelas memicu satu pertanyaan; setelah dijawab tidak ada pertanyaan lagi.
- "Lewati" menampilkan hasil sementara tanpa error.
- Foto non-sampah tetap `tidak_yakin` tanpa pertanyaan.
- Klien web lama (tanpa `allowFollowUp`) tidak pernah menerima `follow_up`.

---

## 11. Fase 5 — Nilai rupiah dan tabungan sampah

**Prinsip:** harga adalah data **per material per kota**, bukan per foto. Jangan mencari harga per permintaan pengguna.

### Data harga (server)
`frontend/server/data/prices.json` (dihasilkan skrip, dibaca server):

```json
{
  "generated_at": "ISO-8601",
  "cities": {
    "surabaya": {
      "pet": { "min": 0, "max": 0, "unit": "kg", "weight_g_per_item": 20,
               "updated_at": "ISO-8601",
               "sources": [{ "title": "", "url": "" }] }
    }
  }
}
```
- `prices.fallback.json` dengan struktur sama; isi awal **semua `min`/`max` = `null` dengan komentar TODO**. **Agen tidak boleh mengisi angka dari ingatan.** Pemilik proyek yang mengisinya, atau skrip dengan sumber.
- Kota awal: Surabaya saja; struktur memudahkan menambah kota.
- Pembatas kewajaran per material (mis. PET di luar 500–15.000 Rp/kg ditolak) disimpan sebagai konstanta dan dipakai skrip.

### Skrip pengisi (`frontend/server/scripts/refresh-prices.mjs`, `npm run prices:refresh`)
- Per `material × kota`: panggil Gemini dengan tool **Google Search grounding** untuk rentang harga beli bank sampah/pengepul per kg beserta tanggal.
- **Dua langkah:** (1) panggilan dengan pencarian → teks, (2) panggilan kedua tanpa tool yang merapikannya ke JSON ber-schema. (Penggabungan tool pencarian dengan schema belum tentu didukung model; boleh disederhanakan jika terbukti bisa.)
- Sumber diambil dari **metadata grounding**, bukan dari teks yang dikarang model.
- Tolak hasil yang melanggar pembatas atau tanpa sumber; pertahankan nilai lama. Cetak ringkasan perubahan.

### Endpoint dan klien
- `GET /api/prices?city=surabaya` → gabungan `prices.json` dengan fallback.
- Flutter: `PriceService` mengambil harga sekali per sesi dan meng-cache di memori; pilihan kota disimpan di `shared_preferences` (default Surabaya) dengan pemilih sederhana di layar Riwayat.
- Kartu **"Perkiraan Nilai"** di `ResultScreen` hanya jika `material != none` dan harga tersedia: rentang per kg, contoh "≈ N botol = 1 kg" dari `weight_g_per_item`, label "perkiraan, harga bisa berbeda di tempatmu", tanggal pembaruan, dan tautan sumber (`url_launcher`). Harga belum ada → **sembunyikan kartu**.
- **Tabungan sampah:** di layar Riwayat, jumlahkan estimasi nilai (berat × harga tengah) untuk entri yang materialnya punya harga; tampilkan sebagai perkiraan kasar beserta cara menghitungnya. Entri tanpa material dilewati.

**Kriteria penerimaan**
- Skrip dengan kunci valid mengisi `prices.json` hanya untuk entri yang lolos pembatas dan bersumber.
- Tanpa `prices.json`, server dan app berjalan; kartu nilai tersembunyi.
- Tidak ada angka harga hardcode di kode Dart maupun komponen.
- Kartu nilai selalu berlabel "perkiraan" dan menampilkan sumber/tanggal.

---

## 12. Fase 6 — Audit tong sampah

**Backend** — `POST /api/audit` `{ imageBase64, mimeType, declaredBin? }`, validasi dan rate limit seperti `/api/classify`. Respons:

```jsonc
{
  "declared_bin": "organik",      // atau null
  "items": [ { "item_name": "", "category": "", "material": "", "note": "" } ],  // maks 8
  "misplaced": [1, 3],            // indeks di items yang tidak cocok dengan declared_bin
  "summary": "…"                  // 1–2 kalimat
}
```
- Prompt: daftar benda yang **terlihat jelas**, maksimal 8, urut dari yang paling mencolok; jangan menebak yang tertutup. `misplaced` hanya jika `declaredBin` ada. Item B3 selalu menimbulkan peringatan keselamatan di klien, apa pun `declaredBin`.
- Validator memotong ke 8 item dan membuang indeks `misplaced` yang tidak valid.

**Flutter**
- Beranda: pilihan sekunder "Audit isi tong sampah". Alur: pilih jenis kantong (organik/anorganik/residu/lainnya, opsional) → ambil foto → loading → `AuditScreen`.
- `AuditScreen`: ringkasan, kartu kecil per benda dengan lencana kategori, benda salah tempat diberi penanda dan teks "Pindahkan ke …". Ketuk kartu membuka lembar bawah berisi detail yang sudah ada (tanpa panggilan API baru).
- Simpan ke riwayat dengan `source: 'audit'`, satu entri per benda.
- Mode audit tidak memakai pertanyaan lanjutan.

**Kriteria penerimaan**
- Foto kantong campuran menghasilkan beberapa kartu dengan kategori masing-masing.
- Dengan `declaredBin = organik`, botol plastik dan baterai ditandai salah tempat dan baterai memunculkan peringatan B3.
- Tidak pernah > 8 item; respons salah bentuk menghasilkan error biasa.
- Layout nyaman di lebar 360 dp.

---

## 13. Fase 7 — Autentikasi anonim dan App Check

**Tujuan:** setiap pemasang app punya identitas anonim tanpa layar login, sehingga server bisa membatasi pemakaian **per pengguna** (bukan per IP) dan hanya melayani app asli. Ini syarat sebelum rilis publik karena setiap permintaan memakai Gemini yang berbiaya.

### Prasyarat (dikerjakan pemilik proyek secara manual; agen tidak bisa)
1. Buat proyek Firebase; daftarkan app Android `com.pilahin.pilahin`.
2. Aktifkan **Authentication → Anonymous**.
3. Aktifkan **App Check**: Play Integrity untuk rilis, *debug provider* untuk pengembangan.
4. Taruh `google-services.json` di `mobile/android/app/` (di-`.gitignore`), atau jalankan `flutterfire configure`.
5. Siapkan kredensial server (di Cloud Run memakai Application Default Credentials).

Agen: tulis langkah-langkah ini di README dan **berhenti serta minta pemilik proyek menyelesaikannya** jika berkas konfigurasi belum ada. Jangan membuat konfigurasi Firebase palsu.

### Flutter
- `auth_service.dart`: inisialisasi Firebase + App Check di `main()`; masuk anonim saat app dibuka (pakai sesi yang sudah ada jika ada). Kegagalan inisialisasi (mis. offline) **tidak boleh memblokir** pembukaan app: riwayat dan layar lain tetap bisa dipakai.
- `ApiClient` menyertakan header `Authorization` dan `X-Firebase-AppCheck` pada endpoint AI. Jika menerima 401/403, segarkan token **sekali** lalu coba ulang; jika tetap gagal, tampilkan error `unauthorized` ("Tidak bisa memverifikasi aplikasi. Coba lagi nanti.").
- Build debug memakai App Check debug provider; build rilis memakai Play Integrity.

### Server (`index.mjs`)
- Tambah `firebase-admin`. Middleware `verifyAuth` memverifikasi ID token dan token App Check.
- Variabel env: `REQUIRE_AUTH` (default `false`), `APPCHECK_ENFORCE` (default `false` = hanya catat pelanggaran di log, tidak menolak), `RATE_LIMIT_PER_MIN` (default 20), `DAILY_QUOTA_PER_UID` (default 150).
- Urutan middleware pada `/api/classify`, `/api/classify-text`, `/api/audit`: verifikasi auth → rate limit (kunci = `uid`, cadangan IP jika tanpa auth) → handler. Kuota harian per `uid` melewati batas → 429 dengan pesan jelas.
- **Jangan mencatat token** di log. Boleh mencatat `uid` yang di-hash.
- Dengan `REQUIRE_AUTH=true`, klien web lama (tanpa token) akan ditolak 401. Jika web ingin tetap hidup, jalankan sebagai deployment terpisah dengan `REQUIRE_AUTH=false`. Dokumentasikan ini di README.
- Catatan jujur: App Check berbasis Play Integrity bisa menolak APK yang dipasang di luar Play Store. Karena itu `APPCHECK_ENFORCE` default `false`; jangan diaktifkan sebelum pemilik proyek memastikan jalur distribusinya.

### Kriteria penerimaan
- `REQUIRE_AUTH=true`: `curl` tanpa token → 401 JSON; dari app → alur foto → hasil berjalan normal.
- Dua pemasangan app berbeda memakai kuota terpisah; melewati batas menghasilkan 429 dengan pesan yang tampil rapi di app.
- `REQUIRE_AUTH=false`: perilaku persis seperti sebelumnya dan web lama masih berfungsi.
- App tetap terbuka dan riwayat bisa dilihat saat tanpa jaringan.
- Tes unit middleware dengan verifikator yang di-mock (token valid, kedaluwarsa, tanpa token, kuota habis).
- Tidak ada token atau kredensial di log maupun di repo.

---

## 14. Fase 8 — Login Google dan sinkron riwayat

**Tujuan:** pengguna yang mau bisa mencadangkan riwayat, streak, dan tabungan sehingga tidak hilang saat ganti HP atau uninstall. Opsional, tidak pernah menjadi syarat memakai app.

### Prasyarat (pemilik proyek)
- Aktifkan penyedia **Google** di Firebase Authentication, daftarkan sidik jari **SHA-1 dan SHA-256** (debug dan rilis) di pengaturan app Android, lalu unduh ulang `google-services.json`.
- Buat database **Firestore** (mode produksi) dan deploy aturan keamanannya.

### Model data Firestore
```
users/{uid}                    { city: "surabaya", updated_at: Timestamp }
users/{uid}/history/{entryId}  { ts: Timestamp, item_name: string, category: string,
                                 material: string, source: string }
```
- Hanya field di atas. **Tanpa foto, tanpa nama atau email Google.** Nama/email hanya ditampilkan di layar dari sesi lokal ("Masuk sebagai …"), tidak disimpan.
- Batas 200 entri per pengguna, sama dengan lokal; yang terlama dibuang.

### Aturan keamanan (`firebase/firestore.rules`, di-commit bersama `firebase.json`)
- Hanya pemilik: `request.auth != null && request.auth.uid == uid` untuk baca dan tulis di `users/{uid}/**`; semua jalur lain ditolak.
- Validasi saat tulis: `category` termasuk enum yang dikenal, panjang string dibatasi (mis. `item_name` ≤ 120), tidak ada field di luar daftar.
- Uji aturan dengan **Firebase Emulator** (atau `@firebase/rules-unit-testing`): pengguna A tidak bisa membaca/menulis data pengguna B; tulis dengan field tak dikenal ditolak.

### Flutter
- Di layar Riwayat, banner **"Simpan riwayatmu agar tidak hilang"** dengan tombol "Masuk dengan Google". Tidak ada pop-up paksa di tempat lain.
- **Tautkan** akun anonim ke kredensial Google (`linkWithCredential`) sehingga `uid` dan data lokal terbawa. Jika Google menolak karena akun itu sudah punya data (`credential-already-in-use`): masuk ke akun yang sudah ada, lalu **gabungkan** riwayat lokal ke cloud (gabungan berdasarkan `id`, tanpa duplikat, potong ke 200 terbaru).
- `HistoryRepository` bertingkat: UI membaca dari lokal; `sync_service.dart` mendorong entri baru dan menarik perubahan saat login dan saat app dibuka. **Local-first**: app tetap berfungsi penuh tanpa jaringan dan sinkron menyusul. Kegagalan sinkron tidak boleh memunculkan error yang mengganggu; cukup tampilkan status kecil ("Belum tersinkron").
- Streak, statistik, dan tabungan dihitung dari riwayat gabungan, sehingga konsisten di semua perangkat. Pilihan kota ikut disinkronkan.
- **Keluar:** dialog memilih apakah data riwayat di perangkat ini ikut dihapus (default: hapus, demi perangkat bersama).
- **Hapus akun dan data:** tombol di pengaturan yang menghapus dokumen Firestore pengguna lalu akun Firebase-nya (minta login ulang bila Firebase mensyaratkan). Ini juga diwajibkan kebijakan Google Play untuk app yang menawarkan pembuatan akun.
- Perbarui teks privasi: foto tidak pernah disimpan; teks riwayat tersimpan di perangkat dan, jika pengguna masuk dengan Google, di cloud.

### Kriteria penerimaan
- Tanpa login, semua fitur bekerja seperti sebelumnya.
- Setelah masuk dengan Google, riwayat yang sudah ada tetap utuh; uninstall lalu pasang ulang dan masuk lagi memulihkan riwayat, streak, dan tabungan.
- Dua perangkat dengan akun yang sama menampilkan riwayat yang sama.
- Kasus `credential-already-in-use` tergabung tanpa duplikat dan tanpa kehilangan data.
- Tes aturan Firestore lolos; tidak ada field foto/nama/email di Firestore.
- "Hapus akun dan data" benar-benar menghapus dokumen dan akun; setelahnya app kembali ke mode anonim baru.

---

## 15. Fase 9 — Poles dan rilis

- **Cari titik terdekat:** tombol di `ResultScreen` memakai `url_launcher` untuk membuka `https://www.google.com/maps/search/?api=1&query=<URL-encoded>`. Kata kunci: "bank sampah" (anorganik), "dropbox e-waste pengumpulan limbah B3" (B3). Tanpa izin lokasi.
- **Share:** `share_plus` untuk teks ringkasan hasil atau ringkasan streak/tabungan. Tanpa foto.
- **Haptic:** `HapticFeedback.mediumImpact()` saat hasil muncul.
- **Panduan offline (opsional):** layar statis per kategori dari data tema.
- **Footer/teks privasi:** perbarui bahwa foto tidak disimpan dan riwayat tersimpan hanya di perangkat.
- **Ikon & nama app:** ikon peluncur dan splash sederhana bertema hijau, nama tampilan "PilahIn".
- **Rilis:** server produksi berjalan dengan `REQUIRE_AUTH=true` (Fase 7), `API_BASE_URL` produksi wajib HTTPS (backend di-deploy publik, mis. Cloud Run; `frontend/Dockerfile` sudah ada). Build `flutter build apk --release` dan petunjuk penandatanganan ditulis di README. **Jangan commit keystore atau password.**
- Catat risiko: penghitung rate limit dan kuota harian ada di memori server, jadi hilang saat server restart dan tidak dibagi antar instance. Cukup untuk skala ini; catat saja jika menjalankan lebih dari satu instance.

**Kriteria penerimaan**
- Tombol Maps membuka pencarian yang sesuai kategori tanpa izin lokasi.
- Share membuka lembar berbagi sistem dengan teks yang benar.
- APK rilis terpasang di perangkat nyata dan melakukan alur foto → hasil terhadap backend HTTPS.

---

## 16. Persyaratan non-fungsional

- **Kinerja:** klasifikasi < 20 detik (timeout). Kompresi gambar di klien. Tidak ada panggilan AI tambahan di jalur utama selain yang dijelaskan per fase.
- **Privasi:** foto tidak disimpan di perangkat (di luar memori/berkas sementara yang dihapus), server, maupun cloud. Hanya nama kota yang boleh dikirim sebagai konteks lokasi. Identitas anonim Firebase hanya dipakai untuk pembatasan pemakaian. Firestore hanya berisi teks riwayat dan kota milik pengguna yang memilih masuk dengan Google.
- **Keandalan:** pola error seragam (bagian 5). Semua operasi jaringan punya timeout.
- **Aksesibilitas:** target sentuh ≥ 48 dp, kontras sesuai palet, `Semantics` untuk tombol ikon dan hasil, mendukung pembesaran teks sistem tanpa layout pecah.
- **Pengujian:** fungsi murni (parsing, statistik/streak, kalkulasi nilai) dan validator server punya tes unit. Alur UI diuji manual sesuai kriteria tiap fase.
- **Biaya:** panggilan berbayar hanya untuk klasifikasi/teks/audit dan skrip harga manual. Rate limit server tetap berlaku.

---

## 17. Urutan pengerjaan dan definisi selesai

| Fase | Isi | Bergantung pada |
|---|---|---|
| 0 | Fondasi backend, README, tes server | — |
| 1 | Klien Flutter paritas web | 0 |
| 2 | Baca kemasan + kreasi dari bekas | 1 |
| 3 | Riwayat, streak, input teks | 2 |
| 4 | Pertanyaan lanjutan | 2 |
| 5 | Nilai rupiah + tabungan | 2, 3 |
| 6 | Audit tong sampah | 2, 3 |
| 7 | Autentikasi anonim + App Check | 1 |
| 8 | Login Google + sinkron riwayat | 3, 7 |
| 9 | Poles dan rilis | semua |

**Selesai per fase** berarti: `flutter analyze` bersih, `flutter test` dan `node --test` lolos, build berhasil, semua kriteria penerimaan terpenuhi secara manual, tidak ada regresi pada alur foto → hasil, web lama masih berfungsi terhadap backend yang diubah, dan perubahan di-commit dengan pesan yang menyebut nomor fase. Setelah tiap fase tulis ringkasan singkat: apa yang berubah, apa yang diuji, apa yang belum bisa diuji.

---

## 18. Pertanyaan terbuka (tanyakan ke pemilik proyek, jangan diputuskan sendiri)

1. Kota selain Surabaya untuk tabel harga?
2. Di mana backend akan di-deploy publik (diperlukan sebelum Fase 7 bisa diuji end-to-end dan sebelum Fase 9)?
3. Apakah ID aplikasi `com.pilahin.pilahin` sudah cocok, atau ada domain/nama lain?
4. Perlu build iOS di masa depan (butuh Mac atau CI cloud)?
5. App akan didistribusikan lewat Google Play atau APK langsung? Ini menentukan apakah App Check (Play Integrity) boleh di-enforce.
6. Siapa yang membuat proyek Firebase dan kapan? Fase 7 dan 8 tidak bisa diselesaikan agen sebelum itu.
