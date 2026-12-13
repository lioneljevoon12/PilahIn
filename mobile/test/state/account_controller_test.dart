import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/services/account_service.dart';
import 'package:pilahin/state/account_controller.dart';
import 'package:pilahin/state/history_provider.dart';
import 'package:pilahin/state/price_providers.dart';
import 'package:pilahin/state/sync_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';
import '../helpers/sync_fakes.dart';

Future<void> settle([int ms = 40]) => Future<void>.delayed(Duration(milliseconds: ms));

class Rig {
  Rig({AccountInfo? user = googleUser, bool available = true}) {
    account = FakeAccountBackend(user: user, available: available, sharedLog: log);
    cloud = FakeCloudStore(log);
    repo = InMemoryHistoryRepository([entry('a'), entry('b', minutes: 1)]);
    container = ProviderContainer(
      overrides: [
        ...makeOverrides(history: repo),
        accountBackendProvider.overrideWithValue(account),
        cloudHistoryStoreProvider.overrideWithValue(cloud),
        syncTimeoutProvider.overrideWith((ref) => const Duration(seconds: 5)),
      ],
    );
  }

  /// Satu log untuk backend dan cloud, supaya urutan operasi lintas keduanya bisa diperiksa.
  final List<String> log = [];
  late final FakeAccountBackend account;
  late final FakeCloudStore cloud;
  late final InMemoryHistoryRepository repo;
  late final ProviderContainer container;

  AccountController get controller => container.read(accountProvider.notifier);
  AccountState get state => container.read(accountProvider);

  Future<void> start() async {
    container.read(accountProvider);
    container.read(syncControllerProvider);
    await settle();
    cloud.log.clear(); // abaikan sinkron awal; yang diperiksa adalah aksi pengguna
  }

  Future<List<String>> localIds() async => [for (final e in await container.read(historyProvider.future)) e.id];

  void dispose() {
    account.dispose();
    container.dispose();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('keadaan awal', () {
    test('mengikuti backend: tersedia, masuk dengan Google', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      expect(r.state.available, isTrue);
      expect(r.state.isGoogle, isTrue);
      expect(r.state.info!.label, 'Lionel');
    });

    test('anonim: tersedia tetapi belum masuk Google', () async {
      final r = Rig(user: anonUser);
      addTearDown(r.dispose);
      await r.start();
      expect(r.state.available, isTrue);
      expect(r.state.isGoogle, isFalse);
    });

    test('Firebase tidak tersedia: seluruh UI akun disembunyikan', () async {
      final r = Rig(user: null, available: false);
      addTearDown(r.dispose);
      await r.start();
      expect(r.state.available, isFalse);
      expect(r.state.info, isNull);
      expect(r.state.isGoogle, isFalse);
    });

    test('perubahan sesi dari backend diikuti', () async {
      final r = Rig(user: anonUser);
      addTearDown(r.dispose);
      await r.start();
      r.account.emit(googleUser);
      await settle();
      expect(r.state.isGoogle, isTrue);
      r.account.emit(null);
      await settle();
      expect(r.state.info, isNull);
    });

    test('label: nama, lalu email, lalu bawaan', () {
      expect(const AccountInfo(uid: 'u', isAnonymous: false, displayName: ' Ani ').label, 'Ani');
      expect(const AccountInfo(uid: 'u', isAnonymous: false, email: 'a@b.test').label, 'a@b.test');
      expect(const AccountInfo(uid: 'u', isAnonymous: false, displayName: '  ', email: '').label, 'akun Google');
    });
  });

