import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/config.dart';
import '../core/errors.dart';
import '../models/audit_result.dart';
import '../models/classification_result.dart';
import '../models/enums.dart';
import '../models/follow_up.dart';
import '../models/history_entry.dart';
import '../models/material_price.dart';
import '../models/prepared_image.dart';
import 'action_providers.dart';
import 'app_state.dart';
import 'history_provider.dart';
import 'price_providers.dart';
import 'providers.dart';

/// Mengatur alur: input (foto atau teks) → klasifikasi → hasil atau error.
///
/// Untuk foto, AI boleh mengajukan **satu** pertanyaan lanjutan. Alurnya:
/// hasil sementara dengan pertanyaan → layar klarifikasi → (jawab → hasil final) atau
/// (lewati → hasil sementara sebagai final). Tidak pernah ada putaran kedua, dan hasil
/// baru dicatat ke riwayat saat sudah final. Jalur teks tidak memakai klarifikasi.
///
/// Setiap hasil final yang bukan `tidak_yakin` dicatat ke riwayat.
///
/// Mode audit (satu foto berisi banyak benda) punya alur sendiri: pilih jenis kantong →
/// foto → hasil berupa daftar benda. Tanpa pertanyaan lanjutan; tiap benda dicatat ke riwayat
/// sebagai entri terpisah dengan sumber `audit`.
class AppController extends Notifier<AppState> {
  @override
  AppState build() => const AppState.initial();

  /// Membuka kamera atau galeri lalu langsung memproses foto yang dipilih.
  Future<void> pickImage(ImageSource source) async {
    if (state.view == AppView.loading) return;

    PreparedImage? prepared;
    try {
      prepared = await ref.read(imageServiceProvider).pickAndPrepare(
        source,
        onPicked: () => state = const AppState(view: AppView.loading),
      );
    } on ClassifyException catch (e) {
      _fail(e);
      return;
    } catch (e) {
      _fail(
        ClassifyException(
          ErrorKind.invalidFile,
          'Gagal memproses foto',
          'Foto tidak dapat diproses. Pastikan file berupa gambar JPG, PNG, atau WebP.',
          detail: '$e',
        ),
      );
      return;
    }

    if (prepared == null) {
      // Pengguna membatalkan pemilihan. Kembali ke keadaan sebelumnya.
      if (state.view == AppView.loading) _toHome();
      return;
    }

    await _run(image: prepared);
  }

  /// Mengklasifikasi benda dari teks. Teks dirapikan lebih dulu; kurang dari
  /// [AppConfig.minTextLength] karakter diabaikan (tombol kirim di UI sudah nonaktif).
  Future<void> classifyText(String raw) async {
    if (state.view == AppView.loading) return;

    final text = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.length < AppConfig.minTextLength) return;

    if (text.length > AppConfig.maxTextLength) {
      _fail(
        const ClassifyException(
          ErrorKind.invalidFile,
          'Teks tidak valid',
          'Teks terlalu panjang. Maksimal ${AppConfig.maxTextLength} karakter.',
        ),
        text: text,
      );
      return;
    }

