import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/config.dart';
import '../core/errors.dart';
import '../models/classification_result.dart';
import '../models/enums.dart';
import '../models/history_entry.dart';
import '../models/prepared_image.dart';
import 'app_state.dart';
import 'history_provider.dart';
import 'providers.dart';

/// Mengatur alur: input (foto atau teks) → klasifikasi → hasil atau error.
///
/// Setiap hasil yang bukan `tidak_yakin` dicatat ke riwayat.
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

  /// Mengulang klasifikasi untuk input yang sama (foto atau teks), tanpa memasukkan ulang.
  Future<void> retry() async {
    final image = state.image;
    final text = state.text;
    if (image != null) {
      await _run(image: image);
    } else if (text != null) {
      await _run(text: text);
    } else {
      reset();
    }
  }

  /// Kembali ke beranda. Diabaikan saat sedang memuat.
  void reset() {
    if (state.view == AppView.loading) return;
    _toHome();
  }

  Future<void> _run({PreparedImage? image, String? text}) async {
    assert((image == null) != (text == null), 'Isi tepat satu dari image atau text.');
    state = AppState(view: AppView.loading, image: image, text: text);

    try {
      final api = ref.read(apiClientProvider);
      final ClassificationResult result =
          image != null ? await api.classify(image) : await api.classifyText(text!);

      state = AppState(view: AppView.result, image: image, text: text, result: result);
      await _record(result, image != null ? HistorySource.photo : HistorySource.text);
    } on ClassifyException catch (e) {
      _fail(e, image: image, text: text);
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
      );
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

  void _fail(ClassifyException error, {PreparedImage? image, String? text}) {
    state = AppState(view: AppView.error, image: image, text: text, error: error);
  }

  void _toHome() {
    state = const AppState(view: AppView.home);
  }
}
