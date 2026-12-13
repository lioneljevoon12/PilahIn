import '../core/errors.dart';
import 'enums.dart';

/// Jenis kantong yang dinyatakan pengguna sebelum memotret. Nilai [value] sama persis dengan
/// yang dikirim ke server. [lainnya] berarti campuran/tidak tahu, sehingga tidak ada benda
/// yang dinilai salah tempat.
enum DeclaredBin {
  organik('organik', 'Organik', WasteCategory.organik),
  anorganik('anorganik', 'Anorganik', WasteCategory.anorganik),
  residu('residu', 'Residu', WasteCategory.residu),
  lainnya('lainnya', 'Campuran / tidak tahu', null);

  const DeclaredBin(this.value, this.label, this.category);

  final String value;
  final String label;

  /// Kategori yang cocok dengan kantong ini, atau `null` jika tidak ada yang dinilai.
  final WasteCategory? category;
}

/// Satu benda hasil audit. Tidak pernah berkategori `tidak_yakin`.
class AuditItem {
  const AuditItem({
    required this.itemName,
    required this.category,
    this.material = WasteMaterial.none,
    this.note = '',
  });

  final String itemName;
  final WasteCategory category;
  final WasteMaterial material;

  /// Catatan singkat dari AI. Boleh kosong.
  final String note;
}

/// Indeks benda yang tidak cocok dengan jenis kantong.
///
/// Aturan yang sama dengan server, dihitung ulang di klien dari jenis kantong yang benar-benar
/// diminta (bukan dari daftar yang dikirim balik), sebagai jaring pengaman:
/// - tanpa jenis kantong atau "lainnya": tidak ada yang dinilai;
/// - selain itu, benda salah tempat jika kategorinya berbeda. B3 tidak pernah cocok dengan
///   kantong biasa, jadi selalu salah tempat.
List<int> computeMisplaced(List<AuditItem> items, DeclaredBin? bin) {
  final target = bin?.category;
  if (target == null) return const [];
  return [
    for (var i = 0; i < items.length; i++)
      if (items[i].category != target) i,
  ];
}

/// Hasil audit isi tong sampah. Bentuknya mengikuti respons `POST /api/audit`.
class AuditResult {
  AuditResult({required this.items, required this.summary, this.declaredBin})
    : misplaced = computeMisplaced(items, declaredBin);

  static const int maxItems = 8;
  static const String _defaultSummary =
      'Berikut benda yang terlihat jelas di dalam kantong.';

  final List<AuditItem> items;
  final String summary;
  final DeclaredBin? declaredBin;

  /// Indeks di [items] yang salah tempat. Selalu kosong jika kantong tidak dinilai.
  final List<int> misplaced;

  bool isMisplaced(int index) => misplaced.contains(index);

  /// Ada sampah B3. Peringatan keselamatan selalu tampil, apa pun jenis kantongnya.
  bool get hasB3 => items.any((i) => i.category == WasteCategory.b3);

  /// Kantong dinilai (bukan "lainnya" atau tidak dipilih).
  bool get isJudged => declaredBin?.category != null;

  /// Mengurai JSON dari server dengan toleran.
  ///
  /// Benda yang rusak dibuang satu per satu dan paling banyak [maxItems] disimpan. Gagal hanya
  /// jika bentuknya salah, atau ada benda tetapi tak satu pun bisa dibaca. Daftar `misplaced`
  /// dari server tidak dipakai; lihat [computeMisplaced].
  factory AuditResult.fromJson(Object? data, {DeclaredBin? declaredBin}) {
    const invalid = ClassifyException(
      ErrorKind.invalidResponse,
      'Hasil audit tidak terbaca',
      'Format jawaban dari sistem tidak sesuai. Silakan coba lagi.',
    );

    if (data is! Map) throw invalid;
    final rawItems = data['items'];
    if (rawItems is! List) throw invalid;

    final items = <AuditItem>[];
    for (final raw in rawItems) {
      if (items.length >= maxItems) break;
      if (raw is! Map) continue;

      final nameRaw = raw['item_name'];
      final name = nameRaw is String ? nameRaw.trim() : '';
      final category = WasteCategory.tryParse(raw['category']);
      if (name.isEmpty || category == null || category == WasteCategory.tidakYakin) {
        continue;
      }

      final noteRaw = raw['note'];
      items.add(
        AuditItem(
          itemName: name,
          category: category,
          // Bahan hanya berlaku untuk anorganik, sama seperti hasil klasifikasi tunggal.
          material: category == WasteCategory.anorganik
              ? WasteMaterial.parseOrDefault(raw['material'])
              : WasteMaterial.none,
          note: noteRaw is String ? noteRaw.trim() : '',
        ),
      );
    }

    if (rawItems.isNotEmpty && items.isEmpty) throw invalid;

    final summaryRaw = data['summary'];
    final summary = summaryRaw is String && summaryRaw.trim().isNotEmpty
        ? summaryRaw.trim()
        : _defaultSummary;

    return AuditResult(
      items: items,
      summary: summary,
      declaredBin: declaredBin,
    );
  }
}
