import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/history_entry.dart';
import 'package:pilahin/state/app_state.dart';
import 'package:pilahin/state/history_provider.dart';
import 'package:pilahin/state/providers.dart';

import '../helpers/fakes.dart';

void main() {
  test('keadaan awal: beranda, tanpa input', () {
    final c = makeContainer();
    addTearDown(c.dispose);
    final s = c.read(appControllerProvider);
    expect(s.view, AppView.home);
    expect(s.image, isNull);
    expect(s.text, isNull);
    expect(s.isTextInput, isFalse);
  });

  group('jalur foto', () {
    test('berhasil → hasil, dan tercatat di riwayat sebagai foto', () async {
      final repo = InMemoryHistoryRepository();
      final now = DateTime.utc(2026, 12, 13, 3);
      final c = makeContainer(
        api: FakeApiClient(
          onClassify: () async =>
              testResult(WasteCategory.anorganik, name: 'Botol plastik PET', material: WasteMaterial.pet),
        ),
        history: repo,
        now: now,
      );
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.result);
      expect(s.result?.category, WasteCategory.anorganik);
      expect(s.image, isNotNull);

      expect(repo.stored, hasLength(1));
      final e = repo.stored.single;
      expect(e.itemName, 'Botol plastik PET');
      expect(e.category, WasteCategory.anorganik);
      expect(e.material, WasteMaterial.pet);
      expect(e.source, HistorySource.photo);
      expect(e.timestamp, now);
      expect(e.id, isNotEmpty);
      expect(c.read(statsProvider).today, 1);
    });

    test('hasil tidak_yakin ditampilkan tetapi tidak dicatat', () async {
      final repo = InMemoryHistoryRepository();
      final c = makeContainer(
        api: FakeApiClient(onClassify: () async => testResult(WasteCategory.tidakYakin)),
        history: repo,
      );
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);

      expect(c.read(appControllerProvider).view, AppView.result);
      expect(repo.stored, isEmpty);
      expect(c.read(statsProvider).total, 0);
    });

    test('pengguna membatalkan pemilihan → tetap di beranda', () async {
      final api = FakeApiClient();
      final c = makeContainer(images: FakeImageService(() async => null), api: api);
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);

      expect(c.read(appControllerProvider).view, AppView.home);
      expect(api.classifyCalls, 0);
    });

    test('foto tidak valid → layar error, tanpa panggilan API dan tanpa riwayat', () async {
      final api = FakeApiClient();
      final repo = InMemoryHistoryRepository();
      final c = makeContainer(
        images: FakeImageService(() async {
          throw const ClassifyException(ErrorKind.invalidFile, 'File foto tidak sesuai', 'Format salah');
        }),
        api: api,
        history: repo,
      );
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.error);
      expect(s.error?.kind, ErrorKind.invalidFile);
      expect(s.error?.canRetry, isFalse);
      expect(s.image, isNull);
      expect(api.classifyCalls, 0);
      expect(repo.stored, isEmpty);
    });

    test('galat tak terduga saat memproses foto dipetakan ke invalidFile', () async {
      final c = makeContainer(images: FakeImageService(() async => throw StateError('boom')));
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);

      final s = c.read(appControllerProvider);
      expect(s.error?.kind, ErrorKind.invalidFile);
      expect(s.error?.detail, contains('boom'));
    });

    test('klasifikasi gagal → error dengan foto tersimpan; retry berhasil dan baru dicatat', () async {
      var fail = true;
      final api = FakeApiClient(onClassify: () async {
        if (fail) throw const ClassifyException(ErrorKind.serverError, 'Gagal', 'Server rusak');
        return testResult(WasteCategory.residu);
      });
      final repo = InMemoryHistoryRepository();
      final c = makeContainer(api: api, history: repo);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      await controller.pickImage(ImageSource.camera);
      var s = c.read(appControllerProvider);
      expect(s.view, AppView.error);
      expect(s.error?.canRetry, isTrue);
      expect(s.image, isNotNull, reason: 'foto dipertahankan untuk retry');
      expect(repo.stored, isEmpty, reason: 'kegagalan tidak dicatat');

      fail = false;
      await controller.retry();
      s = c.read(appControllerProvider);
      expect(s.view, AppView.result);
      expect(s.result?.category, WasteCategory.residu);
      expect(repo.stored, hasLength(1));
      expect(api.classifyCalls, 2);
    });

    test('exception non-ClassifyException dari API tetap menjadi layar error', () async {
      final c = makeContainer(api: FakeApiClient(onClassify: () async => throw StateError('aneh')));
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.error);
      expect(s.error?.kind, ErrorKind.serverError);
    });

    test('beberapa foto berturut-turut semuanya tercatat', () async {
      final repo = InMemoryHistoryRepository();
      final c = makeContainer(history: repo);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      for (var i = 0; i < 3; i++) {
        await controller.pickImage(ImageSource.gallery);
        controller.reset();
      }

      expect(repo.stored, hasLength(3));
      expect(c.read(statsProvider).total, 3);
    });

    test('gagal menyimpan riwayat tidak memengaruhi hasil yang tampil', () async {
      final repo = InMemoryHistoryRepository()..failSave = true;
      final c = makeContainer(history: repo);
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);

      expect(c.read(appControllerProvider).view, AppView.result);
      expect(c.read(appControllerProvider).error, isNull);
    });
  });

  group('jalur teks', () {
    test('berhasil → hasil tanpa foto, tercatat sebagai teks', () async {
      final repo = InMemoryHistoryRepository();
      final api = FakeApiClient(
        onClassifyText: (_) async => testResult(WasteCategory.anorganik, name: 'Kardus pizza bekas'),
      );
      final c = makeContainer(api: api, history: repo);
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).classifyText('kardus pizza bekas');

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.result);
      expect(s.image, isNull);
      expect(s.text, 'kardus pizza bekas');
      expect(s.isTextInput, isTrue);
      expect(api.classifyCalls, 0, reason: 'jalur foto tidak dipakai');
      expect(api.textCalls, ['kardus pizza bekas']);
      expect(repo.stored.single.source, HistorySource.text);
      expect(repo.stored.single.itemName, 'Kardus pizza bekas');
    });

    test('teks dirapikan sebelum dikirim', () async {
      final api = FakeApiClient();
      final c = makeContainer(api: api);
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).classifyText('  kardus   pizza\n\tbekas  ');

      expect(api.textCalls, ['kardus pizza bekas']);
    });

    test('kurang dari 2 karakter diabaikan: tidak ada panggilan, tetap di beranda', () async {
      final api = FakeApiClient();
      final c = makeContainer(api: api);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      for (final text in ['', ' ', 'a', '  a  ', '\n\n']) {
        await controller.classifyText(text);
      }

      expect(api.textCalls, isEmpty);
      expect(c.read(appControllerProvider).view, AppView.home);
    });

    test('tepat 2 dan tepat 200 karakter dikirim', () async {
      final api = FakeApiClient();
      final c = makeContainer(api: api);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      await controller.classifyText('ab');
      controller.reset();
      await controller.classifyText('a' * 200);

      expect(api.textCalls.length, 2);
    });

    test('lebih dari 200 karakter → error invalidFile tanpa panggilan API', () async {
      final api = FakeApiClient();
      final c = makeContainer(api: api);
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).classifyText('a' * 201);

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.error);
      expect(s.error?.kind, ErrorKind.invalidFile);
      expect(s.error?.canRetry, isFalse);
      expect(api.textCalls, isEmpty);
    });

    test('gagal → error dengan teks tersimpan; retry memakai teks yang sama', () async {
      var fail = true;
      final api = FakeApiClient(onClassifyText: (_) async {
        if (fail) throw const ClassifyException(ErrorKind.timeout, 'Habis', 'Lambat');
        return testResult(WasteCategory.organik, name: 'Kulit pisang');
      });
      final repo = InMemoryHistoryRepository();
      final c = makeContainer(api: api, history: repo);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      await controller.classifyText('kulit pisang');
      var s = c.read(appControllerProvider);
      expect(s.view, AppView.error);
      expect(s.isTextInput, isTrue, reason: 'layar error perlu tahu ini input teks');
      expect(s.text, 'kulit pisang');
      expect(repo.stored, isEmpty);

      fail = false;
      await controller.retry();
      s = c.read(appControllerProvider);
      expect(s.view, AppView.result);
      expect(api.textCalls, ['kulit pisang', 'kulit pisang']);
      expect(repo.stored.single.itemName, 'Kulit pisang');
    });

    test('hasil tidak_yakin dari teks tidak dicatat', () async {
      final repo = InMemoryHistoryRepository();
      final c = makeContainer(
        api: FakeApiClient(onClassifyText: (_) async => testResult(WasteCategory.tidakYakin)),
        history: repo,
      );
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).classifyText('plastik');

      expect(c.read(appControllerProvider).view, AppView.result);
      expect(repo.stored, isEmpty);
    });

    test('permintaan kedua saat masih memuat diabaikan', () async {
      final gate = Completer<ClassificationResult>();
      final api = FakeApiClient(onClassifyText: (_) => gate.future);
      final c = makeContainer(api: api);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      final first = controller.classifyText('pertama');
      await Future<void>.delayed(Duration.zero);
      expect(c.read(appControllerProvider).view, AppView.loading);

      await controller.classifyText('kedua');
      expect(api.textCalls, ['pertama']);

      gate.complete(testResult(WasteCategory.organik));
      await first;
      expect(c.read(appControllerProvider).view, AppView.result);
    });

    test('setelah teks, foto menghapus teks dari keadaan (dan sebaliknya)', () async {
      final c = makeContainer();
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      await controller.classifyText('kardus');
      expect(c.read(appControllerProvider).text, 'kardus');
      controller.reset();
      await controller.pickImage(ImageSource.gallery);

      final s = c.read(appControllerProvider);
      expect(s.text, isNull);
      expect(s.image, isNotNull);
      expect(s.isTextInput, isFalse);
    });
  });

  group('umum', () {
    test('retry tanpa input kembali ke beranda', () async {
      final c = makeContainer(images: FakeImageService(() async => null));
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).retry();
      expect(c.read(appControllerProvider).view, AppView.home);
    });

    test('reset dari hasil kembali ke beranda; riwayat tetap ada', () async {
      final repo = InMemoryHistoryRepository();
      final c = makeContainer(history: repo);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);
      await controller.pickImage(ImageSource.gallery);

      controller.reset();

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.home);
      expect(s.image, isNull);
      expect(s.result, isNull);
      expect(repo.stored, hasLength(1));
    });

    test('counter beranda berasal dari riwayat dan bertahan walau app dibuat ulang', () async {
      final repo = InMemoryHistoryRepository();
      final now = DateTime.utc(2026, 12, 13, 3);

      final first = makeContainer(history: repo, now: now);
      await first.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);
      expect(first.read(statsProvider).today, 1);
      first.dispose();

      // Simulasi app ditutup lalu dibuka lagi: container baru, penyimpanan yang sama.
      final second = makeContainer(history: repo, now: now);
      addTearDown(second.dispose);
      await second.read(historyProvider.future);
      expect(second.read(statsProvider).today, 1);
      expect(second.read(statsProvider).total, 1);
    });
  });
}
