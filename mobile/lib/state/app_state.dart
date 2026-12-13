import '../core/errors.dart';
import '../models/classification_result.dart';
import '../models/prepared_image.dart';

enum AppView { home, loading, result, error }

/// Keadaan alur input → hasil. Satu keadaan hanya punya [image] **atau** [text], tidak keduanya.
class AppState {
  const AppState({
    required this.view,
    this.image,
    this.text,
    this.result,
    this.error,
  });

  const AppState.initial() : this(view: AppView.home);

  final AppView view;

  /// Foto yang sedang diproses (jalur foto).
  final PreparedImage? image;

  /// Teks yang sedang diproses (jalur teks).
  final String? text;

  final ClassificationResult? result;
  final ClassifyException? error;

  bool get isTextInput => text != null;
}
