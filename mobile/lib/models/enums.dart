/// Kategori sampah. Nilai [value] sama persis dengan yang dikirim server.
enum WasteCategory {
  organik('organik'),
  anorganik('anorganik'),
  b3('b3'),
  residu('residu'),
  tidakYakin('tidak_yakin');

  const WasteCategory(this.value);

  final String value;

  /// Mengurai teks dari server (abaikan spasi dan huruf besar). `null` jika tidak dikenal.
  static WasteCategory? tryParse(Object? raw) {
    if (raw is! String) return null;
    final normalized = raw.trim().toLowerCase();
    for (final category in WasteCategory.values) {
      if (category.value == normalized) return category;
    }
    return null;
  }
}

enum ConfidenceLevel {
  tinggi('tinggi'),
  sedang('sedang'),
  rendah('rendah');

  const ConfidenceLevel(this.value);

  final String value;

  /// Nilai tak dikenal atau hilang menjadi [sedang], sama seperti web.
  static ConfidenceLevel parseOrDefault(Object? raw) {
    if (raw is String) {
      final normalized = raw.trim().toLowerCase();
      for (final level in ConfidenceLevel.values) {
        if (level.value == normalized) return level;
      }
    }
    return ConfidenceLevel.sedang;
  }
}

/// Jenis bahan benda. Nilai [value] sama persis dengan yang dikirim server.
/// [none] berarti bukan benda yang bisa dijual/didaur ulang.
enum WasteMaterial {
  pet('pet'),
  hdpe('hdpe'),
  pp('pp'),
  ps('ps'),
  ldpeFilm('ldpe_film'),
  kardus('kardus'),
  kertas('kertas'),
  kalengAluminium('kaleng_aluminium'),
  logamLain('logam_lain'),
  kaca('kaca'),
  lainnya('lainnya'),
  none('none');

  const WasteMaterial(this.value);

  final String value;

  /// Nilai tak dikenal, hilang, atau bukan string menjadi [none].
  static WasteMaterial parseOrDefault(Object? raw) {
    if (raw is String) {
      final normalized = raw.trim().toLowerCase();
      for (final material in WasteMaterial.values) {
        if (material.value == normalized) return material;
      }
    }
    return WasteMaterial.none;
  }
}

/// Jenis kegagalan, sesuai tabel pemetaan error di PRD (bagian 5).
enum ErrorKind {
  invalidFile,
  offline,
  timeout,
  rateLimit,
  invalidResponse,
  serverError,

  /// Server menolak identitas aplikasi (401/403), bahkan setelah token disegarkan.
  unauthorized,

  /// Kuota harian pengguna habis (429 dengan kode `daily_quota`). Mengulang tidak membantu.
  quotaExceeded,
}
