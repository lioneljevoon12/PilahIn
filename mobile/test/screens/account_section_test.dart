import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/screens/history_screen.dart';
import 'package:pilahin/services/account_service.dart';
import 'package:pilahin/state/account_controller.dart';
import 'package:pilahin/state/history_provider.dart';
import 'package:pilahin/state/sync_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import '../helpers/sync_fakes.dart';

class Rig {
  Rig({
    AccountInfo? user = anonUser,
    bool available = true,
    List<dynamic>? local,
    double width = 500,
    this.scale = 1,
  }) {
    _width = width;
    account = FakeAccountBackend(user: user, available: available, sharedLog: log);
    cloud = FakeCloudStore(log);
    repo = InMemoryHistoryRepository(
      local == null ? [entry('a', name: 'Botol A'), entry('b', minutes: 1, name: 'Kardus B')] : local.cast(),
    );
    container = ProviderContainer(
      overrides: [
        ...makeOverrides(history: repo),
        accountBackendProvider.overrideWithValue(account),
        cloudHistoryStoreProvider.overrideWithValue(cloud),
        syncTimeoutProvider.overrideWith((ref) => const Duration(seconds: 5)),
      ],
    );
  }

  final List<String> log = [];
  late final FakeAccountBackend account;
  late final FakeCloudStore cloud;
  late final InMemoryHistoryRepository repo;
  final double scale;
  late final ProviderContainer container;
  late final double _width;

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = Size(_width * 3, 9000);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    addTearDown(account.dispose);
    addTearDown(container.dispose);

    container.read(syncControllerProvider); // seperti PilahInApp: sinkron menyala sejak app dibuka
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTheme(useGoogleFonts: false),
          builder: (context, w) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: w!,
          ),
          home: const Scaffold(body: SingleChildScrollView(child: HistoryScreen())),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<List<String>> localIds() async => [for (final e in await container.read(historyProvider.future)) e.id];
}

