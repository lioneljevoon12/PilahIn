import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/screens/app_shell.dart';
import 'package:pilahin/screens/error_screen.dart';
import 'package:pilahin/state/app_state.dart';
import 'package:pilahin/state/providers.dart';

import '../helpers/fakes.dart';

Widget host(Widget child, {double scale = 1}) => ProviderScope(
      child: MaterialApp(
        theme: buildTheme(useGoogleFonts: false),
        builder: (context, w) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: w!,
        ),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

const unauthorized = ClassifyException(
  ErrorKind.unauthorized,
  'Verifikasi aplikasi gagal',
  'Tidak bisa memverifikasi aplikasi. Coba lagi nanti.',
);
const quota = ClassifyException(
  ErrorKind.quotaExceeded,
  'Batas harian tercapai',
  'Batas pemakaian harian (150 permintaan) sudah tercapai. Coba lagi besok.',
);

void main() {
  group('ErrorScreen', () {
    testWidgets('unauthorized: pesan sesuai PRD dan "Coba Lagi" memanggil ulang', (tester) async {
      var retried = 0;
      var home = 0;
      await tester.pumpWidget(host(ErrorScreen(error: unauthorized, onRetry: () => retried++, onGoHome: () => home++)));

      expect(find.text('Tidak bisa memverifikasi aplikasi. Coba lagi nanti.'), findsOneWidget);
      await tester.tap(find.text('Coba Lagi'));
      expect((retried, home), (1, 0));
      expect(find.text('Pilih Foto Lain'), findsOneWidget);
    });

    testWidgets('kuota habis: pesan jelas, tanpa "Coba Lagi", tombolnya kembali ke beranda', (tester) async {
      var retried = 0;
      var home = 0;
      await tester.pumpWidget(host(ErrorScreen(error: quota, onRetry: () => retried++, onGoHome: () => home++)));

      expect(find.textContaining('Batas pemakaian harian (150 permintaan)'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsNothing);
      expect(find.text('Pilih Foto Lain'), findsNothing);
      await tester.tap(find.text('Kembali ke Beranda'));
      expect((retried, home), (0, 1));
    });

    testWidgets('kuota habis dan unauthorized tidak overflow pada 360 dp dengan font 2x', (tester) async {
      tester.view.physicalSize = const Size(360 * 3, 4000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      for (final error in [unauthorized, quota]) {
        await tester.pumpWidget(host(ErrorScreen(error: error, onRetry: () {}, onGoHome: () {}), scale: 2));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('alur lengkap lewat AppShell', () {
    Future<ProviderContainer> start(WidgetTester tester, ClassifyException error) async {
      tester.view.physicalSize = const Size(1500, 6000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      final c = makeContainer(api: FakeApiClient(onClassify: () async => throw error));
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
      return c;
    }

    testWidgets('unauthorized dari server menjadi layar error yang bisa dicoba lagi', (tester) async {
      final c = await start(tester, unauthorized);
      expect(c.read(appControllerProvider).view, AppView.error);
      expect(find.text('Tidak bisa memverifikasi aplikasi. Coba lagi nanti.'), findsOneWidget);
      expect(find.text('Coba Lagi'), findsOneWidget);
    });

    testWidgets('kuota habis: layar error dengan jalan keluar ke beranda', (tester) async {
      final c = await start(tester, quota);
      expect(find.textContaining('Coba lagi besok'), findsOneWidget);
      await tester.tap(find.text('Kembali ke Beranda'));
      await tester.pumpAndSettle();
      expect(c.read(appControllerProvider).view, AppView.home);
    });
  });
}
