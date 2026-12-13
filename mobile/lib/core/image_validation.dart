import 'config.dart';
import 'errors.dart';
import '../models/enums.dart';

/// Memeriksa berkas foto sebelum diproses. Aturannya sama dengan versi web:
/// lolos jika MIME **atau** ekstensinya dikenal, lalu ukuran 1 byte sampai 10 MB.
///
/// Melempar [ClassifyException] bertipe `invalidFile` jika tidak memenuhi syarat.
void validateImageFile({
  required String name,
  required int sizeBytes,
  String? mimeType,
}) {
  final mimeLower = (mimeType ?? '').toLowerCase();
  final nameLower = name.toLowerCase();

  final hasValidMime = AppConfig.allowedMimeTypes.contains(mimeLower);
  final hasValidExt = AppConfig.allowedExtensions.any(nameLower.endsWith);

  if (!hasValidMime && !hasValidExt) {
    throw const ClassifyException(
      ErrorKind.invalidFile,
      'File foto tidak sesuai',
      'Format file tidak didukung. Pilih foto berformat JPG, PNG, atau WebP.',
    );
  }

  if (sizeBytes <= 0) {
    throw const ClassifyException(
      ErrorKind.invalidFile,
      'File foto tidak sesuai',
      'File foto kosong atau rusak. Silakan pilih foto lain.',
    );
  }

  if (sizeBytes > AppConfig.maxFileBytes) {
    throw const ClassifyException(
      ErrorKind.invalidFile,
      'File foto tidak sesuai',
      'Ukuran foto terlalu besar. Maksimal ukuran file adalah 10 MB.',
    );
  }
}

/// Apakah foto ini berformat yang bisa punya latar transparan (PNG atau WebP).
bool mayHaveTransparency({required String name, String? mimeType}) {
  final mimeLower = (mimeType ?? '').toLowerCase();
  final nameLower = name.toLowerCase();
  return mimeLower == 'image/png' ||
      mimeLower == 'image/webp' ||
      nameLower.endsWith('.png') ||
      nameLower.endsWith('.webp');
}