const signInLabel = 'Masuk dengan Google';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('belum masuk (anonim)', () {
    testWidgets('banner: judul, penjelasan privasi, dan tombol; tanpa tekanan', (tester) async {
      final r = Rig();
      await r.pump(tester);

      expect(find.text('Simpan riwayatmu agar tidak hilang'), findsOneWidget);
      expect(find.textContaining('tanpa foto, nama, atau email'), findsOneWidget);
      expect(find.textContaining('Boleh dilewati'), findsOneWidget);
      expect(find.text(signInLabel), findsOneWidget);
      expect(find.textContaining('Masuk sebagai'), findsNothing);
      expect(r.cloud.log, isEmpty, reason: 'anonim tidak menyentuh cloud');
    });

    testWidgets('Firebase tidak tersedia: seluruh bagian akun tidak tampil, riwayat tetap normal', (tester) async {
      final r = Rig(user: null, available: false);
      await r.pump(tester);

      expect(find.text(signInLabel), findsNothing);
      expect(find.textContaining('Simpan riwayatmu'), findsNothing);
      expect(find.text('Terbaru'), findsOneWidget);
      expect(find.text('Botol A'), findsOneWidget);
    });

    testWidgets('riwayat kosong: banner tetap tampil (pemulihan di HP baru)', (tester) async {
      final r = Rig(local: const []);
      await r.pump(tester);

      expect(find.text('Belum ada riwayat'), findsOneWidget);
      expect(find.text(signInLabel), findsOneWidget);
    });

    testWidgets('riwayat kosong dan Firebase tidak ada: tidak ada banner', (tester) async {
      final r = Rig(user: null, available: false, local: const []);
      await r.pump(tester);
      expect(find.text('Belum ada riwayat'), findsOneWidget);
      expect(find.text(signInLabel), findsNothing);
    });

    testWidgets('mengetuk tombol memulai masuk dan kartu akun menggantikan banner', (tester) async {
      final r = Rig();
      r.account.userAfterSignIn = googleUser;
      await r.pump(tester);

      await tester.tap(find.text(signInLabel));
      await tester.pumpAndSettle();

      expect(r.account.signInCalls, 1);
      expect(find.text('Masuk sebagai Lionel'), findsOneWidget);
      expect(find.text(signInLabel), findsNothing);
      expect(find.text('Tersinkron'), findsOneWidget);
      expect(r.cloud.idsOf('google-1'), ['a', 'b'], reason: 'riwayat lokal dicadangkan');
    });

    testWidgets('sedang masuk: tombol "Memproses…" dan tidak bisa ditekan dua kali', (tester) async {
      final r = Rig();
      r.account.signInGate = Completer<void>();
      await r.pump(tester);

      await tester.tap(find.text(signInLabel));
      await tester.pump();
      expect(find.text('Memproses…'), findsOneWidget);

      await tester.tap(find.text('Memproses…'));
      await tester.pump();
      expect(r.account.signInCalls, 1);

      r.account.signInGate!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('gagal: pesan singkat (snackbar), tetap anonim, riwayat utuh', (tester) async {
      final r = Rig();
      r.account.signInOutcome = const GoogleSignInOutcome(GoogleSignInStatus.failed);
      await r.pump(tester);

      await tester.tap(find.text(signInLabel));
      await tester.pumpAndSettle();

      expect(find.text(signInFailedMessage), findsOneWidget);
      expect(find.text(signInLabel), findsOneWidget);
      expect(find.text('Botol A'), findsOneWidget);
    });

    testWidgets('dibatalkan: tanpa pesan apa pun', (tester) async {
      final r = Rig();
      r.account.signInOutcome = const GoogleSignInOutcome(GoogleSignInStatus.cancelled);
      await r.pump(tester);

      await tester.tap(find.text(signInLabel));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsNothing);
      expect(find.text(signInLabel), findsOneWidget);
    });

    testWidgets('teks privasi di bawah: hanya di perangkat', (tester) async {
      final r = Rig();
      await r.pump(tester);
      expect(find.text('Riwayat hanya disimpan di perangkat ini. Foto tidak pernah disimpan.'), findsOneWidget);
    });
  });

  group('sudah masuk', () {
    testWidgets('kartu akun: nama, status tersinkron, tombol keluar dan hapus akun', (tester) async {
      final r = Rig(user: googleUser);
      await r.pump(tester);

      expect(find.text('Masuk sebagai Lionel'), findsOneWidget);
      expect(find.text('Tersinkron'), findsOneWidget);
      expect(find.text('Keluar'), findsOneWidget);
      expect(find.text('Hapus akun dan data'), findsOneWidget);
      expect(find.text(signInLabel), findsNothing);
    });

    testWidgets('tanpa nama: memakai email; tanpa keduanya: "akun Google"', (tester) async {
      final r = Rig(user: const AccountInfo(uid: 'g', isAnonymous: false, email: 'a@b.test'));
      await r.pump(tester);
      expect(find.text('Masuk sebagai a@b.test'), findsOneWidget);
    });

    testWidgets('teks privasi di bawah: perangkat dan akun Google', (tester) async {
      final r = Rig(user: googleUser);
      await r.pump(tester);
      expect(
        find.text('Riwayat disimpan di perangkat ini dan di akun Google-mu. Foto tidak pernah disimpan.'),
        findsOneWidget,
      );
    });

    testWidgets('gagal sinkron: "Belum tersinkron" yang tenang, dan mengetuknya mencoba lagi', (tester) async {
      final r = Rig(user: googleUser);
      r.cloud.error = StateError('offline');
      await r.pump(tester);

      expect(find.text('Belum tersinkron. Ketuk untuk coba lagi'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing, reason: 'tidak ada galat yang mengganggu');
      expect(find.text('Botol A'), findsOneWidget, reason: 'local-first: riwayat tetap tampil');

      r.cloud.error = null;
      await tester.tap(find.text('Belum tersinkron. Ketuk untuk coba lagi'));
      await tester.pumpAndSettle();

      expect(find.text('Tersinkron'), findsOneWidget);
      expect(r.cloud.idsOf('google-1'), ['a', 'b']);
    });

    testWidgets('sedang sinkron: "Menyinkronkan…"', (tester) async {
      final r = Rig(user: googleUser);
      final gate = Completer<void>();
      r.cloud.gate = gate.future;
      await r.pump(tester);
      await tester.pump();

      expect(find.text('Menyinkronkan…'), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Tersinkron'), findsOneWidget);
    });
  });

  group('keluar', () {
    testWidgets('dialog: kotak "hapus riwayat di perangkat ini" tercentang secara bawaan', (tester) async {
      final r = Rig(user: googleUser);
      await r.pump(tester);

      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();

      expect(find.text('Keluar dari akun?'), findsOneWidget);
      expect(find.text('Hapus juga riwayat di perangkat ini'), findsOneWidget);
      expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value, isTrue);
    });

    testWidgets('keluar dengan bawaan: riwayat di perangkat hilang, cloud utuh, banner kembali', (tester) async {
      final r = Rig(user: googleUser);
      await r.pump(tester);

      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(TextButton, 'Keluar')));
      await tester.pumpAndSettle();

      expect(await r.localIds(), isEmpty);
      expect(r.cloud.idsOf('google-1'), ['a', 'b'], reason: 'data di cloud tidak disentuh');
      expect(find.text(signInLabel), findsOneWidget);
      expect(find.textContaining('Masuk sebagai'), findsNothing);
    });

    testWidgets('keluar tanpa menghapus data di perangkat: riwayat tetap ada', (tester) async {
      final r = Rig(user: googleUser);
      await r.pump(tester);

      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value, isFalse);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(TextButton, 'Keluar')));
      await tester.pumpAndSettle();

      expect(await r.localIds(), ['a', 'b']);
      expect(find.text('Botol A'), findsOneWidget);
      expect(find.text(signInLabel), findsOneWidget);
    });

    testWidgets('Batal: tidak terjadi apa-apa', (tester) async {
      final r = Rig(user: googleUser);
      await r.pump(tester);

      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(r.account.signOutCalls, 0);
      expect(find.text('Masuk sebagai Lionel'), findsOneWidget);
    });

    testWidgets('gagal keluar: pesan singkat dan data tidak dihapus', (tester) async {
      final r = Rig(user: googleUser);
      r.account.signOutError = StateError('jaringan');
      await r.pump(tester);

      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(TextButton, 'Keluar')));
      await tester.pumpAndSettle();

      expect(find.text(signOutFailedMessage), findsOneWidget);
      expect(await r.localIds(), ['a', 'b']);
      expect(find.text('Masuk sebagai Lionel'), findsOneWidget);
    });
  });

  group('hapus akun dan data', () {
    testWidgets('dialog menjelaskan akibatnya dengan jelas', (tester) async {
      final r = Rig(user: googleUser);
      await r.pump(tester);

      await tester.tap(find.text('Hapus akun dan data'));
      await tester.pumpAndSettle();

      expect(find.text('Hapus akun dan data?'), findsOneWidget);
      expect(find.textContaining('dihapus permanen'), findsOneWidget);
      expect(find.textContaining('tidak bisa dibatalkan'), findsOneWidget);
    });

    testWidgets('konfirmasi: cloud, akun, lalu data lokal terhapus; kembali ke mode anonim', (tester) async {
      final r = Rig(user: googleUser);
      await r.pump(tester);
      r.log.clear();

      await tester.tap(find.text('Hapus akun dan data'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
      await tester.pumpAndSettle();

      expect(r.log, ['deleteAll:google-1', 'deleteProfile:google-1', 'backend:delete']);
      expect(r.cloud.idsOf('google-1'), isEmpty);
      expect(await r.localIds(), isEmpty);
      expect(find.text('Belum ada riwayat'), findsOneWidget);
      expect(find.text(signInLabel), findsOneWidget, reason: 'mode anonim baru: bisa masuk lagi');
    });

    testWidgets('Batal: akun dan data utuh', (tester) async {
      final r = Rig(user: googleUser);
      await r.pump(tester);

      await tester.tap(find.text('Hapus akun dan data'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(r.account.deleteCalls, 0);
      expect(r.cloud.idsOf('google-1'), ['a', 'b']);
      expect(await r.localIds(), ['a', 'b']);
    });

    testWidgets('gagal: pesan singkat, tetap masuk, data lokal utuh', (tester) async {
      final r = Rig(user: googleUser);
      r.account.deleteError = StateError('x');
      await r.pump(tester);

      await tester.tap(find.text('Hapus akun dan data'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
      await tester.pumpAndSettle();

      expect(find.text(deleteFailedMessage), findsOneWidget);
      expect(find.text('Masuk sebagai Lionel'), findsOneWidget);
      expect(await r.localIds(), ['a', 'b']);
    });
  });

  group('Hapus riwayat (tombol lama) saat masuk Google', () {
    testWidgets('dialog menyebut akun Google, dan cloud ikut terhapus', (tester) async {
      final r = Rig(user: googleUser);
      await r.pump(tester);

      await tester.scrollUntilVisible(find.text('Hapus riwayat'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Hapus riwayat'));
      await tester.pumpAndSettle();
      expect(find.textContaining('dari akun Google-mu'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
      await tester.pumpAndSettle();

      expect(await r.localIds(), isEmpty);
      expect(r.cloud.idsOf('google-1'), isEmpty);
    });

    testWidgets('anonim: dialog lama tidak berubah dan cloud tidak disentuh', (tester) async {
      final r = Rig();
      await r.pump(tester);

      await tester.tap(find.text('Hapus riwayat'));
      await tester.pumpAndSettle();
      expect(find.text('Seluruh riwayat dan streak-mu akan dihapus dari perangkat ini. Tindakan ini tidak bisa dibatalkan.'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Hapus'));
      await tester.pumpAndSettle();

      expect(await r.localIds(), isEmpty);
      expect(r.cloud.log, isEmpty);
    });
  });

  group('tata letak', () {
    testWidgets('banner di 360 dp dengan font 2x: tidak overflow', (tester) async {
      final r = Rig(width: 360, scale: 2);
      await r.pump(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('kartu akun (status tertunda, nama panjang) di 360 dp dengan font 2x: tidak overflow', (tester) async {
      final r = Rig(
        user: AccountInfo(uid: 'g', isAnonymous: false, displayName: 'Nama Pengguna Yang Sangat Panjang Sekali ${'x' * 40}'),
        width: 360,
        scale: 2,
      );
      r.cloud.error = StateError('offline');
      await r.pump(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dialog keluar dan hapus di 360 dp dengan font 2x: tidak overflow', (tester) async {
      final r = Rig(user: googleUser, width: 360, scale: 2);
      await r.pump(tester);

      await tester.tap(find.text('Keluar'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Hapus akun dan data'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('keadaan kosong dengan banner di 360 dp dengan font 2x: tidak overflow', (tester) async {
      final r = Rig(local: const [], width: 360, scale: 2);
      await r.pump(tester);
      expect(tester.takeException(), isNull);
    });
  });
}