  group('masuk dengan Google', () {
    test('berhasil: info diperbarui dan sinkron berjalan untuk akun itu', () async {
      final r = Rig(user: anonUser);
      addTearDown(r.dispose);
      r.account.userAfterSignIn = googleUser;
      await r.start();

      final ok = await r.controller.signInWithGoogle();
      await settle(80);

      expect(ok, isTrue);
      expect(r.state.isGoogle, isTrue);
      expect(r.state.busy, isFalse);
      expect(r.state.message, isNull);
      expect(r.cloud.idsOf('google-1'), ['a', 'b'], reason: 'riwayat lokal ikut tercadangkan');
    });

    test('dibatalkan: bukan galat, tanpa pesan, tetap anonim', () async {
      final r = Rig(user: anonUser);
      addTearDown(r.dispose);
      r.account.signInOutcome = const GoogleSignInOutcome(GoogleSignInStatus.cancelled);
      await r.start();

      final ok = await r.controller.signInWithGoogle();

      expect(ok, isFalse);
      expect(r.state.message, isNull);
      expect(r.state.isGoogle, isFalse);
      expect(r.state.busy, isFalse);
    });

    test('gagal: pesan jelas, tetap anonim, app tetap bisa dipakai', () async {
      final r = Rig(user: anonUser);
      addTearDown(r.dispose);
      r.account.signInOutcome = const GoogleSignInOutcome(GoogleSignInStatus.failed);
      await r.start();

      expect(await r.controller.signInWithGoogle(), isFalse);

      expect(r.state.message, signInFailedMessage);
      expect(r.state.isGoogle, isFalse);
      expect(await r.localIds(), ['a', 'b'], reason: 'riwayat lokal tidak terganggu');
      r.controller.clearMessage();
      expect(r.state.message, isNull);
    });

    test('akun Google yang sudah punya data: riwayat lokal digabung tanpa duplikat dan tanpa kehilangan', () async {
      final r = Rig(user: anonUser);
      addTearDown(r.dispose);
      r.account.userAfterSignIn = const AccountInfo(uid: 'google-lama', isAnonymous: false, displayName: 'Lama');
      r.account.signInOutcome = const GoogleSignInOutcome(GoogleSignInStatus.success, switchedToExistingAccount: true);
      r.cloud.seed('google-lama', [entry('lama-1', minutes: 500), entry('b', minutes: 1)]);
      await r.start();

      await r.controller.signInWithGoogle();
      await settle(80);

      expect(r.cloud.idsOf('google-lama'), ['a', 'b', 'lama-1']);
      expect(await r.localIds(), ['a', 'b', 'lama-1']);
    });

    test('ketukan ganda saat sedang masuk diabaikan', () async {
      final r = Rig(user: anonUser);
      addTearDown(r.dispose);
      r.account.signInGate = Completer<void>();
      await r.start();

      final first = r.controller.signInWithGoogle();
      await settle();
      expect(r.state.busy, isTrue);
      expect(await r.controller.signInWithGoogle(), isFalse);
      r.account.signInGate!.complete();
      await first;

      expect(r.account.signInCalls, 1);
    });
  });

  group('keluar', () {
    test('dengan hapus data lokal: riwayat di perangkat hilang, cloud TIDAK disentuh', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      expect(r.cloud.idsOf('google-1'), ['a', 'b']);

      final ok = await r.controller.signOut(clearLocalData: true);
      await settle();

      expect(ok, isTrue);
      expect(await r.localIds(), isEmpty);
      expect(r.cloud.idsOf('google-1'), ['a', 'b'], reason: 'data cloud tetap utuh untuk login berikutnya');
      expect(r.cloud.count('deleteAll'), 0);
      expect(r.state.isGoogle, isFalse);
    });

    test('sesi lama masih terlihat sesaat setelah keluar: data cloud TETAP tidak terhapus', () async {
      // Event ganti-sesi Firebase datang asinkron. Menghapus riwayat lokal tidak boleh bergantung
      // pada urutan itu: pagar syncToCloud:false-lah yang menjaga data akun.
      final r = Rig();
      addTearDown(r.dispose);
      r.account.emitOnSignOut = false;
      await r.start();
      expect(r.cloud.idsOf('google-1'), ['a', 'b']);

      await r.controller.signOut(clearLocalData: true);
      await settle();

      expect(r.state.isGoogle, isTrue, reason: 'keadaan basi: pengendali belum tahu sudah keluar');
      expect(await r.localIds(), isEmpty);
      expect(r.cloud.idsOf('google-1'), ['a', 'b'], reason: 'data akun di cloud harus tetap utuh');
      expect(r.cloud.count('deleteAll'), 0);
    });

    test('tanpa hapus data lokal: riwayat di perangkat dipertahankan', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();

      expect(await r.controller.signOut(clearLocalData: false), isTrue);
      await settle();

      expect(await r.localIds(), ['a', 'b']);
      expect(r.state.isGoogle, isFalse);
    });

