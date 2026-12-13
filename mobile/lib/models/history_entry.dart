import 'dart:math';

import 'enums.dart';

/// Dari mana sebuah entri riwayat berasal.
enum HistorySource {
  photo('photo'),
  text('text'),
  audit('audit');

  const HistorySource(this.value);

  final String value;

  /// Nilai tak dikenal atau hilang menjadi [photo].
  static HistorySource parseOrDefault(Object? raw) {
    if (raw is String) {
      final normalized = raw.trim().toLowerCase();
      for (final source in HistorySource.values) {
        if (source.value == normalized) return source;
      }
    }
    return HistorySource.photo;
  }
}

/// Satu benda yang pernah dipilah. **Tidak pernah memuat foto**, hanya teks hasilnya.
class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.timestamp,
    required this.itemName,
    required this.category,
    this.material = WasteMaterial.none,
    this.source = HistorySource.photo,
  });

  final String id;

  /// Waktu pemilahan, selalu dalam UTC.
  final DateTime timestamp;
  final String itemName;
  final WasteCategory category;
  final WasteMaterial material;
  final HistorySource source;

  static final Random _random = Random();

  /// ID unik sederhana: waktu dalam mikrodetik ditambah angka acak.
  static String generateId(DateTime now) =>
      '${now.toUtc().microsecondsSinceEpoch.toRadixString(36)}-${_random.nextInt(1 << 31).toRadixString(36)}';

  Map<String, Object?> toJson() => {
        'id': id,
        'ts': timestamp.millisecondsSinceEpoch,
        'item_name': itemName,
        'category': category.value,
        'material': material.value,
        'source': source.value,
      };

  /// Mengurai satu entri dari penyimpanan. `null` jika rusak, sehingga satu entri
  /// yang buruk tidak menghilangkan seluruh riwayat.
  ///
  /// Entri `tidak_yakin` juga ditolak karena memang tidak pernah disimpan.
  static HistoryEntry? tryParse(Object? data) {
    if (data is! Map) return null;

    final id = data['id'];
    final ts = data['ts'];
    final name = data['item_name'];
    final category = WasteCategory.tryParse(data['category']);

    if (id is! String || id.isEmpty) return null;
    if (ts is! int) return null;
    if (name is! String || name.trim().isEmpty) return null;
    if (category == null || category == WasteCategory.tidakYakin) return null;

    return HistoryEntry(
      id: id,
      timestamp: DateTime.fromMillisecondsSinceEpoch(ts, isUtc: true),
      itemName: name.trim(),
      category: category,
      material: WasteMaterial.parseOrDefault(data['material']),
      source: HistorySource.parseOrDefault(data['source']),
    );
  }
}
