import '../core/errors.dart';
import '../models/classification_result.dart';
import '../models/follow_up.dart';
import '../models/prepared_image.dart';

/// Layar yang sedang tampil di tab Beranda.
///
/// [clarify]: AI mengajukan satu pertanyaan lanjutan sebelum hasil final.
enum AppView { home, loading, clarify, result, error }

/// Keadaan alur input → hasil. Satu keadaan hanya punya [image] **atau** [text], tidak keduanya.
class AppState {
  const AppState({
    required this.view,
    this.image,
    this.text,
    this.result,
    this.error,
    this.provisional,
    this.clarification,
  });

  const AppState.initial() : this(view: AppView.home);

  final AppView view;

  /// Foto yang sedang diproses (jalur foto).
  final PreparedImage? image;

  /// Teks yang sedang diproses (jalur teks).
  final String? text;

  /// Hasil **final**. Selalu tanpa pertanyaan lanjutan.
  final ClassificationResult? result;
  final ClassifyException? error;

  /// Hasil sementara dari putaran pertama yang memuat pertanyaan. Dipertahankan selama
  /// pertanyaan dijawab, sehingga pengguna selalu bisa melihatnya (tidak ada jalan buntu).
  final ClassificationResult? provisional;

  /// Jawaban yang sudah dipilih pengguna (putaran kedua). Disimpan agar "Coba Lagi"
  /// mengirim ulang permintaan yang sama.
  final Clarification? clarification;

  bool get isTextInput => text != null;

  /// Ada hasil sementara yang bisa ditampilkan lewat "Lewati" atau "Lihat hasil sementara".
  bool get hasProvisional => provisional != null;
}
