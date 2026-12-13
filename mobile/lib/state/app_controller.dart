import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/errors.dart';
import '../models/classification_result.dart';
import '../models/enums.dart';
import '../models/prepared_image.dart';
import 'app_state.dart';
import 'providers.dart';

/// Mengatur alur: pilih foto → kompres → klasifikasi → hasil atau error.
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
        onPicked: () => state = AppState(
          view: AppView.loading,
          sortedCount: state.sortedCount,
        ),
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

    await _classify(prepared);
  }

  /// Mengulang klasifikasi untuk foto yang sama (tanpa memilih ulang).
  Future<void> retryCurrentImage() async {
    final image = state.image;
    if (image == null) {
      reset();
      return;
    }
    await _classify(image);
  }

  /// Kembali ke beranda. Diabaikan saat sedang memuat.
  void reset() {
    if (state.view == AppView.loading) return;
    _toHome();
  }

  Future<void> _classify(PreparedImage image) async {
    state = AppState(
      view: AppView.loading,
      image: image,
      sortedCount: state.sortedCount,
    );

    try {
      final ClassificationResult result =
          await ref.read(apiClientProvider).classify(image);
      final counted = result.category != WasteCategory.tidakYakin;
      state = AppState(
        view: AppView.result,
        image: image,
        result: result,
        sortedCount: state.sortedCount + (counted ? 1 : 0),
      );
    } on ClassifyException catch (e) {
      _fail(e, image: image);
    } catch (e) {
      _fail(
        ClassifyException(
          ErrorKind.serverError,
          'Gagal menganalisis foto',
          'Terjadi kendala saat memproses fotomu. Silakan coba lagi.',
          detail: '$e',
        ),
        image: image,
      );
    }
  }

  void _fail(ClassifyException error, {PreparedImage? image}) {
    state = AppState(
      view: AppView.error,
      image: image,
      error: error,
      sortedCount: state.sortedCount,
    );
  }

  void _toHome() {
    state = AppState(sortedCount: state.sortedCount, view: AppView.home);
  }
}
