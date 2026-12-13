import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/screens/app_shell.dart';
import 'package:pilahin/state/app_controller.dart';
import 'package:pilahin/state/app_state.dart';
import 'package:pilahin/state/providers.dart';
import 'package:pilahin/state/tab_state.dart';

import '../helpers/fakes.dart';

/// Controller yang langsung berada di layar error (konten pendek).
class _ErrorController extends AppController {
  _ErrorController({this.text});

  final String? text;

  @override
  AppState build() => AppState(
        view: AppView.error,
        text: text,
        error: const ClassifyException(ErrorKind.serverError, 'Gagal', 'Server rusak.'),
      );
}

Widget app(ProviderContainer c) => UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: buildTheme(useGoogleFonts: false),
        home: const AppShell(),
      ),
    );

ProviderContainer container({
  AppController Function()? controller,
  FakeApiClient? api,
  InMemoryHistoryRepository? history,
}) {
  return ProviderContainer(
    overrides: [
      ...makeOverrides(api: api, history: history),
      if (controller != null) appControllerProvider.overrideWith(controller),
    ],
  );
}

Future<void> sizeScreen(WidgetTester tester, {double width = 360, double height = 1000}) async {
  tester.view.physicalSize = Size(width * 3, height * 3);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('konten pendek menempel di atas layar, tidak terpusat vertikal', (tester) async {
    await sizeScreen(tester, width: 500, height: 1000);
    final c = container(controller: _ErrorController.new);
    addTearDown(c.dispose);

    await tester.pumpWidget(app(c));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.text('PilahIn')).dy, lessThan(120));
  });

  group('navigasi bawah', () {
    testWidgets('menampilkan tab Beranda dan Riwayat, Beranda aktif', (tester) async {
      await sizeScreen(tester, width: 500);
      final c = container();
      addTearDown(c.dispose);

      await tester.pumpWidget(app(c));
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Beranda'), findsOneWidget);
      expect(find.text('Riwayat'), findsOneWidget);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
      expect(find.text('Bingung buang sampah ke mana?'), findsOneWidget);
    });

    testWidgets('mengetuk Riwayat membuka layar Riwayat, mengetuk Beranda kembali', (tester) async {
      await sizeScreen(tester, width: 500);
      final c = container();
      addTearDown(c.dispose);
      await tester.pumpWidget(app(c));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(c.read(tabProvider), AppTab.riwayat);
      expect(find.text('Belum ada riwayat'), findsOneWidget);
      expect(find.text('Bingung buang sampah ke mana?'), findsNothing);

      await tester.tap(find.text('Beranda'));
      await tester.pumpAndSettle();
      expect(c.read(tabProvider), AppTab.beranda);
      expect(find.text('Bingung buang sampah ke mana?'), findsOneWidget);
    });

    testWidgets('tombol kembali sistem dari Riwayat membawa ke Beranda', (tester) async {
      await sizeScreen(tester, width: 500);
      final c = container();
      addTearDown(c.dispose);
      await tester.pumpWidget(app(c));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(c.read(tabProvider), AppTab.beranda);
      expect(find.text('Bingung buang sampah ke mana?'), findsOneWidget);
    });

    testWidgets('mengetuk logo dari Riwayat kembali ke Beranda', (tester) async {
      await sizeScreen(tester, width: 500);
      final c = container();
      addTearDown(c.dispose);
      await tester.pumpWidget(app(c));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('PilahIn'));
      await tester.pumpAndSettle();

      expect(c.read(tabProvider), AppTab.beranda);
    });

    testWidgets('selama memuat, pindah tab diabaikan', (tester) async {
      await sizeScreen(tester, width: 500);
      final gate = Completer<ClassificationResult>();
      final c = container(api: FakeApiClient(onClassifyText: (_) => gate.future));
      addTearDown(c.dispose);
      await tester.pumpWidget(app(c));
      await tester.pumpAndSettle();

      final pending = c.read(appControllerProvider.notifier).classifyText('kardus');
      await tester.pump();
      expect(c.read(appControllerProvider).view, AppView.loading);

      await tester.tap(find.text('Riwayat'));
      await tester.pump();
      expect(c.read(tabProvider), AppTab.beranda, reason: 'tab tidak boleh pindah saat memuat');

      gate.complete(testResult(WasteCategory.organik));
      await pending;
      await tester.pumpAndSettle();
      expect(find.text('Cara Membuang'), findsOneWidget);
    });

    testWidgets('hasil yang baru dicatat langsung muncul di Riwayat', (tester) async {
      await sizeScreen(tester, width: 500, height: 1400);
      final c = container(
        api: FakeApiClient(onClassifyText: (_) async => testResult(WasteCategory.organik, name: 'Kulit pisang')),
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(app(c));
      await tester.pumpAndSettle();

      await c.read(appControllerProvider.notifier).classifyText('kulit pisang');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();

      expect(find.text('Belum ada riwayat'), findsNothing);
      expect(find.text('Kulit pisang'), findsOneWidget);
    });
  });

  group('tombol kembali sistem di Beranda', () {
    testWidgets('dari layar error kembali ke beranda, bukan keluar app', (tester) async {
      await sizeScreen(tester, width: 500);
      final c = container(controller: _ErrorController.new);
      addTearDown(c.dispose);
      await tester.pumpWidget(app(c));
      await tester.pumpAndSettle();
      expect(find.text('Gagal'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Bingung buang sampah ke mana?'), findsOneWidget);
      expect(find.text('Gagal'), findsNothing);
    });
  });

  group('layar error', () {
    testWidgets('input foto: tombol kedua "Pilih Foto Lain"', (tester) async {
      await sizeScreen(tester, width: 500);
      final c = container(controller: _ErrorController.new);
      addTearDown(c.dispose);
      await tester.pumpWidget(app(c));
      await tester.pumpAndSettle();

      expect(find.text('Pilih Foto Lain'), findsOneWidget);
      expect(find.text('Ketik Benda Lain'), findsNothing);
    });

    testWidgets('input teks: tombol kedua "Ketik Benda Lain"', (tester) async {
      await sizeScreen(tester, width: 500);
      final c = container(controller: () => _ErrorController(text: 'kardus pizza'));
      addTearDown(c.dispose);
      await tester.pumpWidget(app(c));
      await tester.pumpAndSettle();

      expect(find.text('Ketik Benda Lain'), findsOneWidget);
      expect(find.text('Pilih Foto Lain'), findsNothing);
    });
  });
}
