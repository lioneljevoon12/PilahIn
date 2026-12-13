import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/screens/app_shell.dart';
import 'package:pilahin/state/app_controller.dart';
import 'package:pilahin/state/app_state.dart';
import 'package:pilahin/state/providers.dart';

/// Controller yang langsung berada di layar error (konten pendek).
class _ErrorController extends AppController {
  @override
  AppState build() => const AppState(
        view: AppView.error,
        error: ClassifyException(ErrorKind.serverError, 'Gagal', 'Server rusak.'),
      );
}

void main() {
  testWidgets('konten pendek menempel di atas layar, tidak terpusat vertikal', (tester) async {
    // Layar tinggi (360 x 1000 dp) supaya konten error jelas lebih pendek dari layar.
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appControllerProvider.overrideWith(_ErrorController.new)],
        child: MaterialApp(
          theme: buildTheme(useGoogleFonts: false),
          home: const AppShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final headerTop = tester.getTopLeft(find.text('PilahIn')).dy;
    expect(
      headerTop,
      lessThan(120),
      reason: 'Header harus di bagian atas layar, bukan di tengah',
    );
  });

  testWidgets('tombol kembali dari layar error membawa ke beranda, bukan keluar app', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appControllerProvider.overrideWith(_ErrorController.new)],
        child: MaterialApp(
          theme: buildTheme(useGoogleFonts: false),
          home: const AppShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Gagal'), findsOneWidget);

    // Simulasi tombol kembali sistem.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Bingung buang sampah ke mana?'), findsOneWidget);
    expect(find.text('Gagal'), findsNothing);
  });
}
