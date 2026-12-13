import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/prepared_image.dart';
import 'package:pilahin/services/api_client.dart';
import 'package:pilahin/services/image_service.dart';
import 'package:pilahin/state/app_state.dart';
import 'package:pilahin/state/providers.dart';

final _prepared = PreparedImage(
  base64: 'QUJD',
  mimeType: 'image/jpeg',
  previewBytes: Uint8List.fromList([1, 2, 3]),
);

ClassificationResult _result(WasteCategory category) => ClassificationResult(
      itemName: 'Benda',
      category: category,
      confidence: ConfidenceLevel.tinggi,
      disposalSteps: const ['Langkah'],
      recycleTips: const [],
      impactFact: 'Fakta',
    );

class _FakeImageService extends ImageService {
  _FakeImageService(this.onPick);

  final Future<PreparedImage?> Function() onPick;
  int pickCalls = 0;

  @override
  Future<PreparedImage?> pickAndPrepare(
    ImageSource source, {
    void Function()? onPicked,
  }) async {
    pickCalls++;
    final result = await onPick();
    if (result != null) onPicked?.call();
    return result;
  }
}

class _FakeApiClient extends ApiClient {
  _FakeApiClient(this.onClassify)
      : super(dio: Dio(), isOnline: () async => true);

  final Future<ClassificationResult> Function() onClassify;
  int classifyCalls = 0;

  @override
  Future<ClassificationResult> classify(PreparedImage image) {
    classifyCalls++;
    return onClassify();
  }
}

ProviderContainer _container({
  required _FakeImageService images,
  required _FakeApiClient api,
}) {
  final container = ProviderContainer(
    overrides: [
      imageServiceProvider.overrideWithValue(images),
      apiClientProvider.overrideWithValue(api),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('keadaan awal: beranda, hitungan 0', () {
    final c = _container(
      images: _FakeImageService(() async => null),
      api: _FakeApiClient(() async => _result(WasteCategory.organik)),
    );
    final s = c.read(appControllerProvider);
    expect(s.view, AppView.home);
    expect(s.sortedCount, 0);
  });

  test('foto berhasil diklasifikasi → hasil dan hitungan bertambah', () async {
    final c = _container(
      images: _FakeImageService(() async => _prepared),
      api: _FakeApiClient(() async => _result(WasteCategory.anorganik)),
    );
    await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);
    final s = c.read(appControllerProvider);
    expect(s.view, AppView.result);
    expect(s.result?.category, WasteCategory.anorganik);
    expect(s.image, isNotNull);
    expect(s.sortedCount, 1);
  });

  test('hasil tidak_yakin tidak menambah hitungan', () async {
    final c = _container(
      images: _FakeImageService(() async => _prepared),
      api: _FakeApiClient(() async => _result(WasteCategory.tidakYakin)),
    );
    await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);
    final s = c.read(appControllerProvider);
    expect(s.view, AppView.result);
    expect(s.sortedCount, 0);
  });

  test('pengguna membatalkan pemilihan → tetap di beranda', () async {
    final api = _FakeApiClient(() async => _result(WasteCategory.organik));
    final c = _container(images: _FakeImageService(() async => null), api: api);
    await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);
    expect(c.read(appControllerProvider).view, AppView.home);
    expect(api.classifyCalls, 0);
  });

  test('foto tidak valid → layar error tanpa foto dan tanpa panggilan API', () async {
    final api = _FakeApiClient(() async => _result(WasteCategory.organik));
    final c = _container(
      images: _FakeImageService(() async {
        throw const ClassifyException(ErrorKind.invalidFile, 'File foto tidak sesuai', 'Format salah');
      }),
      api: api,
    );
    await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);
    final s = c.read(appControllerProvider);
    expect(s.view, AppView.error);
    expect(s.error?.kind, ErrorKind.invalidFile);
    expect(s.error?.canRetryCurrentImage, isFalse);
    expect(s.image, isNull);
    expect(api.classifyCalls, 0);
  });

  test('galat tak terduga saat memproses foto dipetakan ke invalidFile', () async {
    final c = _container(
      images: _FakeImageService(() async => throw StateError('boom')),
      api: _FakeApiClient(() async => _result(WasteCategory.organik)),
    );
    await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);
    final s = c.read(appControllerProvider);
    expect(s.view, AppView.error);
    expect(s.error?.kind, ErrorKind.invalidFile);
    expect(s.error?.detail, contains('boom'));
  });

  test('klasifikasi gagal → error dengan foto tersimpan, lalu retry berhasil', () async {
    var fail = true;
    final api = _FakeApiClient(() async {
      if (fail) {
        throw const ClassifyException(ErrorKind.serverError, 'Gagal', 'Server rusak');
      }
      return _result(WasteCategory.residu);
    });
    final c = _container(images: _FakeImageService(() async => _prepared), api: api);
    final controller = c.read(appControllerProvider.notifier);

    await controller.pickImage(ImageSource.camera);
    var s = c.read(appControllerProvider);
    expect(s.view, AppView.error);
    expect(s.error?.canRetryCurrentImage, isTrue);
    expect(s.image, isNotNull, reason: 'foto dipertahankan untuk retry');
    expect(s.sortedCount, 0);

    fail = false;
    await controller.retryCurrentImage();
    s = c.read(appControllerProvider);
    expect(s.view, AppView.result);
    expect(s.result?.category, WasteCategory.residu);
    expect(s.sortedCount, 1);
    expect(api.classifyCalls, 2);
  });

  test('exception non-ClassifyException dari API tetap menjadi layar error', () async {
    final c = _container(
      images: _FakeImageService(() async => _prepared),
      api: _FakeApiClient(() async => throw StateError('aneh')),
    );
    await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);
    final s = c.read(appControllerProvider);
    expect(s.view, AppView.error);
    expect(s.error?.kind, ErrorKind.serverError);
  });

  test('retry tanpa foto kembali ke beranda', () async {
    final c = _container(
      images: _FakeImageService(() async => null),
      api: _FakeApiClient(() async => _result(WasteCategory.organik)),
    );
    await c.read(appControllerProvider.notifier).retryCurrentImage();
    expect(c.read(appControllerProvider).view, AppView.home);
  });

  test('reset dari hasil kembali ke beranda dan hitungan dipertahankan', () async {
    final c = _container(
      images: _FakeImageService(() async => _prepared),
      api: _FakeApiClient(() async => _result(WasteCategory.organik)),
    );
    final controller = c.read(appControllerProvider.notifier);
    await controller.pickImage(ImageSource.gallery);
    controller.reset();
    final s = c.read(appControllerProvider);
    expect(s.view, AppView.home);
    expect(s.image, isNull);
    expect(s.result, isNull);
    expect(s.sortedCount, 1);
  });

  test('beberapa foto berturut-turut menambah hitungan', () async {
    final c = _container(
      images: _FakeImageService(() async => _prepared),
      api: _FakeApiClient(() async => _result(WasteCategory.organik)),
    );
    final controller = c.read(appControllerProvider.notifier);
    for (var i = 0; i < 3; i++) {
      await controller.pickImage(ImageSource.gallery);
      controller.reset();
    }
    expect(c.read(appControllerProvider).sortedCount, 3);
  });
}
