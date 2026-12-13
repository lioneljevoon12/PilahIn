import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/models/audit_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/history_entry.dart';
import 'package:pilahin/state/app_state.dart';
import 'package:pilahin/state/history_provider.dart';
import 'package:pilahin/state/providers.dart';

import '../helpers/fakes.dart';

void main() {
  group('persiapan audit', () {
    test('openAuditSetup dari beranda membuka layar persiapan', () {
      final c = makeContainer();
      addTearDown(c.dispose);
      c.read(appControllerProvider.notifier).openAuditSetup();
      expect(c.read(appControllerProvider).view, AppView.auditSetup);
    });

    test('reset dari persiapan kembali ke beranda', () {
      final c = makeContainer();
      addTearDown(c.dispose);
      final n = c.read(appControllerProvider.notifier)..openAuditSetup();
      n.reset();
      expect(c.read(appControllerProvider).view, AppView.home);
    });

    test('openAuditSetup diabaikan saat sedang memuat', () async {
      final gate = Completer<void>();
      final c = makeContainer(
        api: FakeApiClient(onAudit: (_) async {
          await gate.future;
          return testAudit();
        }),
      );
      addTearDown(c.dispose);
      final n = c.read(appControllerProvider.notifier);
      final run = n.pickAuditImage(ImageSource.camera);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(appControllerProvider).view, AppView.loading);

      n.openAuditSetup();
      expect(c.read(appControllerProvider).view, AppView.loading);
      gate.complete();
      await run;
    });
  });

  group('alur audit', () {
    test('berhasil: hasil audit, jenis kantong terkirim, dan keadaan ditandai audit', () async {
      final api = FakeApiClient();
      final c = makeContainer(api: api);
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).pickAuditImage(ImageSource.camera, bin: DeclaredBin.organik);

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.audit);
      expect(s.isAudit, isTrue);
      expect(s.audit?.items.length, 3);
      expect(s.auditBin, DeclaredBin.organik);
      expect(s.image, isNotNull);
      expect(api.auditBins, [DeclaredBin.organik]);
      expect(api.classifyCalls, 0, reason: 'audit tidak memanggil klasifikasi tunggal');
    });

    test('tanpa jenis kantong: bin null terkirim', () async {
      final api = FakeApiClient();
      final c = makeContainer(api: api);
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickAuditImage(ImageSource.gallery);
      expect(api.auditBins, [null]);
      expect(c.read(appControllerProvider).auditBin, isNull);
    });

    test('tiap benda dicatat sebagai entri riwayat terpisah dengan sumber audit', () async {
      final repo = InMemoryHistoryRepository();
      final now = DateTime.utc(2026, 12, 13, 3);
      final c = makeContainer(history: repo, now: now);
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).pickAuditImage(ImageSource.camera);
      final entries = await c.read(historyProvider.future);

      expect(entries.length, 3);
      expect(entries.every((e) => e.source == HistorySource.audit), isTrue);
      // Urutan sama dengan hasil: benda pertama tampil paling atas.
      expect(entries.map((e) => e.itemName), ['Kulit pisang', 'Botol plastik', 'Baterai bekas']);
      expect(entries[1].material, WasteMaterial.pet);
      expect(entries[2].category, WasteCategory.b3);
      expect(entries.map((e) => e.id).toSet().length, 3, reason: 'id unik');
      expect(repo.stored.length, 3, reason: 'tersimpan ke penyimpanan');
    });

    test('riwayat audit ditambahkan di atas riwayat lama', () async {
      final old = HistoryEntry(
        id: 'old',
        timestamp: DateTime.utc(2026, 12, 12),
        itemName: 'Lama',
        category: WasteCategory.organik,
      );
      final c = makeContainer(history: InMemoryHistoryRepository([old]));
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickAuditImage(ImageSource.camera);
      final entries = await c.read(historyProvider.future);
      expect(entries.length, 4);
      expect(entries.last.id, 'old');
    });

    test('audit tanpa benda tidak mencatat apa pun', () async {
      final repo = InMemoryHistoryRepository();
      final c = makeContainer(
        api: FakeApiClient(onAudit: (_) async => testAudit(items: const [])),
        history: repo,
      );
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickAuditImage(ImageSource.camera);
      expect(c.read(appControllerProvider).view, AppView.audit);
      expect(await c.read(historyProvider.future), isEmpty);
      expect(repo.saveCalls, 0);
    });

    test('gagal menyimpan riwayat tidak memengaruhi hasil yang tampil', () async {
      final repo = InMemoryHistoryRepository()..failSave = true;
      final c = makeContainer(history: repo);
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickAuditImage(ImageSource.camera);
      expect(c.read(appControllerProvider).view, AppView.audit);
    });

    test('pembatalan pemilih foto kembali ke persiapan, bukan beranda', () async {
      final api = FakeApiClient();
      final c = makeContainer(images: FakeImageService(() async => null), api: api);
      addTearDown(c.dispose);
      final n = c.read(appControllerProvider.notifier)..openAuditSetup();
      await n.pickAuditImage(ImageSource.camera, bin: DeclaredBin.residu);
      expect(c.read(appControllerProvider).view, AppView.auditSetup);
      expect(api.auditBins, isEmpty);
    });

    test('ketukan ganda saat memuat diabaikan', () async {
      final gate = Completer<void>();
      final api = FakeApiClient(onAudit: (_) async {
        await gate.future;
        return testAudit();
      });
      final c = makeContainer(api: api);
      addTearDown(c.dispose);
      final n = c.read(appControllerProvider.notifier);
      final first = n.pickAuditImage(ImageSource.camera);
      await Future<void>.delayed(Duration.zero);
      await n.pickAuditImage(ImageSource.camera);
      gate.complete();
      await first;
      expect(api.auditBins.length, 1);
    });

    test('audit lagi: dari hasil kembali ke persiapan', () async {
      final c = makeContainer();
      addTearDown(c.dispose);
      final n = c.read(appControllerProvider.notifier);
      await n.pickAuditImage(ImageSource.camera);
      n.openAuditSetup();
      expect(c.read(appControllerProvider).view, AppView.auditSetup);
      expect(c.read(appControllerProvider).audit, isNull);
    });
  });

  group('kegagalan', () {
    test('gagal dari server: layar error tetap bertanda audit, dan tidak mencatat riwayat', () async {
      final repo = InMemoryHistoryRepository();
      final c = makeContainer(
        api: FakeApiClient(
          onAudit: (_) async => throw const ClassifyException(ErrorKind.serverError, 'Gagal', 'Pesan'),
        ),
        history: repo,
      );
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickAuditImage(ImageSource.camera, bin: DeclaredBin.anorganik);

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.error);
      expect(s.isAudit, isTrue);
      expect(s.auditBin, DeclaredBin.anorganik);
      expect(await c.read(historyProvider.future), isEmpty);
    });

    test('exception tak terduga menjadi error biasa, bukan crash', () async {
      final c = makeContainer(api: FakeApiClient(onAudit: (_) async => throw StateError('boom')));
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickAuditImage(ImageSource.camera);
      final s = c.read(appControllerProvider);
      expect(s.view, AppView.error);
      expect(s.error?.kind, ErrorKind.serverError);
      expect(s.isAudit, isTrue);
    });

    test('retry mengulang AUDIT dengan jenis kantong yang sama, bukan klasifikasi biasa', () async {
      var calls = 0;
      final api = FakeApiClient(onAudit: (_) async {
        calls++;
        if (calls == 1) throw const ClassifyException(ErrorKind.timeout, 'Lama', 'Pesan');
        return testAudit();
      });
      final c = makeContainer(api: api);
      addTearDown(c.dispose);
      final n = c.read(appControllerProvider.notifier);
      await n.pickAuditImage(ImageSource.camera, bin: DeclaredBin.organik);
      expect(c.read(appControllerProvider).view, AppView.error);

      await n.retry();

      expect(c.read(appControllerProvider).view, AppView.audit);
      expect(api.auditBins, [DeclaredBin.organik, DeclaredBin.organik]);
      expect(api.classifyCalls, 0);
    });

    test('kegagalan pemilih foto (izin kamera) lalu retry membuka persiapan', () async {
      final c = makeContainer(
        images: FakeImageService(
          () async => throw const ClassifyException(ErrorKind.invalidFile, 'Kamera tidak bisa dibuka', 'Periksa izin'),
        ),
      );
      addTearDown(c.dispose);
      final n = c.read(appControllerProvider.notifier);
      await n.pickAuditImage(ImageSource.camera);
      expect(c.read(appControllerProvider).view, AppView.error);
      expect(c.read(appControllerProvider).isAudit, isTrue);

      await n.retry();
      expect(c.read(appControllerProvider).view, AppView.auditSetup);
    });

    test('alur foto biasa setelah audit tidak terbawa status audit', () async {
      final c = makeContainer();
      addTearDown(c.dispose);
      final n = c.read(appControllerProvider.notifier);
      await n.pickAuditImage(ImageSource.camera);
      n.reset();
      await n.pickImage(ImageSource.camera);
      final s = c.read(appControllerProvider);
      expect(s.view, AppView.result);
      expect(s.isAudit, isFalse);
      expect(s.audit, isNull);
    });
  });
}