    test('gagal keluar: riwayat tidak dihapus dan ada pesan', () async {
      final r = Rig();
      addTearDown(r.dispose);
      r.account.signOutError = StateError('jaringan');
      await r.start();

      expect(await r.controller.signOut(clearLocalData: true), isFalse);

      expect(r.state.message, signOutFailedMessage);
      expect(await r.localIds(), ['a', 'b'], reason: 'jangan menghapus lokal jika keluar tidak berhasil');
      expect(r.state.isGoogle, isTrue);
    });

    test('anonim tidak bisa "keluar"', () async {
      final r = Rig(user: anonUser);
      addTearDown(r.dispose);
      await r.start();
      expect(await r.controller.signOut(clearLocalData: true), isFalse);
      expect(r.account.signOutCalls, 0);
      expect(await r.localIds(), ['a', 'b']);
    });
  });

  group('hapus akun dan data', () {
    test('urutan: cloud dulu (selagi punya akses), baru akun, lalu data lokal', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      r.cloud.cities['google-1'] = 'bandung';
      r.log.clear();

      final ok = await r.controller.deleteAccount();

      expect(ok, isTrue);
      expect(r.log, ['deleteAll:google-1', 'deleteProfile:google-1', 'backend:delete']);
      expect(r.cloud.idsOf('google-1'), isEmpty);
      expect(r.cloud.profilesDeleted, contains('google-1'));
      expect(await r.localIds(), isEmpty);
      expect(r.container.read(cityProvider), 'surabaya', reason: 'kota kembali ke bawaan');
    });

    test('setelahnya kembali ke mode anonim baru dan tidak ada sinkron lagi', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();

      await r.controller.deleteAccount();
      await settle();

      expect(r.state.isGoogle, isFalse);
      expect(r.state.info!.uid, 'anon-baru');
      expect(r.container.read(syncControllerProvider).status, SyncStatus.off);
      expect(await flag(clearPendingKey), isNull);
    });

    test('gagal menghapus di cloud: akun TIDAK dihapus dan data lokal utuh', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      r.cloud.failOps.add('deleteAll');

      final ok = await r.controller.deleteAccount();

      expect(ok, isFalse);
      expect(r.account.deleteCalls, 0, reason: 'jangan menghapus akun sebelum datanya terhapus');
      expect(await r.localIds(), ['a', 'b']);
      expect(r.state.message, deleteFailedMessage);
      expect(r.state.isGoogle, isTrue);
      expect(r.state.busy, isFalse);
    });

    test('akun gagal dihapus: data lokal tetap utuh dan bisa dicoba lagi', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      r.account.deleteError = StateError('requires-recent-login');

      expect(await r.controller.deleteAccount(), isFalse);
      expect(await r.localIds(), ['a', 'b']);
      expect(r.state.message, deleteFailedMessage);

      r.account.deleteError = null;
      expect(await r.controller.deleteAccount(), isTrue, reason: 'percobaan ulang berhasil');
    });

    test('anonim tidak punya akun untuk dihapus', () async {
      final r = Rig(user: anonUser);
      addTearDown(r.dispose);
      await r.start();
      expect(await r.controller.deleteAccount(), isFalse);
      expect(r.account.deleteCalls, 0);
      expect(r.cloud.log, isEmpty);
    });

    test('hanya menghapus data milik uid sendiri', () async {
      final r = Rig();
      addTearDown(r.dispose);
      r.cloud.seed('orang-lain', [entry('x')]);
      await r.start();

      await r.controller.deleteAccount();

      expect(r.cloud.idsOf('orang-lain'), ['x']);
    });

    test('ketukan ganda saat sedang menghapus diabaikan', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      final gate = Completer<void>();
      r.cloud.gate = gate.future;

      final first = r.controller.deleteAccount();
      await settle();
      expect(r.state.busy, isTrue);
      expect(await r.controller.deleteAccount(), isFalse);
      gate.complete();
      await first;
      expect(r.account.deleteCalls, 1);
    });
  });
}

Future<bool?> flag(String key) async => (await SharedPreferences.getInstance()).getBool(key);
