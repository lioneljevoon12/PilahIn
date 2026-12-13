import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/audit_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/screens/app_shell.dart';
import 'package:pilahin/state/app_state.dart';
import 'package:pilahin/state/providers.dart';

import '../helpers/fakes.dart';

Widget app(ProviderContainer c, {double scale = 1}) => UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: buildTheme(useGoogleFonts: false),
        builder: (context, w) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: w!,
        ),
        home: const AppShell(),
      ),
    );

Future<ProviderContainer> start(
  WidgetTester tester, {
  FakeApiClient? api,
  FakeImageService? images,
  InMemoryHistoryRepository? history,
  double width = 500,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width * 3, 9000);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  final c = makeContainer(api: api, images: images, history: history);
  addTearDown(c.dispose);
  await tester.pumpWidget(app(c, scale: scale));
  await tester.pumpAndSettle();
  return c;
}

Future<void> openSetup(WidgetTester tester) async {
  await tester.tap(find.text('Audit isi tong sampah'));
  await tester.pumpAndSettle();
}

AppView viewOf(ProviderContainer c) => c.read(appControllerProvider).view;

void main() {
  group('pintu masuk di Beranda', () {
    testWidgets('pilihan sekunder tampil di bawah kartu utama', (tester) async {
      await start(tester);
      expect(find.text('Audit isi tong sampah'), findsOneWidget);
      expect(find.textContaining('Foto satu kantong berisi banyak benda'), findsOneWidget);
      // Foto tunggal tetap pilihan utama.
      expect(find.text('Ambil Foto'), findsOneWidget);
    });

    testWidgets('mengetuknya membuka persiapan audit', (tester) async {
      final c = await start(tester);
      await openSetup(tester);
      expect(viewOf(c), AppView.auditSetup);
      expect(find.text('Kantong ini untuk sampah apa? (opsional)'), findsOneWidget);
    });
  });

  group('persiapan', () {
    testWidgets('menawarkan empat jenis kantong, tak satu pun terpilih awalnya', (tester) async {
      await start(tester);
      await openSetup(tester);
      for (final bin in DeclaredBin.values) {
        expect(find.widgetWithText(ChoiceChip, bin.label), findsOneWidget);
      }
      final chips = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip));
      expect(chips.every((c) => !c.selected), isTrue);
      expect(find.text('Tanpa pilihan jenis kantong, kami hanya mendaftar isinya.'), findsOneWidget);
    });

    testWidgets('memilih lalu mengetuk lagi membatalkan pilihan', (tester) async {
      await start(tester);
      await openSetup(tester);

      await tester.tap(find.text('Organik'));
      await tester.pump();
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Organik')).selected, isTrue);
      expect(find.textContaining('akan ditandai salah tempat'), findsOneWidget);

      await tester.tap(find.text('Organik'));
      await tester.pump();
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Organik')).selected, isFalse);
      expect(find.textContaining('akan ditandai salah tempat'), findsNothing);
    });

    testWidgets('hanya satu pilihan aktif pada satu waktu', (tester) async {
      await start(tester);
      await openSetup(tester);
      await tester.tap(find.text('Organik'));
      await tester.pump();
      await tester.tap(find.text('Residu'));
      await tester.pump();
      final selected = tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).where((c) => c.selected);
      expect(selected.length, 1);
    });

    testWidgets('"Campuran / tidak tahu" tidak menjanjikan penilaian', (tester) async {
      await start(tester);
      await openSetup(tester);
      await tester.tap(find.text('Campuran / tidak tahu'));
      await tester.pump();
      expect(find.text('Tanpa pilihan jenis kantong, kami hanya mendaftar isinya.'), findsOneWidget);
    });

    testWidgets('Batal kembali ke beranda', (tester) async {
      final c = await start(tester);
      await openSetup(tester);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(viewOf(c), AppView.home);
    });

    testWidgets('tombol kembali sistem dari persiapan menuju beranda, bukan menutup app', (tester) async {
      final c = await start(tester);
      await openSetup(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(viewOf(c), AppView.home);
    });

    testWidgets('tidak overflow pada 360 dp dengan font 2x', (tester) async {
      await start(tester, width: 360, scale: 2);
      await openSetup(tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('alur lengkap', () {
    testWidgets('pilih kantong organik, ambil foto: hasil dengan penanda salah tempat', (tester) async {
      final api = FakeApiClient();
      final c = await start(tester, api: api);
      await openSetup(tester);
      await tester.tap(find.text('Organik'));
      await tester.pump();

      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();

      expect(viewOf(c), AppView.audit);
      expect(api.auditBins, [DeclaredBin.organik]);
      expect(find.text('Isi kantong'), findsOneWidget);
      expect(find.text('2 salah tempat'), findsOneWidget);
      expect(find.text('Ada limbah B3 di dalam kantong'), findsOneWidget);
    });

    testWidgets('tanpa memilih kantong: hanya daftar, tanpa penilaian', (tester) async {
      final api = FakeApiClient();
      await start(tester, api: api);
      await openSetup(tester);
      await tester.tap(find.text('Unggah dari Galeri'));
      await tester.pumpAndSettle();

      expect(api.auditBins, [null]);
      expect(find.text('3 benda'), findsOneWidget);
      expect(find.textContaining('salah tempat'), findsNothing);
      expect(find.text('Ada limbah B3 di dalam kantong'), findsOneWidget);
    });

    testWidgets('hasil audit muncul di tab Riwayat dengan label Audit', (tester) async {
      final repo = InMemoryHistoryRepository();
      await start(tester, history: repo);
      await openSetup(tester);
      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Audit • '), findsNWidgets(3));
      expect(find.text('Kulit pisang'), findsOneWidget);
      expect(find.text('Baterai bekas'), findsOneWidget);
      expect(repo.stored.length, 3);
    });

    testWidgets('"Audit Kantong Lain" kembali ke persiapan', (tester) async {
      final c = await start(tester);
      await openSetup(tester);
      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Audit Kantong Lain'));
      await tester.pumpAndSettle();
      expect(viewOf(c), AppView.auditSetup);
    });

    testWidgets('tombol kembali sistem dari hasil menuju beranda', (tester) async {
      final c = await start(tester);
      await openSetup(tester);
      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(viewOf(c), AppView.home);
    });

    testWidgets('foto tunggal biasa tetap berjalan seperti sebelumnya', (tester) async {
      final api = FakeApiClient();
      final c = await start(tester, api: api);
      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();
      expect(viewOf(c), AppView.result);
      expect(api.classifyCalls, 1);
      expect(api.auditBins, isEmpty);
    });
  });

  group('kegagalan', () {
    FakeApiClient failing(ErrorKind kind) => FakeApiClient(
          onAudit: (_) async => throw ClassifyException(kind, 'Gagal memeriksa', 'Pesan galat.'),
        );

    testWidgets('gagal: layar error, tanpa riwayat', (tester) async {
      final repo = InMemoryHistoryRepository();
      await start(tester, api: failing(ErrorKind.serverError), history: repo);
      await openSetup(tester);
      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();

      expect(find.text('Gagal memeriksa'), findsOneWidget);
      expect(repo.stored, isEmpty);
    });

    testWidgets('"Coba Lagi" mengulang audit dengan jenis kantong yang sama', (tester) async {
      var calls = 0;
      final api = FakeApiClient(onAudit: (_) async {
        calls++;
        if (calls == 1) throw const ClassifyException(ErrorKind.timeout, 'Waktu habis', 'Pesan.');
        return testAudit();
      });
      final c = await start(tester, api: api);
      await openSetup(tester);
      await tester.tap(find.text('Residu'));
      await tester.pump();
      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();
      expect(viewOf(c), AppView.error);

      await tester.tap(find.text('Coba Lagi'));
      await tester.pumpAndSettle();

      expect(viewOf(c), AppView.audit);
      expect(api.auditBins, [DeclaredBin.residu, DeclaredBin.residu]);
      expect(api.classifyCalls, 0);
    });

    testWidgets('"Pilih Foto Lain" pada error audit kembali ke persiapan, bukan beranda', (tester) async {
      final c = await start(tester, api: failing(ErrorKind.serverError));
      await openSetup(tester);
      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pilih Foto Lain'));
      await tester.pumpAndSettle();
      expect(viewOf(c), AppView.auditSetup);
    });
  });

  group('tata letak', () {
    testWidgets('alur audit penuh pada 360 dp dengan font 2x: tidak overflow', (tester) async {
      await start(tester, width: 360, scale: 2);
      await openSetup(tester);
      await tester.tap(find.text('Organik'));
      await tester.pump();
      await tester.tap(find.text('Ambil Foto'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
