import '../models/enums.dart';

/// Kegagalan yang bisa ditampilkan langsung ke pengguna.
///
/// Dipakai sebagai exception di service dan sebagai data di state layar error.
class ClassifyException implements Exception {
  const ClassifyException(
    this.kind,
    this.title,
    this.message, {
    this.detail,
  });

  final ErrorKind kind;
  final String title;
  final String message;
  final String? detail;

  /// Input yang sama (foto atau teks) boleh dicoba ulang, kecuali jika inputnya sendiri yang bermasalah.
  bool get canRetry => kind != ErrorKind.invalidFile && kind != ErrorKind.quotaExceeded;

  /// Kegagalan sementara yang layak dicoba otomatis satu kali lagi.
  bool get isTransient =>
      kind == ErrorKind.timeout ||
      kind == ErrorKind.invalidResponse ||
      kind == ErrorKind.serverError;

  @override
  String toString() => 'ClassifyException($kind, $title: $message)';
}
