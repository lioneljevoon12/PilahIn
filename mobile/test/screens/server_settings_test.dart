import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/config.dart';
import 'package:pilahin/core/server_address.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/screens/app_shell.dart';
import 'package:pilahin/widgets/server_settings_dialog.dart';
import 'package:pilahin/state/providers.dart';
import 'package:pilahin/state/server_address_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

class Rig {
  Rig({String? initial, ServerCheck? check}) {
    container = ProviderContainer(
      overrides: [
        ...makeOverrides(),
        initialServerAddressProvider.overrideWithValue(initial),
        serverCheckerProvider.overrideWithValue((url) async {
          checked.add(url);
          return check ?? const ServerCheck(ok: true, message: 'Tersambung. Server menjawab dengan baik.');
        }),
      ],
    );
  }

  final List<String> checked = [];
  late final ProviderContainer container;

  Future<void> pump(WidgetTester tester, {double width = 500, double scale = 1}) async {
    tester.view.physicalSize = Size(width * 3, 9000);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(useGoogleFonts: false),
          builder: (context, w) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: w!,
          ),
          home: const AppShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    await tester.ensureVisible(find.textContaining('Server: '));
    await tester.tap(find.textContaining('Server: '));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('footer menampilkan alamat yang dipakai (build non-rilis)', (tester) async {
    final r = Rig();
    await r.pump(tester);
    expect(find.text('Server: ${AppConfig.apiBaseUrl.replaceFirst('http://', '')}'), findsOneWidget);
  });

  testWidgets('footer mengikuti alamat tersimpan', (tester) async {
    final r = Rig(initial: 'http://192.168.1.3:8082');
    await r.pump(tester);
    expect(find.text('Server: 192.168.1.3:8082'), findsOneWidget);
  });

  testWidgets('dialog: alamat sekarang dan keterangan bawaan build', (tester) async {
    final r = Rig();
    await r.pump(tester);
    await r.open(tester);

    expect(find.text('Alamat server'), findsOneWidget);
    expect(find.textContaining('(bawaan build)'), findsOneWidget);
    expect(find.text('Tes koneksi'), findsOneWidget);
    expect(find.text('Simpan'), findsOneWidget);
    expect(find.text('Bawaan'), findsOneWidget);
  });

  testWidgets('menyimpan alamat: disimpan, footer berubah, dialog tertutup', (tester) async {
    final r = Rig();
    await r.pump(tester);
    await r.open(tester);

    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), '192.168.1.3:8082');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Alamat server'), findsNothing);
    expect(find.text('Server: 192.168.1.3:8082'), findsOneWidget);
    expect(r.container.read(dioProvider).options.baseUrl, 'http://192.168.1.3:8082');
    expect((await SharedPreferences.getInstance()).getString(serverAddressKey), 'http://192.168.1.3:8082');
  });

  testWidgets('alamat tidak valid: pesan dengan contoh, dialog tetap terbuka, tidak tersimpan', (tester) async {
    final r = Rig();
    await r.pump(tester);
    await r.open(tester);

    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'http://192.168.1.3:8082/api');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Alamat tidak valid'), findsOneWidget);
    expect(find.textContaining(serverAddressExample), findsWidgets);
    expect(find.text('Alamat server'), findsOneWidget);
    expect(r.container.read(serverAddressProvider), isNull);
  });

  testWidgets('mengetik lagi menghapus pesan galat', (tester) async {
    final r = Rig();
    await r.pump(tester);
    await r.open(tester);
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'dua kata');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Alamat tidak valid'), findsOneWidget);

    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), '192.168.1.3');
    await tester.pump();
    expect(find.textContaining('Alamat tidak valid'), findsNothing);
  });

  testWidgets('Tes koneksi: menguji alamat yang DIKETIK (belum disimpan) dan menampilkan hasilnya', (tester) async {
    final r = Rig();
    await r.pump(tester);
    await r.open(tester);

    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), '192.168.1.3:8082');
    await tester.tap(find.text('Tes koneksi'));
    await tester.pumpAndSettle();

    expect(r.checked, ['http://192.168.1.3:8082']);
    expect(find.text('Tersambung. Server menjawab dengan baik.'), findsOneWidget);
    expect(r.container.read(serverAddressProvider), isNull, reason: 'menguji tidak menyimpan');
  });

  testWidgets('Tes koneksi gagal: pesan alasan', (tester) async {
    final r = Rig(check: const ServerCheck(ok: false, message: 'Tidak tersambung: waktu habis.'));
    await r.pump(tester);
    await r.open(tester);

    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), '192.168.1.3:8082');
    await tester.tap(find.text('Tes koneksi'));
    await tester.pumpAndSettle();

    expect(find.text('Tidak tersambung: waktu habis.'), findsOneWidget);
  });

  testWidgets('Tes koneksi dengan kolom kosong: menguji alamat yang sedang dipakai', (tester) async {
    final r = Rig();
    await r.pump(tester);
    await r.open(tester);

    await tester.tap(find.text('Tes koneksi'));
    await tester.pumpAndSettle();

    expect(r.checked, [AppConfig.apiBaseUrl]);
  });

  testWidgets('Tes koneksi dengan alamat tidak valid: tidak menghubungi jaringan', (tester) async {
    final r = Rig();
    await r.pump(tester);
    await r.open(tester);

    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), 'ftp://x');
    await tester.tap(find.text('Tes koneksi'));
    await tester.pumpAndSettle();

    expect(r.checked, isEmpty);
    expect(find.textContaining('Alamat tidak valid'), findsOneWidget);
  });

  testWidgets('Bawaan: kembali ke alamat build dan menutup dialog', (tester) async {
    final r = Rig(initial: 'http://192.168.1.3:8082');
    await r.pump(tester);
    await r.open(tester);

    await tester.tap(find.text('Bawaan'));
    await tester.pumpAndSettle();

    expect(r.container.read(serverAddressProvider), isNull);
    expect(r.container.read(dioProvider).options.baseUrl, AppConfig.apiBaseUrl);
    expect(find.text('Alamat server'), findsNothing);
  });

  testWidgets('dialog di 360 dp dengan font 2x: tidak overflow', (tester) async {
    final r = Rig(check: const ServerCheck(ok: false, message: 'Tidak tersambung: tidak bisa terhubung. Server mati, alamat salah, atau diblokir firewall.'));
    await r.pump(tester, width: 360, scale: 2);
    await r.open(tester);
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), '192.168.1.3:8082');
    await tester.tap(find.text('Tes koneksi'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('footer dengan alamat panjang di 360 dp dengan font 2x: tidak overflow', (tester) async {
    final r = Rig(initial: 'https://alamat-server-yang-sangat-panjang-sekali.contoh.example.id:8443');
    await r.pump(tester, width: 360, scale: 2);
    expect(tester.takeException(), isNull);
  });
}
