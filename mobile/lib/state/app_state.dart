import '../core/errors.dart';
import '../models/audit_result.dart';
import '../models/classification_result.dart';
import '../models/follow_up.dart';
import '../models/prepared_image.dart';

/// Layar yang sedang tampil di tab Beranda.
///
/// [clarify]: AI mengajukan satu pertanyaan lanjutan sebelum hasil final.
/// [auditSetup]: memilih jenis kantong dan foto untuk audit isi tong sampah.
/// [audit]: hasil audit (daftar benda).
enum AppView { home, loading, clarify, result, error, auditSetup, audit }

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
    this.audit,
    this.auditBin,
    this.isAudit = false,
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

  /// Hasil audit isi tong sampah. Hanya ada pada [AppView.audit].
  final AuditResult? audit;

  /// Jenis kantong yang dipilih pengguna untuk audit ini (`null` = tidak dipilih).
  final DeclaredBin? auditBin;

  /// Keadaan ini bagian dari alur audit (memuat, error, atau hasil). Dipakai agar
  /// "Coba Lagi" mengulang audit, bukan klasifikasi biasa.
  final bool isAudit;

  bool get isTextInput => text != null;

  /// Ada hasil sementara yang bisa ditampilkan lewat "Lewati" atau "Lihat hasil sementara".
  bool get hasProvisional => provisional != null;
}
