# PilahIn

PilahIn membantu pengguna di Indonesia memilah sampah: foto sampahmu, lalu **Gemini** mengidentifikasi benda tersebut, menentukan kategorinya (organik, anorganik, B3, residu), dan memberi cara membuang yang benar beserta tips daur ulang. Seluruh antarmuka berbahasa Indonesia.

> Foto tidak disimpan. Server hanya meneruskan foto ke Gemini untuk dianalisis, lalu membuangnya.

Rencana pengembangan (app mobile Flutter, riwayat, nilai rupiah, dan seterusnya) ada di [PRD.md](PRD.md).

## Struktur proyek

```
PilahIn/
├─ frontend/                 Web app React + TypeScript + Vite (dibekukan, hanya perbaikan bug)
│  └─ server/                Backend yang dipakai: Express, endpoint /api/*
│     ├─ index.mjs           Server (aplikasi Express, rate limit, panggilan Gemini)
│     ├─ lib/                Validasi, prompt/schema Gemini, harga, logika skrip pengisi harga
│     ├─ data/               prices.fallback.json (manual) dan prices.json (dibuat skrip)
│     ├─ scripts/            refresh-prices.mjs (npm run prices:refresh)
│     └─ test/               Tes (node --test)
├─ backend/                  Proxy Vertex AI generik (/api-proxy, /ws-proxy), bukan tempat /api/classify
└─ mobile/                   App Android (Flutter). Memanggil backend lewat /api/classify
```

Dua "backend" ini sering membingungkan, jadi jelasnya:

- **`frontend/server/index.mjs`** adalah backend PilahIn. Di sinilah `POST /api/classify` berada, dan server yang sama melayani hasil build web (`frontend/dist`). Ini yang di-deploy lewat `frontend/Dockerfile`.
- **`backend/server.js`** adalah proxy Vertex AI bawaan template Vertex AI Studio (`/api-proxy`, `/ws-proxy`). Web app punya jalur cadangan yang memanggil Gemini langsung lewat proxy ini, tetapi itu hanya bekerja jika skrip `frontend/vertex-ai-proxy-interceptor.js` disuntikkan ke halaman, dan `frontend/index.html` di repo ini tidak memuatnya. Untuk pemakaian normal, abaikan folder `backend/`. Klien baru tidak memakainya.

## Prasyarat

- Node.js **20.12 atau lebih baru** dan npm.
- Salah satu kredensial Gemini (lihat di bawah).

## Menjalankan server

```powershell
npm install
copy frontend\.env.example frontend\.env   # lalu isi GEMINI_API_KEY
npm run server
```

Server berjalan di `http://localhost:8080` (atau sesuai `PORT`). Cek dengan:

```powershell
curl http://localhost:8080/api/health
```

`frontend/.env` dimuat otomatis saat server mulai. Variabel yang sudah diset di environment tidak ditimpa.

### Variabel environment

