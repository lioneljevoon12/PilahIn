import '../core/errors.dart';
import 'enums.dart';
import 'follow_up.dart';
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
    this.followUp,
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

  /// Pertanyaan klarifikasi dari AI. Hanya ada pada hasil sementara (putaran pertama) dan
  /// hanya untuk benda yang dikenali sebagai sampah dengan keyakinan sedang atau rendah.
  final FollowUp? followUp;

  /// Salinan tanpa pertanyaan: dipakai saat hasil sudah final (dijawab atau dilewati),
  /// supaya tidak pernah ada putaran kedua.
  ClassificationResult withoutFollowUp() => ClassificationResult(
        itemName: itemName,
        category: category,
        confidence: confidence,
        disposalSteps: disposalSteps,
        recycleTips: recycleTips,
        impactFact: impactFact,
        material: material,
        packaging: packaging,
        upcycleIdeas: upcycleIdeas,
      );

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
    final confidence = ConfidenceLevel.parseOrDefault(data['confidence']);

    // Pertanyaan hanya berlaku untuk sampah yang dikenali dengan keyakinan sedang/rendah.
    // Foto buram atau bukan sampah (tidak_yakin) tidak pernah menjadi pertanyaan.
    final mayAsk = category != WasteCategory.tidakYakin && confidence != ConfidenceLevel.tinggi;

    return ClassificationResult(
      itemName: itemName,
      category: category,
      confidence: confidence,
      disposalSteps: disposalSteps.isEmpty ? _defaultDisposalSteps : disposalSteps,
      recycleTips: recycleTips,
      impactFact: impactFact.isEmpty ? _defaultImpactFact : impactFact,
      material: isAnorganik
          ? WasteMaterial.parseOrDefault(data['material'])
          : WasteMaterial.none,
      packaging: PackagingInfo.tryParse(data['packaging']),
      upcycleIdeas: isAnorganik ? UpcycleIdea.parseList(data['upcycle_ideas']) : const [],
      followUp: mayAsk ? FollowUp.tryParse(data['follow_up']) : null,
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
