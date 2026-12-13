import '../models/enums.dart';

/// Teks panduan statis untuk layar audit. Ini penjelasan umum per kategori, bukan data
/// (tidak ada angka harga atau fakta spesifik), sehingga aman ditulis di klien dan tidak
/// perlu panggilan API baru saat lembar detail dibuka.

/// Nama bahan untuk ditampilkan. String kosong untuk [WasteMaterial.none].
String materialLabel(WasteMaterial material) {
  switch (material) {
    case WasteMaterial.pet:
      return 'Plastik PET';
    case WasteMaterial.hdpe:
      return 'Plastik HDPE';
    case WasteMaterial.pp:
      return 'Plastik PP';
    case WasteMaterial.ps:
      return 'Plastik PS (styrofoam)';
    case WasteMaterial.ldpeFilm:
      return 'Plastik lembaran (LDPE)';
    case WasteMaterial.kardus:
      return 'Kardus';
    case WasteMaterial.kertas:
      return 'Kertas';
    case WasteMaterial.kalengAluminium:
      return 'Kaleng aluminium';
    case WasteMaterial.logamLain:
      return 'Logam lain';
    case WasteMaterial.kaca:
      return 'Kaca';
    case WasteMaterial.lainnya:
      return 'Bahan lain';
    case WasteMaterial.none:
      return '';
  }
}

/// Tujuan yang benar untuk satu kategori, dipakai pada teks "Pindahkan ke …".
String destinationLabel(WasteCategory category) {
  switch (category) {
    case WasteCategory.organik:
      return 'sampah organik';
    case WasteCategory.anorganik:
      return 'sampah anorganik';
    case WasteCategory.residu:
      return 'sampah residu';
    case WasteCategory.b3:
      return 'titik pengumpulan B3';
    case WasteCategory.tidakYakin:
      return '';
  }
}

/// Peringatan keselamatan B3. Selalu ditampilkan bila ada benda B3, apa pun jenis kantongnya.
const String b3SafetyText =
    'Jangan dibuang bersama sampah rumah tangga biasa. Simpan terpisah di wadah tertutup, '
    'jauhkan dari anak-anak, dan bawa ke titik pengumpulan limbah B3 atau dropbox e-waste terdekat.';

/// Panduan singkat penanganan per kategori untuk lembar detail.
List<String> categoryHandling(WasteCategory category) {
  switch (category) {
    case WasteCategory.organik:
      return const [
        'Buang ke wadah sampah organik atau jadikan kompos.',
        'Jangan dicampur dengan plastik, kaca, atau logam.',
      ];
    case WasteCategory.anorganik:
      return const [
        'Bersihkan dan keringkan bila perlu.',
        'Pisahkan menurut bahan supaya mudah didaur ulang atau disetor ke bank sampah.',
      ];
    case WasteCategory.b3:
      return const [
        'Simpan terpisah di wadah tertutup, jauh dari anak-anak.',
        'Bawa ke titik pengumpulan limbah B3 atau dropbox e-waste.',
      ];
    case WasteCategory.residu:
      return const [
        'Buang ke wadah sampah residu.',
        'Sampah ini sulit didaur ulang, jadi kurangi pemakaiannya bila bisa.',
      ];
    case WasteCategory.tidakYakin:
      return const [];
  }
}
