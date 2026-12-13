import '../core/errors.dart';
import 'enums.dart';
import 'packaging_info.dart';
import 'upcycle_idea.dart';

/// Hasil klasifikasi satu benda. Bentuknya mengikuti respons `POST /api/classify`.
class ClassificationResult {
  const ClassificationResult({
    required this.itemName,
    required this.category,
    required this.confidence,
    required this.disposalSteps,
    required this.recycleTips,
    required this.impactFact,
    this.material = WasteMaterial.none,
    this.packaging,
    this.upcycleIdeas = const [],
  });

  static const int maxDisposalSteps = 4;
  static const int maxRecycleTips = 3;

  static const List<String> _defaultDisposalSteps = [
    'Pastikan sampah bersih dan terpisah dari jenis sampah lainnya.',
    'Buang pada tempat sampah sesuai kategori yang tersedia.',
  ];
  static const String _defaultImpactFact =
      'Memilah sampah dari sumbernya membantu mengurangi timbunan sampah di TPA dan memudahkan proses daur ulang.';

  final String itemName;
  final WasteCategory category;
  final ConfidenceLevel confidence;
  final List<String> disposalSteps;
  final List<String> recycleTips;
  final String impactFact;

  /// Jenis bahan. [WasteMaterial.none] jika bukan benda yang bisa didaur ulang.
  final WasteMaterial material;

  /// Info kemasan. `null` jika bukan kemasan atau tidak ada yang terbaca.
  final PackagingInfo? packaging;

  /// Ide kreasi dari bekas (0 sampai 2). Selalu kosong kecuali kategori anorganik.
  final List<UpcycleIdea> upcycleIdeas;

  /// Mengurai JSON dari server dengan toleran.
  ///
  /// Field yang hilang atau salah bentuk diberi nilai bawaan. Hanya `item_name` kosong atau
  /// `category` tidak dikenal yang dianggap gagal, karena tanpa itu hasilnya tidak berarti.
  factory ClassificationResult.fromJson(Object? data) {
    if (data is! Map) {
      throw const ClassifyException(
        ErrorKind.invalidResponse,
        'Hasil AI tidak terbaca',
        'Format jawaban dari sistem tidak sesuai. Silakan coba lagi.',
      );
    }

    final itemNameRaw = data['item_name'];
    final itemName = itemNameRaw is String ? itemNameRaw.trim() : '';
    final category = WasteCategory.tryParse(data['category']);

    if (itemName.isEmpty || category == null) {
      throw const ClassifyException(
        ErrorKind.invalidResponse,
        'Hasil AI tidak lengkap',
        'Kami belum bisa membaca hasil identifikasi dengan benar. Coba foto ulang atau ulangi.',
      );
    }

    final disposalSteps = _cleanList(data['disposal_steps'], maxDisposalSteps);
    final recycleTips = _cleanList(data['recycle_tips'], maxRecycleTips);
    final impactRaw = data['impact_fact'];
    final impactFact = impactRaw is String ? impactRaw.trim() : '';

    // Jaring pengaman di sisi klien (server sudah melakukan hal yang sama):
    // kreasi dan bahan hanya berlaku untuk anorganik.
    final isAnorganik = category == WasteCategory.anorganik;

    return ClassificationResult(
      itemName: itemName,
      category: category,
      confidence: ConfidenceLevel.parseOrDefault(data['confidence']),
      disposalSteps: disposalSteps.isEmpty ? _defaultDisposalSteps : disposalSteps,
      recycleTips: recycleTips,
      impactFact: impactFact.isEmpty ? _defaultImpactFact : impactFact,
      material: isAnorganik
          ? WasteMaterial.parseOrDefault(data['material'])
          : WasteMaterial.none,
      packaging: PackagingInfo.tryParse(data['packaging']),
      upcycleIdeas: isAnorganik ? UpcycleIdea.parseList(data['upcycle_ideas']) : const [],
    );
  }

  static List<String> _cleanList(Object? value, int max) {
    if (value is! List) return const [];
    return value
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .take(max)
        .toList(growable: false);
  }
}
