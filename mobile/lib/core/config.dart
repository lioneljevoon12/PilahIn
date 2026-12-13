/// Konfigurasi dan konstanta aplikasi.
///
/// Klien hanya mengenal alamat backend. Tidak ada kunci Gemini di sini maupun di
/// bagian mana pun dari app: semua pemanggilan AI dilakukan oleh server.
abstract final class AppConfig {
  /// Alamat backend PilahIn. Ubah lewat `--dart-define=API_BASE_URL=...`.
  ///
  /// Bawaan `10.0.2.2` adalah alamat `localhost` milik PC dari dalam emulator Android.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080',
  );

  static const int maxFileBytes = 10 * 1024 * 1024; // 10 MB
  static const int maxImageDimension = 1024; // sisi terpanjang, piksel
  static const int jpegQuality = 80;

  static const Duration requestTimeout = Duration(seconds: 20);
  static const int maxRetries = 1;
  static const Duration retryDelay = Duration(milliseconds: 600);

  static const List<String> allowedMimeTypes = [
    'image/jpeg',
    'image/jpg',
    'image/png',
    'image/webp',
  ];
  static const List<String> allowedExtensions = ['.jpg', '.jpeg', '.png', '.webp'];

  static const int minTextLength = 2;
  static const int maxTextLength = 200;

  static const List<String> loadingMessages = [
    'Mengenali benda...',
    'Menyiapkan cara membuang...',
  ];

  static const List<String> auditLoadingMessages = [
    'Memeriksa isi kantong...',
    'Mengelompokkan benda...',
  ];
}
