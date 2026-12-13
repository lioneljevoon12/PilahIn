import 'dart:typed_data';

/// Foto yang sudah divalidasi dan dikompres, siap dikirim ke server.
///
/// Hanya hidup di memori. Tidak pernah ditulis ke penyimpanan.
class PreparedImage {
  const PreparedImage({
    required this.base64,
    required this.mimeType,
    required this.previewBytes,
  });

  /// Isi foto (JPEG terkompres) dalam base64 tanpa awalan `data:`.
  final String base64;
  final String mimeType;

  /// Foto yang sama dalam bentuk byte, untuk pratinjau di layar.
  final Uint8List previewBytes;
}
