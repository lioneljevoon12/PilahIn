
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/follow_up.dart';
import 'package:pilahin/screens/app_shell.dart';
import 'package:pilahin/screens/result_screen.dart';
import 'package:pilahin/state/action_providers.dart';
import 'package:pilahin/state/providers.dart';
import 'package:pilahin/state/tab_state.dart';

import '../helpers/fakes.dart';

class Spy {
  final List<String> shared = [];
  final List<String> opened = [];
  int haptics = 0;

  List<Override> get overrides => [
        shareTextProvider.overrideWithValue((text) async => shared.add(text)),
        linkOpenerProvider.overrideWithValue((url) async => opened.add(url)),
        hapticProvider.overrideWithValue(() async => haptics++),
      ];
}

Widget host(Widget child, {double scale = 1}) => MaterialApp(
      theme: buildTheme(useGoogleFonts: false),
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: w!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

ClassificationResult res(WasteCategory c, {String name = 'Benda uji'}) =>
    testResult(c, name: name, material: c == WasteCategory.anorganik ? WasteMaterial.pet : WasteMaterial.none);

Future<void> tall(WidgetTester tester, {double width = 500}) async {
  tester.view.physicalSize = Size(width * 3, 12000);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

void main() {
  group('tombol di ResultScreen', () {
    Widget screen(WasteCategory c, {VoidCallback? nearby, VoidCallback? share}) => ResultScreen(
          result: res(c),
          previewBytes: null,
          onSortAnother: () {},
          onFindNearby: nearby,
          onShare: share,
        );

    testWidgets('anorganik: Maps "bank sampah" dan Bagikan tampil', (tester) async {
      await tall(tester);
      await tester.pumpWidget(host(screen(WasteCategory.anorganik, nearby: () {}, share: () {})));
      expect(find.text('Cari bank sampah terdekat'), findsOneWidget);
      expect(find.text('Bagikan'), findsOneWidget);
    });

    testWidgets('B3: Maps "titik pengumpulan B3" tampil', (tester) async {
      await tall(tester);
      await tester.pumpWidget(host(screen(WasteCategory.b3, nearby: () {}, share: () {})));
      expect(find.text('Cari titik pengumpulan B3 terdekat'), findsOneWidget);
    });

    for (final c in [WasteCategory.organik, WasteCategory.residu]) {
      testWidgets('${c.value}: tidak ada tombol Maps, Bagikan tetap ada', (tester) async {
        await tall(tester);
        await tester.pumpWidget(host(screen(c, nearby: () {}, share: () {})));
        expect(find.textContaining('terdekat'), findsNothing);
        expect(find.text('Bagikan'), findsOneWidget);
      });
    }

    testWidgets('tanpa callback: kedua tombol tersembunyi', (tester) async {
      await tall(tester);
      await tester.pumpWidget(host(screen(WasteCategory.anorganik)));
      expect(find.textContaining('terdekat'), findsNothing);
      expect(find.text('Bagikan'), findsNothing);
      expect(find.text('Pilah Sampah Lain'), findsOneWidget);
    });

    testWidgets('mengetuk memanggil callback masing-masing', (tester) async {
      await tall(tester);
      var nearby = 0;
      var share = 0;
      await tester.pumpWidget(host(screen(WasteCategory.anorganik, nearby: () => nearby++, share: () => share++)));
      await tester.tap(find.text('Cari bank sampah terdekat'));
      await tester.tap(find.text('Bagikan'));
      expect((nearby, share), (1, 1));
    });

    testWidgets('urutan: Maps, Bagikan, lalu Pilah Sampah Lain', (tester) async {
      await tall(tester);
      await tester.pumpWidget(host(screen(WasteCategory.anorganik, nearby: () {}, share: () {})));
      double top(String t) => tester.getTopLeft(find.text(t)).dy;
      expect(top('Cari bank sampah terdekat'), lessThan(top('Bagikan')));
      expect(top('Bagikan'), lessThan(top('Pilah Sampah Lain')));
    });

    testWidgets('360 dp dengan font 2x: tidak overflow', (tester) async {
      await tall(tester, width: 360);
      await tester.pumpWidget(host(screen(WasteCategory.b3, nearby: () {}, share: () {}), scale: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('alur lengkap lewat AppShell', () {
    Future<(ProviderContainer, Spy)> start(
      WidgetTester tester, {
      ClassificationResult? result,
      FakeApiClient? api,
    }) async {
      await tall(tester);
      final spy = Spy();
      final c = ProviderContainer(
        overrides: [
          ...makeOverrides(api: api ?? FakeApiClient(onClassify: () async => result ?? res(WasteCategory.anorganik, name: 'Botol PET'))),
          ...spy.overrides,
        ],
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(theme: buildTheme(useGoogleFonts: false), home: const AppShell()),
        ),
      );
      await tester.pumpAndSettle();
      await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);
      await tester.pumpAndSettle();
      return (c, spy);
    }

    testWidgets('Maps membuka URL pencarian bank sampah', (tester) async {
      final (_, spy) = await start(tester);
      await tester.ensureVisible(find.text('Cari bank sampah terdekat'));
      await tester.tap(find.text('Cari bank sampah terdekat'));
      expect(spy.opened, ['https://www.google.com/maps/search/?api=1&query=bank+sampah']);
    });

    testWidgets('Maps untuk B3 membuka pencarian titik pengumpulan', (tester) async {
      final (_, spy) = await start(tester, result: res(WasteCategory.b3, name: 'Baterai'));
      await tester.ensureVisible(find.text('Cari titik pengumpulan B3 terdekat'));
      await tester.tap(find.text('Cari titik pengumpulan B3 terdekat'));
      expect(spy.opened.single, startsWith('https://www.google.com/maps/search/?api=1&query=dropbox'));
      expect(spy.opened.single, contains('B3'));
    });

    testWidgets('Bagikan mengirim teks ringkasan yang benar (tanpa foto)', (tester) async {
      final (_, spy) = await start(tester);
      await tester.ensureVisible(find.text('Bagikan'));
      await tester.tap(find.text('Bagikan'));
      expect(spy.shared.length, 1);
      expect(spy.shared.single, contains('Aku baru memilah: Botol PET'));
      expect(spy.shared.single, contains('Kategori: Anorganik'));
    });

    testWidgets('tidak ada tombol Maps untuk hasil organik, tetapi Bagikan ada', (tester) async {
      await start(tester, result: res(WasteCategory.organik, name: 'Kulit pisang'));
      expect(find.textContaining('terdekat'), findsNothing);
      expect(find.text('Bagikan'), findsOneWidget);
    });

    testWidgets('Riwayat: "Bagikan ringkasan" mengirim total dan streak', (tester) async {
      final (c, spy) = await start(tester);
      c.read(tabProvider.notifier).select(AppTab.riwayat);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Bagikan ringkasan'));
      expect(spy.shared.single, contains('Total 1 sampah dipilah'));
      expect(spy.shared.single, contains('Streak 1 hari'));
    });
  });

  group('haptic', () {
    ProviderContainer make(Spy spy, {FakeApiClient? api}) {
      final c = ProviderContainer(overrides: [...makeOverrides(api: api), ...spy.overrides]);
      return c;
    }

    test('hasil foto: bergetar sekali', () async {
      final spy = Spy();
      final c = make(spy)..read(appControllerProvider);
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);
      expect(spy.haptics, 1);
    });

    test('hasil teks: bergetar sekali', () async {
      final spy = Spy();
      final c = make(spy);
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).classifyText('botol plastik');
      expect(spy.haptics, 1);
    });

    test('hasil audit: bergetar sekali', () async {
      final spy = Spy();
      final c = make(spy);
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickAuditImage(ImageSource.camera);
      expect(spy.haptics, 1);
    });

    test('error: tidak bergetar', () async {
      final spy = Spy();
      final c = make(spy, api: FakeApiClient(onClassify: () async => throw const ClassifyException(ErrorKind.serverError, 'x', 'y')));
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);
      expect(spy.haptics, 0);
    });

    test('audit gagal: tidak bergetar', () async {
      final spy = Spy();
      final c = make(
        spy,
        api: FakeApiClient(onAudit: (_) async => throw const ClassifyException(ErrorKind.timeout, 'x', 'y')),
      );
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickAuditImage(ImageSource.camera);
      expect(spy.haptics, 0);
    });

    test('teks gagal: tidak bergetar', () async {
      final spy = Spy();
      final c = make(
        spy,
        api: FakeApiClient(onClassifyText: (_) async => throw const ClassifyException(ErrorKind.offline, 'x', 'y')),
      );
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).classifyText('botol plastik');
      expect(spy.haptics, 0);
    });

    test('pemilih foto gagal (izin kamera): tidak bergetar, pada alur foto dan audit', () async {
      final spy = Spy();
      final c = ProviderContainer(
        overrides: [
          ...makeOverrides(
            images: FakeImageService(
              () async => throw const ClassifyException(ErrorKind.invalidFile, 'Kamera tidak bisa dibuka', 'Periksa izin'),
            ),
          ),
          ...spy.overrides,
        ],
      );
      addTearDown(c.dispose);
      final n = c.read(appControllerProvider.notifier);
      await n.pickImage(ImageSource.camera);
      n.reset();
      await n.pickAuditImage(ImageSource.camera);
      expect(spy.haptics, 0);
    });

    test('foto yang dibatalkan: tidak bergetar', () async {
      final spy = Spy();
      final c = ProviderContainer(
        overrides: [...makeOverrides(images: FakeImageService(() async => null)), ...spy.overrides],
      );
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);
      expect(spy.haptics, 0);
    });

    test('memuat dan layar pertanyaan: tidak bergetar; hasil akhir setelah dijawab: sekali', () async {
      final spy = Spy();
      var calls = 0;
      final c = make(
        spy,
        api: FakeApiClient(onClassify: () async {
          calls++;
          return calls == 1 ? testResultWithFollowUp() : res(WasteCategory.anorganik, name: 'Botol PET');
        }),
      );
      addTearDown(c.dispose);
      final n = c.read(appControllerProvider.notifier);

      await n.pickImage(ImageSource.camera);
      expect(spy.haptics, 0, reason: 'layar pertanyaan bukan hasil');

      await n.answerClarification('Sudah kosong');
      expect(spy.haptics, 1);
    });

    test('"Lewati, tampilkan hasil sementara": bergetar sekali', () async {
      final spy = Spy();
      final c = make(spy, api: FakeApiClient(onClassify: () async => testResultWithFollowUp()));
      addTearDown(c.dispose);
      final n = c.read(appControllerProvider.notifier);
      await n.pickImage(ImageSource.camera);
      await n.showProvisional();
      expect(spy.haptics, 1);
    });

    test('getaran yang gagal tidak menggagalkan hasil', () async {
      final c = ProviderContainer(
        overrides: [
          ...makeOverrides(),
          hapticProvider.overrideWithValue(() async => throw StateError('tidak ada motor getar')),
        ],
      );
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);
      expect(c.read(appControllerProvider).result, isNotNull);
    });

    test('getaran yang melempar sinkron juga tidak menggagalkan hasil', () async {
      final c = ProviderContainer(
        overrides: [
          ...makeOverrides(),
          hapticProvider.overrideWithValue(() => throw StateError('sinkron')),
        ],
      );
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);
      expect(c.read(appControllerProvider).result, isNotNull);
    });
  });
}

ClassificationResult testResultWithFollowUp() => ClassificationResult(
      itemName: 'Botol',
      category: WasteCategory.anorganik,
      confidence: ConfidenceLevel.sedang,
      disposalSteps: const ['Langkah'],
      recycleTips: const [],
      impactFact: 'Fakta',
      followUp: const FollowUp(question: 'Botolnya masih ada isinya?', options: ['Masih ada isi', 'Sudah kosong']),
    );
