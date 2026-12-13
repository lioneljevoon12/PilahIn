import '../core/errors.dart';
import '../models/classification_result.dart';
import '../models/prepared_image.dart';

enum AppView { home, loading, result, error }

/// Keadaan seluruh alur foto → hasil.
class AppState {
  const AppState({
    required this.view,
    this.image,
    this.result,
    this.error,
    this.sortedCount = 0,
  });

  const AppState.initial() : this(view: AppView.home);

  final AppView view;
  final PreparedImage? image;
  final ClassificationResult? result;
  final ClassifyException? error;

  /// Jumlah sampah yang sudah dipilah selama app terbuka (belum disimpan permanen).
  final int sortedCount;
}