| Variabel | Wajib | Keterangan |
|---|---|---|
| `GEMINI_API_KEY` | salah satu | API key Gemini. Jika diisi, dipakai lebih dulu. |
| `GOOGLE_CLOUD_PROJECT` | salah satu | Project ID Google Cloud untuk **Vertex AI** (memakai Application Default Credentials, `gcloud auth application-default login`). Dipakai hanya jika `GEMINI_API_KEY` kosong. |
| `GOOGLE_CLOUD_LOCATION` | tidak | Region Vertex AI. Bawaan: `global`. |
| `GEMINI_MODEL` | tidak | Nama model. Bawaan: `gemini-3.8-flash`. Periksa bahwa nama ini tersedia untuk akunmu. |
| `PORT` | tidak | Port server. Bawaan: `8080`. |
| `REQUIRE_AUTH` | tidak | `true` mewajibkan identitas Firebase pada endpoint AI (lihat [Autentikasi dan kuota](#autentikasi-dan-kuota)). Bawaan: mati. |
| `FIREBASE_PROJECT_ID` | bila `REQUIRE_AUTH=true` | Project ID Firebase untuk memverifikasi token. |
| `APPCHECK_ENFORCE` | tidak | `true` menolak permintaan tanpa token App Check yang valid. Bawaan: mati (hanya dicatat di log). |
| `RATE_LIMIT_PER_MIN` | tidak | Batas permintaan per menit per pengguna (atau per IP jika tanpa identitas). Bawaan: `20`. |
| `DAILY_QUOTA_PER_UID` | tidak | Batas permintaan per hari (UTC) per pengguna. Hanya berlaku dengan identitas. Bawaan: `150`. |

Jika tidak ada kredensial sama sekali, `POST /api/classify` menjawab `500` dengan pesan yang menjelaskan variabel apa yang harus diisi.

## Endpoint

| Method | Path | Keterangan |
|---|---|---|
| GET | `/api/health` | Cek hidup: `{"status":"ok"}` |
| POST | `/api/classify` | Klasifikasi satu foto sampah |
| POST | `/api/classify-text` | Klasifikasi satu benda dari deskripsi teks (tanpa foto) |
| POST | `/api/audit` | Audit isi satu kantong/tong dari satu foto: daftar benda (maks 8) dengan kategorinya |
| GET | `/api/prices?city=surabaya` | Perkiraan harga beli bahan daur ulang (Rp per kg) untuk satu kota |

Semua jalur `/api/*` selalu menjawab JSON, termasuk saat error. Error berbentuk `{ "error": "...", "detail": "..." }`.

`POST /api/classify`, body JSON:

```json
{ "imageBase64": "<base64 tanpa prefix data:>", "mimeType": "image/jpeg" }
```

- `mimeType`: `image/jpeg`, `image/png`, atau `image/webp`.
- Ukuran foto maksimal 10 MB.
- `allowFollowUp` (opsional, hanya `true` yang dihitung): mengizinkan satu pertanyaan klarifikasi, lihat di bawah.
- `clarification` (opsional): `{ "question": "...", "answer": "..." }`, menandai putaran kedua. Maksimal 100 karakter per bagian; bentuk salah menghasilkan `400`.
- Batas permintaan per menit (bawaan 20) dan, bila `REQUIRE_AUTH=true`, kuota harian per pengguna; lihat [Autentikasi dan kuota](#autentikasi-dan-kuota).

Contoh (PowerShell, mengirim `foto.jpg`):

```powershell
$b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes("foto.jpg"))
$body = @{ imageBase64 = $b64; mimeType = "image/jpeg" } | ConvertTo-Json
Invoke-RestMethod -Uri http://localhost:8080/api/classify -Method Post -ContentType "application/json" -Body $body
```

Respons sukses:

```json
{
  "item_name": "Botol plastik PET",
  "category": "anorganik",
  "confidence": "tinggi",
  "material": "pet",
  "packaging": { "resin_code": "1 (PET)", "is_multilayer": false, "note": "" },
  "disposal_steps": ["Kosongkan isi botol", "..."],
  "upcycle_ideas": [
    { "title": "Pot tanaman dari botol", "steps": ["Potong botol.", "Isi dengan tanah."] }
  ],
  "recycle_tips": ["..."],
  "impact_fact": "..."
}
```

`category`: `organik | anorganik | b3 | residu | tidak_yakin`. `confidence`: `tinggi | sedang | rendah`.

Field kemasan dan kreasi bersifat tambahan, sehingga klien lama yang mengabaikannya tetap berfungsi:

| Field | Keterangan |
|---|---|
| `material` | `pet, hdpe, pp, ps, ldpe_film, kardus, kertas, kaleng_aluminium, logam_lain, kaca, lainnya, none`. Selalu `none` kecuali kategori `anorganik`. |
| `packaging` | `null` jika bukan kemasan atau tidak ada yang terbaca. `resin_code` hanya diisi jika kodenya benar-benar terlihat di foto, selain itu `null`. `is_multilayer` untuk sachet, kemasan multilayer, atau berlapis aluminium foil (kategori `residu`). `note` maksimal 120 karakter. |
| `upcycle_ideas` | 0 sampai 2 ide, masing-masing dengan `title` (maks 60 karakter) dan 2 sampai 4 `steps`. **Selalu kosong kecuali kategori `anorganik`**: server mengosongkannya sendiri walau modelnya mengirim, sebagai jaring pengaman (mis. agar baterai B3 tidak pernah mendapat ide kreasi). |

### Pertanyaan lanjutan (`follow_up`)

Kalau kategori suatu benda bergantung pada kondisi yang tidak terlihat di foto (botol masih berisi atau tidak, wadah bersih atau berminyak, bahan campuran), AI boleh bertanya **satu kali** sebelum memberi hasil final.

1. **Putaran pertama.** Kirim foto dengan `"allowFollowUp": true`. Respons berisi hasil sementara yang lengkap plus `follow_up`:

   ```json
   "follow_up": { "question": "Botolnya masih ada isinya?", "options": ["Masih ada isi", "Sudah kosong"] }
   ```

   `question` maksimal 100 karakter, `options` berisi 2 sampai 4 pilihan singkat (maksimal 40 karakter, saling berbeda). Bila tidak perlu bertanya, nilainya `null`.
2. **Putaran kedua.** Kirim foto yang **sama** lagi (server tanpa state) bersama `"allowFollowUp": true` dan `"clarification": { "question": "...", "answer": "..." }`. Respons adalah hasil final dengan `follow_up: null`.

Server menegakkan aturan ini sendiri, apa pun jawaban modelnya:

- Tanpa `"allowFollowUp": true`, field `follow_up` **tidak ada sama sekali** di respons. Klien lama (web) tidak berubah.
- `follow_up` hanya dipertahankan jika benda dikenali sebagai sampah (bukan `tidak_yakin`) **dan** keyakinannya `sedang` atau `rendah`. Foto buram atau bukan sampah tidak pernah memicu pertanyaan.
- Pada putaran kedua `follow_up` selalu `null`: maksimal satu putaran.
- `/api/classify-text` tidak pernah bertanya.
- Pertanyaan dan jawaban dibungkus sebagai string JSON ter-escape dan diperlakukan sebagai data, bukan instruksi.

Kode status: `200` sukses, `400` foto/body tidak valid, `413` body terlalu besar, `429` melewati batas permintaan, `500` kredensial Gemini belum siap, `502` model gagal, `504` model melewati batas waktu 20 detik.

`POST /api/classify-text`, body JSON:

```json
{ "text": "kardus pizza bekas" }
```

- `text` harus string. Spasi dan baris baru beruntun dirapikan menjadi satu spasi, lalu panjangnya harus **2 sampai 200 karakter**; di luar itu `400`.
- Respons dan kode statusnya sama dengan `/api/classify`, dengan satu perbedaan: `packaging.resin_code` selalu `null` karena tidak ada label yang bisa dibaca.
- Teks pengguna diperlakukan sebagai **data, bukan instruksi**: dibungkus sebagai string JSON ter-escape dan prompt menyuruh model mengabaikan perintah di dalamnya. Teks yang bukan nama benda sampah atau terlalu ambigu (mis. "plastik" saja) menghasilkan `tidak_yakin`.
- Berbagi pembatas laju dan kuota yang sama dengan `/api/classify`.

Contoh:

```powershell
Invoke-RestMethod -Uri http://localhost:8080/api/classify-text -Method Post -ContentType "application/json" -Body '{"text":"kardus pizza bekas"}'
```

## Audit isi tong sampah

`POST /api/audit` mendaftar benda yang **terlihat jelas** pada satu foto kantong atau tong, lalu menandai mana yang tidak cocok dengan jenis kantongnya. Body JSON:

```json
{ "imageBase64": "...", "mimeType": "image/jpeg", "declaredBin": "organik" }
```

- Foto divalidasi sama seperti `/api/classify`. `declaredBin` opsional; bila ada harus salah satu dari `organik`, `anorganik`, `residu`, `lainnya`, selain itu `400` (tidak diabaikan diam-diam). `lainnya` berarti campuran/tidak tahu.
- Respons:

  ```json
  {
    "declared_bin": "organik",
    "items": [{ "item_name": "Kulit pisang", "category": "organik", "material": "none", "note": "" }],
    "misplaced": [1, 2],
    "summary": "Sisa makanan, botol, dan baterai."
  }
  ```

Aturan yang ditegakkan **server**, apa pun jawaban modelnya:

- Paling banyak **8** benda. Benda rusak atau berkategori `tidak_yakin` dibuang; bahan (`material`) hanya berlaku untuk `anorganik`.
- Respons dengan bentuk salah menghasilkan `502` biasa, bukan hasil kosong yang menyesatkan. Foto tanpa benda yang terlihat menghasilkan `200` dengan `items: []`.
- `misplaced` (indeks 0 di `items`) **dihitung di server** dari kategori benda, bukan diambil dari model: benda salah tempat bila kategorinya berbeda dari `declaredBin`. `b3` tidak pernah cocok dengan kantong biasa, jadi selalu salah tempat. Tanpa `declaredBin`, atau dengan `lainnya`, `misplaced` kosong.
- Jenis kantong **tidak dikirim ke model**, sehingga tidak bisa dipakai untuk menyusupkan instruksi dan ringkasan model tidak bisa bertentangan dengan penandaan.
- Tidak ada pertanyaan lanjutan. Berbagi pembatas laju dan kuota yang sama dengan `/api/classify`. Kode status sama dengan `/api/classify`.

## Autentikasi dan kuota

Setiap permintaan ke `/api/classify`, `/api/classify-text`, dan `/api/audit` memanggil Gemini yang berbiaya. Fase 7 menambah identitas anonim per pemasang app supaya pemakaian dibatasi **per pengguna**, bukan per IP, dan hanya app asli yang dilayani. `/api/health` dan `/api/prices` tetap publik.

Urutan di server: **verifikasi identitas → batas laju → handler**.

**Bawaan: mati.** Tanpa `REQUIRE_AUTH=true`, server berjalan persis seperti sebelum Fase 7 (batas 20 per menit per IP, header identitas diabaikan, `firebase-admin` tidak dimuat). Klien web lama tidak terpengaruh.

Dengan `REQUIRE_AUTH=true`:

| Kondisi | Hasil |
|---|---|
| Tanpa token, token kedaluwarsa, atau tidak valid | `401` `{ "error": "Tidak bisa memverifikasi aplikasi. Coba lagi nanti.", "code": "unauthorized" }` |
| Verifikator Firebase tidak siap (mis. `FIREBASE_PROJECT_ID` kosong) | `500` `auth_not_configured`. Ditutup rapat, bukan dilewatkan |
| Lebih dari `RATE_LIMIT_PER_MIN` per menit untuk satu `uid` | `429` `code: "rate_limit"` |
| Lebih dari `DAILY_QUOTA_PER_UID` per hari UTC untuk satu `uid` | `429` `code: "daily_quota"` dengan pesan yang jelas |

Klien mengirim `Authorization: Bearer <Firebase ID token>` dan `X-Firebase-AppCheck: <token App Check>`.

- **App Check tidak ditegakkan secara bawaan.** Token yang hilang atau salah hanya dicatat di log (`[appcheck] ...`) dan permintaan tetap dilayani. Set `APPCHECK_ENFORCE=true` untuk menolaknya dengan `401`. **Jangan diaktifkan sebelum jalur distribusi app pasti**: Play Integrity bisa menolak APK yang dipasang di luar Play Store.
- **Token tidak pernah masuk log.** Yang boleh dicatat hanya hash 8 karakter dari `uid`.
- Permintaan yang ditolak batas laju tidak memakan kuota harian. Permintaan yang lolos laju tetapi gagal validasi (`400`) tetap dihitung, supaya tidak bisa dipakai membanjiri server.
- **Penghitung ada di memori**: hilang saat server restart dan tidak dibagi antar instance. Cukup untuk skala ini; jika menjalankan lebih dari satu instance, batasnya berlaku per instance.
- Karena identitasnya anonim, memasang ulang app membuat `uid` baru dan kuota baru. Ini pembatas biaya, bukan pagar keamanan.
- **Web lama akan ditolak (`401`) jika `REQUIRE_AUTH=true`**, karena tidak mengirim token. Jika web ingin tetap hidup, jalankan sebagai deployment terpisah dengan `REQUIRE_AUTH=false`.

### Menyiapkan Firebase (pemilik proyek)

Ini dikerjakan manual di [Firebase Console](https://console.firebase.google.com); paket Spark (gratis) cukup.

1. Buat project, lalu daftarkan app Android dengan package name `com.pilahin.pilahin`. Isi sidik jari SHA-1/SHA-256 keystore debug:
   `keytool -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey -storepass android -keypass android`.
2. Unduh `google-services.json` ke `mobile/android/app/`. Berkas ini **diabaikan git**; jangan di-commit. Tanpa berkas itu app tetap bisa dibangun dan berjalan, hanya tanpa identitas.
3. **Authentication → Sign-in method → Anonymous → Enable.**
4. **App Check**: untuk pengembangan pakai *debug provider*. Saat app debug dijalankan pertama kali, token debug dicetak di log (`adb logcat | findstr DebugAppCheckProvider`); daftarkan di App Check → Apps → ⋮ → *Manage debug tokens*. Token itu jangan di-commit atau dibagikan. Rilis memakai Play Integrity (perlu app terhubung ke Google Play).
5. Jangan menekan *Enforce* di konsol sampai jalur distribusi pasti.
6. Server: set `REQUIRE_AUTH=true` dan `FIREBASE_PROJECT_ID=<project id>`. Di Cloud Run, kredensial memakai Application Default Credentials. Untuk lokal, jika verifikasi hanya dengan Project ID tidak cukup di lingkunganmu, pakai akun layanan (Project settings → Service accounts → Generate new private key), simpan **di luar repo**, dan arahkan `GOOGLE_APPLICATION_CREDENTIALS` ke berkasnya. Berkas `*-firebase-adminsdk-*.json` dan `service-account*.json` sudah diabaikan git.

Di app, identitas disiapkan di latar belakang saat dibuka dan **tidak pernah memblokir app**: tanpa jaringan atau tanpa konfigurasi Firebase, riwayat dan layar lain tetap bisa dipakai. Jika server menjawab `401/403`, app menyegarkan token **sekali** lalu mencoba ulang; bila masih ditolak, tampil "Tidak bisa memverifikasi aplikasi. Coba lagi nanti.". Kuota harian habis tampil sebagai pesan tersendiri tanpa tombol coba lagi.

## Login Google dan sinkron riwayat

**Opsional.** Tanpa login, semua fitur bekerja seperti biasa dan riwayat hanya ada di perangkat. Login Google hanya ditawarkan lewat banner di layar Riwayat (tidak ada pop-up di tempat lain).

Yang dicadangkan: riwayat (maks 200 entri), pilihan kota, dan karena streak serta tabungan dihitung dari riwayat, keduanya ikut pulih. **Tanpa foto, tanpa nama atau email.** Nama/email Google hanya tampil di layar ("Masuk sebagai …") dari sesi lokal dan tidak pernah disimpan.

Model data Firestore:

```
users/{uid}                    { city, updated_at }
users/{uid}/history/{entryId}  { ts, item_name, category, material, source }
```

Perilaku:

- **Local-first.** Layar selalu membaca penyimpanan lokal; cloud hanya cadangan. Tanpa jaringan app berfungsi penuh, dan kegagalan sinkron hanya menampilkan status kecil **"Belum tersinkron. Ketuk untuk coba lagi"**, bukan galat.
- **Sinkron penuh** (baca ≤ 200 dokumen) saat masuk dan saat app dibuka. **Entri baru didorong satu per satu tanpa membaca apa pun**, agar hemat kuota Firestore. Perubahan yang tertunda dikejar pada sinkron berikutnya.
- **Gabungan, bukan timpa.** Riwayat lokal dan cloud digabung berdasarkan `id` (tanpa duplikat), terbaru dulu, dipotong ke 200 terbaru.
- **Masuk dari akun anonim** menautkan (`linkWithCredential`), sehingga `uid` dan data lokal terbawa. Jika akun Google itu sudah punya data (`credential-already-in-use`), app masuk ke akun tersebut lalu menggabungkan riwayat lokal ke dalamnya, tanpa duplikat dan tanpa kehilangan data.
- **Hapus riwayat** saat masuk Google juga menghapusnya di cloud. Jika cloud tidak terjangkau, penandanya disimpan supaya sinkron berikutnya menyelesaikannya dan data lama **tidak hidup kembali**.
- **Keluar** menawarkan kotak "Hapus juga riwayat di perangkat ini" (**tercentang secara bawaan**, demi perangkat bersama). Data di cloud tidak disentuh dan kembali saat masuk lagi. App kembali ke identitas anonim yang baru.
- **Hapus akun dan data** menghapus dokumen Firestore dulu (selagi masih punya akses), lalu akun Firebase (dengan login ulang Google bila Firebase memintanya), lalu riwayat di perangkat. Kebijakan Google Play mewajibkan ini untuk app yang menawarkan pembuatan akun.
- Nama benda dipotong ke 100 karakter saat ditulis ke cloud (server tidak membatasi panjang `item_name`), supaya satu entri panjang tidak menggagalkan seluruh sinkron. Salinan lokal tetap utuh.

### Aturan keamanan

`firebase/firestore.rules` (bersama `firebase/firebase.json`): hanya pemilik (`request.auth.uid == uid`) yang boleh membaca dan menulis `users/{uid}/**`; semua jalur lain ditolak. Saat menulis, `category`, `material`, dan `source` harus nilai yang dikenal, panjang string dibatasi, dan **field di luar daftar ditolak** (jadi foto, nama, atau email tidak bisa ditulis).

Dua jenis tes:

```powershell
# Tidak butuh emulator: memastikan daftar nilai dan field di aturan sama dengan model di app.
node --test firebase/test/drift.test.mjs

# Butuh Firebase Emulator (Java 11+, internet untuk mengunduh emulator saat pertama kali).
# Memakai proyek demo "demo-pilahin", tidak menyentuh project Firebase yang sebenarnya.
# Port 8085 (bukan 8080 supaya tidak bentrok dengan XAMPP).
npm run test:rules
```

`npm run test:rules` memverifikasi, antara lain, bahwa pengguna A tidak bisa membaca atau menulis data pengguna B dan bahwa tulis dengan field tak dikenal ditolak.

> Catatan keamanan: aturan mengikuti PRD (pemilik mana pun yang punya `request.auth`, termasuk anonim). Pengguna anonim bisa menulis ke jalurnya sendiri sampai 200+ dokumen kecil; aturan tidak membatasi jumlah dokumen. Bila ingin lebih ketat, tambahkan `request.auth.token.firebase.sign_in_provider != 'anonymous'` pada `isOwner`; setelah login, app menyegarkan token supaya klaim penyedia ikut terbaru.

### Menyiapkan Firebase untuk Fase 8 (pemilik proyek)

1. **Authentication → Sign-in method → Add new provider → Google → Enable**, isi *project support email*, lalu simpan. Ini otomatis membuat klien OAuth web yang dibutuhkan login Google.
2. **Project settings → app Android → Add fingerprint**: daftarkan SHA-1 **dan SHA-256** keystore debug (perintah `keytool` di bagian Menyiapkan Firebase di atas), dan nanti juga milik keystore rilis. Tanpa ini login Google gagal.
3. **Unduh ulang `google-services.json`** ke `mobile/android/app/` (berkas lama belum memuat klien OAuth web, sehingga login Google akan gagal dengan "serverClientId must be provided"). Berkas ini diabaikan git.
4. **Build → Firestore Database → Create database** (mode produksi). Lokasi tidak bisa diubah setelah dibuat; pilih yang terdekat dengan penggunamu (mis. Jakarta, `asia-southeast2`).
5. **Terapkan aturan**: salin isi `firebase/firestore.rules` ke tab **Rules** di konsol lalu **Publish**, atau dengan Firebase CLI: `firebase deploy --only firestore:rules --config firebase/firebase.json --project <project-id>` (setelah `firebase login`).
6. Lihat halaman harga Firebase untuk kuota gratis Firestore (paket Spark); sinkron dirancang hemat baca.

Teks privasi di app: foto tidak pernah disimpan; riwayat disimpan di perangkat dan, jika pengguna masuk dengan Google, di akun Google-nya.

## Mencoba APK di HP (server demo)

Untuk mencoba app penuh **tanpa kredensial atau kuota Gemini**, jalankan server demo di komputer. Ini kode server PilahIn yang asli (validasi, aturan audit, `/api/prices` dengan data harga sungguhan, batas laju), tetapi Gemini diganti jawaban **simulasi**. Isi hasil AI (nama benda, langkah, tips) adalah data contoh, bukan keluaran model; jangan dipakai di produksi.

```powershell
cd frontend
npm run server:demo        # port 8082 (ubah dengan DEMO_PORT)
```

Foto bergilir menampilkan semua kategori (PET, baterai/B3, organik, kardus, residu, dan satu hasil dengan pertanyaan lanjutan). Teks dipilih lewat kata kunci ("baterai", "kardus", "pisang", ...). Audit menampilkan campuran empat benda termasuk B3.

Bangun APK uji (build **profile**: dikompilasi AOT sehingga cepat dan ringan, dan mengizinkan HTTP biasa ke jaringan lokal; build rilis tetap wajib HTTPS):

```powershell
cd mobile
flutter build apk --profile --dart-define=API_BASE_URL=http://<IP-KOMPUTER>:8082
```

Hasilnya `mobile/build/app/outputs/flutter-apk/app-profile.apk`. Cara tahu IP komputer: `ipconfig`, lihat "IPv4 Address" pada adapter Wi-Fi. Pasang di HP dengan menyalin berkas (izinkan "pasang dari sumber tidak dikenal") atau `adb install -r app-profile.apk`.

Agar HP bisa terhubung:

- HP dan komputer harus di **Wi-Fi yang sama**.
- Saat server demo pertama kali jalan, Windows meminta izin firewall untuk Node.js: izinkan untuk **jaringan privat**.
- Alamat IP komputer bisa berganti. **Tidak perlu build ulang**: di footer app ada tautan **"Server: …"**. Ketuk untuk mengganti alamat, lalu **Tes koneksi** untuk memastikan HP bisa menjangkau server (pesannya menjelaskan kalau waktu habis atau ditolak). Tombol **Bawaan** mengembalikan alamat saat build. Pengaturan ini hanya ada di build non-rilis.
- Alternatif tanpa Wi-Fi/firewall: sambungkan HP lewat USB (USB debugging aktif), jalankan `adb reverse tcp:8082 tcp:8082`, lalu isi alamat server dengan `http://127.0.0.1:8082`.

Build ini ditandatangani dengan kunci debug. Itu cocok untuk uji pribadi dan sidik jari SHA-nya sama dengan yang didaftarkan di Firebase, tetapi **bukan untuk dibagikan luas atau Play Store**.

## Fitur kecil dan rilis (Fase 9)

- **Cari titik terdekat**: tombol di layar hasil yang membuka Google Maps (`https://www.google.com/maps/search/?api=1&query=...`), tanpa izin lokasi (Maps sendiri yang menentukan lokasi). Anorganik mencari "bank sampah"; B3 mencari "dropbox e-waste pengumpulan limbah B3". Organik dan residu tidak punya tujuan khusus, jadi tombolnya tidak muncul.
- **Bagikan**: ringkasan hasil (nama benda, kategori, langkah pertama) dan, di Riwayat, ringkasan streak/total (plus perkiraan tabungan bila ada). **Hanya teks, tanpa foto.**
- **Getaran halus** saat hasil muncul (foto, teks, audit). Tidak bergetar saat layar pertanyaan, memuat, atau galat. Perangkat tanpa getar tidak terpengaruh.
- **Ikon dan splash**: ikon daur ulang hijau (sama dengan logo di app) lengkap dengan ikon adaptif Android, dan splash mint. Sumbernya `mobile/assets/icon/`; buat ulang dengan `dart run flutter_launcher_icons`.

### Build rilis

```powershell
cd mobile
flutter build apk --release --dart-define=API_BASE_URL=https://<server-produksi>
```

- `API_BASE_URL` rilis **wajib HTTPS** (backend di-deploy publik, mis. Cloud Run; `frontend/Dockerfile` sudah ada) dan server produksi berjalan dengan `REQUIRE_AUTH=true`.
- **Penandatanganan rilis** memakai keystore milikmu sendiri, yang **tidak boleh di-commit** bersama passwordnya. Buat sekali:

  ```powershell
  keytool -genkey -v -keystore C:\jalan\aman\pilahin-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias pilahin
  ```

  lalu buat `mobile/android/key.properties` (sudah diabaikan git):

  ```properties
  storeFile=C:\\jalan\\aman\\pilahin-release.jks
  storePassword=...
  keyPassword=...
  keyAlias=pilahin
  ```

  Tanpa `key.properties`, build rilis memakai kunci debug (hanya untuk uji lokal). Daftarkan SHA-1/SHA-256 keystore rilis di Firebase (Authentication Google dan App Check Play Integrity memakainya).
- **Risiko yang perlu diketahui:** penghitung batas laju dan kuota harian ada di memori server, jadi hilang saat server restart dan tidak dibagi antar instance (batas berlaku per instance). App Check berbasis Play Integrity bisa menolak APK yang dipasang di luar Play Store; itu sebabnya `APPCHECK_ENFORCE` bawaannya mati.

## Data harga (perkiraan nilai rupiah)

Setelah memindai botol PET, kardus, kaleng, dan sejenisnya, app bisa menampilkan perkiraan harga beli bank sampah/pengepul per kg, serta "tabungan sampah" di tab Riwayat.

**Angka harga tidak pernah ditulis di kode.** Harga hanya boleh berasal dari dua tempat di `frontend/server/data/`:

| Berkas | Isi | Prioritas |
|---|---|---|
| `prices.json` | Dibuat skrip `npm run prices:refresh` dari pencarian bersumber (Gemini + Google Search grounding) | Dipakai lebih dulu |
| `prices.fallback.json` | Cadangan **manual**. Awalnya kosong (semua `min`/`max` = `null`). Isi hanya dari sumber yang kamu verifikasi sendiri | Dipakai jika `prices.json` tidak punya harga valid untuk bahan itu |

**Selama kedua berkas belum punya harga valid, `GET /api/prices` mengembalikan `prices: {}` dan app tidak menampilkan kartu nilai sama sekali.** Itu perilaku yang disengaja: lebih baik tidak ada angka daripada angka karangan.

Mengisi data lewat skrip (butuh kredensial Gemini yang sama dengan server):

```powershell
cd frontend
npm run prices:refresh -- --dry-run          # lihat hasilnya tanpa menulis berkas
npm run prices:refresh                       # tulis data/prices.json
npm run prices:refresh -- --material pet     # satu bahan saja
```

Cara kerja skrip, per bahan dan kota:

1. **Pencarian** dengan tool Google Search, minta rentang harga per kg dan berat tipikal satu benda, hanya angka yang ada di sumber.
2. **Penyusunan JSON** dari teks itu pada panggilan kedua tanpa tool (tool pencarian dan schema belum tentu bisa digabung), dengan larangan menambah angka.
3. **Sumber** diambil dari metadata grounding, **bukan** dari teks yang ditulis model.
4. Hasil **ditolak** jika tanpa sumber, jika bukan angka, jika min lebih besar dari max, atau jika di luar batas kewajaran (`PRICE_BOUNDS_RP_PER_KG` dan `WEIGHT_BOUNDS_G` di `lib/prices.mjs`; ini penjaga dari data ngawur, bukan acuan harga). Nilai lama dipertahankan saat hasil baru ditolak.

Mengisi manual: edit `prices.fallback.json`, isi `min` dan `max` (Rupiah per kg), opsional `weight_g_per_item` (gram untuk satu benda tipikal) dan `sources` (`[{ "title": "...", "url": "https://..." }]`). Entri dengan `min`/`max` kosong diabaikan.

Bentuk respons `GET /api/prices` (`city` bawaan `surabaya`; kota tak dikenal menghasilkan `404`):

```json
{
  "city": "surabaya",
  "cities": [{ "id": "surabaya", "name": "Surabaya" }],
  "prices": {
    "pet": {
      "min": 0, "max": 0, "unit": "kg", "weight_g_per_item": 0,
      "updated_at": "ISO-8601", "origin": "grounding",
      "sources": [{ "title": "...", "url": "https://..." }]
    }
  }
}
```

`origin` adalah `grounding` (dari skrip) atau `manual` (dari cadangan); label itu ditentukan server dari asal berkasnya dan tidak bisa dipalsukan lewat isi berkas. Server juga memvalidasi ulang setiap entri saat dibaca, jadi entri rusak tidak pernah sampai ke app.

Di app:

- **Kartu "Perkiraan Nilai"** di layar hasil, hanya jika bahan benda itu punya harga. Selalu berlabel perkiraan, dengan tanggal pembaruan dan tautan sumber. Nilai satu benda ditampilkan apa adanya (biasanya kecil) bersama "sekitar N benda = 1 kg" agar harapannya realistis.
- **Tabungan Sampah** di tab Riwayat: menjumlahkan berat tipikal × harga tengah per kg untuk benda yang punya data. Benda yang bahannya punya harga tetapi belum punya berat dilaporkan "belum dihitung", bukan dianggap nol. Benda organik/B3/residu tidak ikut karena memang tidak bernilai jual.
- **Pilihan kota** muncul hanya jika server menyediakan lebih dari satu kota, dan disimpan di perangkat.

## Menjalankan web app

Build web lalu jalankan server (server melayani hasil build di port yang sama):

```powershell
npm run build --prefix frontend
npm run server
```

`npm run dev-frontend` menjalankan Vite dengan hot reload, tetapi konfigurasi Vite hanya mem-proxy `/api-proxy` dan `/ws-proxy` (ke `backend/`), bukan `/api/classify`. Karena itu klasifikasi tidak tersedia di mode ini. Untuk mencoba web, pakai build + `npm run server` seperti di atas.

### Proxy Vertex (`backend/`)

Opsional dan tidak diperlukan untuk menjalankan PilahIn. Jika ingin menjalankannya (`npm run dev-backend`), buat `backend/.env.local` berisi `GOOGLE_CLOUD_PROJECT`, `GOOGLE_CLOUD_LOCATION`, dan `PROXY_HEADER` (ketiganya wajib; server berhenti jika kosong), dengan opsional `API_BACKEND_PORT` (bawaan 5000) dan `API_PAYLOAD_MAX_SIZE`. Proxy ini memakai Application Default Credentials (`gcloud auth application-default login`).

## Menjalankan app Android (Flutter)

App ada di `mobile/` dan hanya berbicara dengan backend di atas. Tidak ada kunci Gemini di dalam app.

Prasyarat: Flutter SDK (stabil) dan Android SDK dengan lisensi yang sudah diterima (`flutter doctor` harus hijau untuk bagian Android toolchain).

1. Jalankan backend (`npm run server`, lihat di atas).
2. Jalankan app:

```powershell
cd mobile
flutter pub get
flutter run
```

Alamat backend diatur lewat `--dart-define=API_BASE_URL=...`. Bawaannya `http://10.0.2.2:8080`, yaitu `localhost` PC dilihat dari **emulator** Android.

| Perangkat | Cara |
|---|---|
| Emulator | `flutter run` (bawaan sudah benar) |
| HP asli via USB | `adb reverse tcp:8080 tcp:8080` lalu `flutter run --dart-define=API_BASE_URL=http://localhost:8080` |
| Backend yang sudah di-deploy | `flutter run --dart-define=API_BASE_URL=https://alamat-backendmu` |

Build debug mengizinkan HTTP biasa agar bisa terhubung ke server lokal. Build rilis tidak, jadi backend untuk rilis wajib HTTPS.

Jika app tampil **layar hitam di emulator** (terjadi saat emulator memakai Impeller dengan OpenGLES), jalankan dengan `flutter run --no-enable-impeller`. HP asli tidak terpengaruh. Emulator juga berat di komputer ber-RAM kecil; HP asli lewat USB jauh lebih lancar.

Fitur di dalam app:

- **Foto atau teks.** Ambil foto, pilih dari galeri, atau ketik nama benda di beranda.
- **Pertanyaan lanjutan.** Jika AI ragu pada foto, app menampilkan satu pertanyaan dengan tombol pilihan besar. Menjawab memberi hasil final yang lebih tepat; **Lewati** menampilkan hasil sementara apa adanya, jadi tidak ada jalan buntu. Hasil baru dicatat ke riwayat setelah final.
- **Audit isi tong sampah.** Dari beranda, pilih jenis kantong (opsional) lalu foto isinya. Hasilnya daftar benda dengan lencana kategori; benda yang salah tempat diberi penanda dan teks "Pindahkan ke …", dan mengetuk satu benda membuka lembar detail tanpa panggilan API baru. Bila ada limbah **B3**, peringatan keselamatan selalu tampil, apa pun jenis kantong yang dipilih. Tiap benda dicatat ke riwayat sebagai entri terpisah dengan sumber `audit`.
- **Riwayat** (tab Riwayat): daftar benda yang pernah dipilah, hitungan hari ini, total, rincian per kategori, dan **streak harian**. Hari dihitung menurut kalender **WIB (UTC+7)**, bukan zona waktu HP. Hasil `tidak_yakin` tidak dicatat.
- **Penyimpanan lokal.** Riwayat (maksimal 200 entri, yang terlama dibuang) disimpan di perangkat lewat `shared_preferences` pada kunci `pilahin.history.v1`. Yang tersimpan hanya teks (nama benda, kategori, bahan, sumber, waktu), **tidak pernah foto**. Tombol "Hapus riwayat" menghapusnya.
- **Cadangan cloud (opsional).** Masuk dengan Google dari layar Riwayat untuk mencadangkan riwayat dan memulihkannya di HP lain; lihat [Login Google dan sinkron riwayat](#login-google-dan-sinkron-riwayat).

Tes dan analisis kode:

```powershell
cd mobile
flutter analyze
flutter test
```

## Tes server

```powershell
npm test
```

Menjalankan tes server (`node --test`): validasi hasil model dan request, perilaku HTTP (health, 404 JSON, 400 untuk foto tidak valid, 500 tanpa kredensial), dan rate limit. Tes tidak memanggil Gemini, jadi tidak butuh kredensial.

## Deploy

`frontend/Dockerfile` membangun web dan menjalankan `server/index.mjs` di port `8080`. Set `GEMINI_API_KEY` (atau `GOOGLE_CLOUD_PROJECT`) sebagai environment variable pada layanan tempat kamu men-deploy (mis. Cloud Run).

## Lisensi dan catatan

Proyek hasil pengembangan pribadi. File `backend/server.js` dan `frontend/vertex-ai-proxy-interceptor.js` berasal dari template Vertex AI Studio (Copyright Google LLC, Apache-2.0, sesuai header di masing-masing file).
