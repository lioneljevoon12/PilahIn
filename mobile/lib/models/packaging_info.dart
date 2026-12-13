/// Info kemasan hasil pembacaan label: kode daur ulang dan apakah kemasannya multilayer.
class PackagingInfo {
  const PackagingInfo({
    this.resinCode,
    this.isMultilayer = false,
    this.note = '',
  });

  static const int maxNoteLength = 120;
  static const int maxResinCodeLength = 40;

  static final RegExp _emptyResinCode = RegExp(
    r'^(null|none|n/a|-|tidak\s+(terlihat|ada|diketahui))$',
    caseSensitive: false,
  );

  /// Kode yang benar-benar terlihat di foto, mis. "1 (PET)". `null` jika tidak terlihat.
  final String? resinCode;

  /// Sachet, kemasan multilayer, atau berlapis aluminium foil (sulit didaur ulang).
  final bool isMultilayer;

  /// Penjelasan singkat dari model. Boleh kosong.
  final String note;

  /// Mengurai JSON dari server dengan toleran. Mengembalikan `null` jika bukan objek
  /// atau tidak ada isi yang berarti, sehingga kartunya tidak ditampilkan.
  static PackagingInfo? tryParse(Object? data) {
    if (data is! Map) return null;

    String? resinCode;
    final rawCode = data['resin_code'];
    if (rawCode is String) {
      final trimmed = rawCode.trim();
      if (trimmed.isNotEmpty && !_emptyResinCode.hasMatch(trimmed)) {
        resinCode = _truncate(trimmed, maxResinCodeLength);
      }
    }

    final isMultilayer = data['is_multilayer'] == true;
    final rawNote = data['note'];
    final note = rawNote is String ? _truncate(rawNote, maxNoteLength) : '';

    if (resinCode == null && !isMultilayer && note.isEmpty) return null;

    return PackagingInfo(resinCode: resinCode, isMultilayer: isMultilayer, note: note);
  }

  static String _truncate(String text, int max) {
    final trimmed = text.trim();
    return trimmed.length > max ? trimmed.substring(0, max).trim() : trimmed;
  }
}