    await _run(text: text);
  }

  /// Membuka layar persiapan audit isi tong sampah. Diabaikan saat sedang memuat.
  void openAuditSetup() {
    if (state.view == AppView.loading) return;
    state = const AppState(view: AppView.auditSetup);
  }

  /// Membuka kamera atau galeri lalu mengaudit foto yang dipilih. [bin] opsional: tanpa itu
  /// atau dengan [DeclaredBin.lainnya] tidak ada benda yang ditandai salah tempat.
  Future<void> pickAuditImage(ImageSource source, {DeclaredBin? bin}) async {
    if (state.view == AppView.loading) return;

    PreparedImage? prepared;
    try {
      prepared = await ref.read(imageServiceProvider).pickAndPrepare(
        source,
        onPicked: () => state = AppState(view: AppView.loading, isAudit: true, auditBin: bin),
      );
    } on ClassifyException catch (e) {
      _fail(e, isAudit: true, auditBin: bin);
      return;
    } catch (e) {
      _fail(
        ClassifyException(
          ErrorKind.invalidFile,
          'Gagal memproses foto',
          'Foto tidak dapat diproses. Pastikan file berupa gambar JPG, PNG, atau WebP.',
          detail: '$e',
        ),
        isAudit: true,
        auditBin: bin,
      );
      return;
    }

    // Dibatalkan: onPicked belum dipanggil, jadi keadaan masih layar persiapan dan pilihan
    // kantong tidak hilang.
    if (prepared == null) return;

    await _runAudit(image: prepared, bin: bin);
  }

  /// Mengulang klasifikasi untuk input yang sama (foto atau teks), tanpa memasukkan ulang.
  /// Jika sebelumnya sudah menjawab pertanyaan, jawaban yang sama ikut dikirim ulang.
  /// Pada alur audit, yang diulang adalah audit dengan jenis kantong yang sama.
  Future<void> retry() async {
    final image = state.image;
    final text = state.text;
    if (state.isAudit) {
      if (image != null) {
        await _runAudit(image: image, bin: state.auditBin);
      } else {
        openAuditSetup();
      }
    } else if (image != null) {
      await _run(
        image: image,
        clarification: state.clarification,
        provisional: state.provisional,
      );
    } else if (text != null) {
      await _run(text: text);
    } else {
      reset();
    }
  }

  /// Menjawab pertanyaan lanjutan dengan salah satu pilihan. Hanya berlaku di layar
  /// klarifikasi; panggilan lain (mis. ketukan ganda saat memuat) diabaikan.
  Future<void> answerClarification(String answer) async {
    final image = state.image;
    final provisional = state.provisional;
    final followUp = provisional?.followUp;
    if (state.view != AppView.clarify || image == null || provisional == null || followUp == null) {
      return;
    }

    final cleaned = answer.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty) return;

    await _run(
      image: image,
      clarification: Clarification(question: followUp.question, answer: cleaned),
      provisional: provisional,
    );
  }

  /// Menampilkan hasil sementara sebagai hasil final, tanpa menjawab pertanyaan.
  /// Berlaku dari layar klarifikasi maupun dari layar error setelah jawaban gagal dikirim.
  Future<void> showProvisional() async {
    final provisional = state.provisional;
    if (provisional == null) return;
    if (state.view != AppView.clarify && state.view != AppView.error) return;

    final finalResult = provisional.withoutFollowUp();
    state = AppState(view: AppView.result, image: state.image, result: finalResult);
    _haptic();
    await _record(finalResult, HistorySource.photo);
  }

  /// Kembali ke beranda. Diabaikan saat sedang memuat.
  void reset() {
    if (state.view == AppView.loading) return;
    _toHome();
  }

  Future<void> _run({
    PreparedImage? image,
    String? text,
    Clarification? clarification,
    ClassificationResult? provisional,
  }) async {
    assert((image == null) != (text == null), 'Isi tepat satu dari image atau text.');

    // Jika harga gagal dimuat sebelumnya (mis. sempat offline), coba lagi sekarang
    // supaya kartu nilai tersedia saat hasil tampil.
    if (ref.read(pricesProvider) is AsyncError<PriceTable>) {
      ref.invalidate(pricesProvider);
    }
    state = AppState(
      view: AppView.loading,
      image: image,
      text: text,
      clarification: clarification,
      provisional: provisional,
    );

    try {
      final api = ref.read(apiClientProvider);
      final ClassificationResult result = image != null
          ? await api.classify(image, clarification: clarification)
          : await api.classifyText(text!);

      // Satu pertanyaan saja: hanya putaran pertama dari jalur foto yang boleh bertanya.
      final mayAsk = image != null && clarification == null;
      if (mayAsk && result.followUp != null) {
        state = AppState(view: AppView.clarify, image: image, provisional: result);
        return;
      }

      final finalResult = result.withoutFollowUp();
      state = AppState(view: AppView.result, image: image, text: text, result: finalResult);
      _haptic();
      await _record(finalResult, image != null ? HistorySource.photo : HistorySource.text);
    } on ClassifyException catch (e) {
      _fail(e, image: image, text: text, clarification: clarification, provisional: provisional);
    } catch (e) {
      _fail(
        ClassifyException(
          ErrorKind.serverError,
          'Gagal menganalisis ${image != null ? 'foto' : 'teks'}',
          'Terjadi kendala saat memproses inputmu. Silakan coba lagi.',
          detail: '$e',
        ),
        image: image,
        text: text,
        clarification: clarification,
        provisional: provisional,
      );
    }
  }

  /// Getaran halus saat hasil muncul. Tidak menunggu dan tidak pernah memengaruhi alur.
  void _haptic() {
    try {
      unawaited(ref.read(hapticProvider)().catchError((Object _) {}));
    } catch (_) {
      // Getaran tidak pernah boleh menggagalkan hasil.
    }
  }

  Future<void> _runAudit({required PreparedImage image, DeclaredBin? bin}) async {
    state = AppState(view: AppView.loading, image: image, isAudit: true, auditBin: bin);

    try {
      final result = await ref.read(apiClientProvider).audit(image, declaredBin: bin);
      state = AppState(
        view: AppView.audit,
        image: image,
        audit: result,
        auditBin: bin,
        isAudit: true,
      );
      _haptic();
      await _recordAudit(result);
    } on ClassifyException catch (e) {
      _fail(e, image: image, isAudit: true, auditBin: bin);
    } catch (e) {
      _fail(
        ClassifyException(
          ErrorKind.serverError,
          'Gagal memeriksa isi kantong',
          'Terjadi kendala saat memproses fotomu. Silakan coba lagi.',
          detail: '$e',
        ),
        image: image,
        isAudit: true,
        auditBin: bin,
      );
    }
  }

  /// Mencatat tiap benda audit sebagai entri terpisah (sumber `audit`), dengan satu kali simpan.
  /// Kegagalan mencatat tidak boleh memengaruhi hasil yang sudah tampil.
  Future<void> _recordAudit(AuditResult result) async {
    if (result.items.isEmpty) return;
    try {
      final now = ref.read(clockProvider)();
      await ref.read(historyProvider.notifier).addAll([
        for (final item in result.items)
          HistoryEntry(
            id: HistoryEntry.generateId(now),
            timestamp: now.toUtc(),
            itemName: item.itemName,
            category: item.category,
            material: item.material,
            source: HistorySource.audit,
          ),
      ]);
    } catch (e) {
      debugPrint('[PilahIn] Gagal mencatat riwayat audit: $e');
    }
  }

  /// Mencatat hasil ke riwayat. Hasil `tidak_yakin` tidak dicatat. Kegagalan mencatat
  /// tidak boleh memengaruhi hasil yang sudah tampil.
  Future<void> _record(ClassificationResult result, HistorySource source) async {
    if (result.category == WasteCategory.tidakYakin) return;
    try {
      final now = ref.read(clockProvider)();
      await ref.read(historyProvider.notifier).add(
            HistoryEntry(
              id: HistoryEntry.generateId(now),
              timestamp: now.toUtc(),
              itemName: result.itemName,
              category: result.category,
              material: result.material,
              source: source,
            ),
          );
    } catch (e) {
      debugPrint('[PilahIn] Gagal mencatat riwayat: $e');
    }
  }

  void _fail(
    ClassifyException error, {
    PreparedImage? image,
    String? text,
    Clarification? clarification,
    ClassificationResult? provisional,
    bool isAudit = false,
    DeclaredBin? auditBin,
  }) {
    state = AppState(
      view: AppView.error,
      image: image,
      text: text,
      error: error,
      clarification: clarification,
      provisional: provisional,
      isAudit: isAudit,
      auditBin: auditBin,
    );
  }

  void _toHome() {
    state = const AppState(view: AppView.home);
  }
}
