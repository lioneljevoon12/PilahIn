import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/models/history_entry.dart';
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
  Rig({
    AccountInfo? user = googleUser,
    List<HistoryEntry> local = const [],
    this.timeout = const Duration(seconds: 5),
    bool available = true,
  })  : account = FakeAccountBackend(user: user, available: available),
        cloud = FakeCloudStore(),
        repo = InMemoryHistoryRepository(local) {
    container = ProviderContainer(
      overrides: [
        ...makeOverrides(history: repo),
        accountBackendProvider.overrideWithValue(account),
        cloudHistoryStoreProvider.overrideWithValue(cloud),
        syncTimeoutProvider.overrideWith((ref) => timeout),
      ],
    );
  }

  final FakeAccountBackend account;
  final FakeCloudStore cloud;
  final InMemoryHistoryRepository repo;
  final Duration timeout;
  late final ProviderContainer container;

  SyncController get sync => container.read(syncControllerProvider.notifier);
  SyncStatus get status => container.read(syncControllerProvider).status;
  HistoryNotifier get history => container.read(historyProvider.notifier);

  /// Menyalakan pengendali akun dan sinkron seperti saat app dibuka.
  Future<void> start() async {
    container.read(accountProvider);
    container.read(syncControllerProvider);
    await settle();
  }

  Future<List<String>> localIds() async => [for (final e in await container.read(historyProvider.future)) e.id];

  void dispose() {
    account.dispose();
    container.dispose();
  }
}

Future<bool?> flag(String key) async => (await SharedPreferences.getInstance()).getBool(key);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('tanpa login Google', () {
    test('identitas anonim: status off dan tidak ada operasi cloud', () async {
      final r = Rig(user: anonUser, local: [entry('a')]);
      addTearDown(r.dispose);
      await r.start();
      await r.history.add(entry('b', minutes: 1));
      await settle();
      expect(r.status, SyncStatus.off);
      expect(r.cloud.log, isEmpty);
    });

    test('Firebase tidak tersedia: status off dan tidak ada operasi cloud', () async {
      final r = Rig(user: null, available: false);
      addTearDown(r.dispose);
      await r.start();
      await r.history.add(entry('b'));
      await r.history.clear();
      await settle();
      expect(r.status, SyncStatus.off);
      expect(r.cloud.log, isEmpty);
    });

    test('mengganti kota tidak menyentuh cloud', () async {
      final r = Rig(user: anonUser);
      addTearDown(r.dispose);
      await r.start();
      await r.container.read(cityProvider.notifier).select('bandung');
      await settle();
      expect(r.cloud.log, isEmpty);
    });
  });

  group('sinkron saat app dibuka', () {
    test('sudah masuk Google: lokal dan cloud digabung, keduanya sama setelahnya', () async {
      final r = Rig(local: [entry('hp', minutes: 1)]);
      addTearDown(r.dispose);
      r.cloud.seed('google-1', [entry('cloud', minutes: 5)]);
      await r.start();

      expect(r.status, SyncStatus.synced);
      expect(await r.localIds(), ['hp', 'cloud']);
      expect(r.cloud.idsOf('google-1'), ['cloud', 'hp']);
    });

    test('gagal (offline): status "belum tersinkron", lokal utuh, tanpa galat', () async {
      final r = Rig(local: [entry('hp')]);
      addTearDown(r.dispose);
      r.cloud.error = StateError('offline');
      await r.start();

      expect(r.status, SyncStatus.pending);
      expect(await r.localIds(), ['hp']);
    });

    test('pulih setelah offline: sinkron ulang menyelesaikan semuanya', () async {
      final r = Rig(local: [entry('hp')]);
      addTearDown(r.dispose);
      r.cloud.error = StateError('offline');
      await r.start();
      expect(r.status, SyncStatus.pending);

      r.cloud.error = null;
      await r.sync.syncNow();
      expect(r.status, SyncStatus.synced);
      expect(r.cloud.idsOf('google-1'), ['hp']);
    });

    test('cloud menggantung: dibatasi waktu menjadi "belum tersinkron"', () async {
      final r = Rig(local: [entry('hp')], timeout: const Duration(milliseconds: 60));
      addTearDown(r.dispose);
      r.cloud.gate = Completer<void>().future;
      await r.start();
      await settle(200);
      expect(r.status, SyncStatus.pending);
      expect(await r.localIds(), ['hp']);
    });
  });

  group('entri baru', () {
    test('didorong sendiri tanpa membaca cloud', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      final fetchesBefore = r.cloud.count('fetch');

      await r.history.add(entry('baru', minutes: 1));
      await settle();

      expect(r.cloud.idsOf('google-1'), ['baru']);
      expect(r.cloud.count('fetch'), fetchesBefore, reason: 'hemat kuota baca');
      expect(r.status, SyncStatus.synced);
    });

    test('addAll (audit): semua entri didorong dalam satu penulisan', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      await r.history.addAll([entry('a', minutes: 1), entry('b', minutes: 2), entry('c', minutes: 3)]);
      await settle();
      expect(r.cloud.idsOf('google-1'), ['a', 'b', 'c']);
      expect(
        r.cloud.log.where((l) => l.startsWith('upsert')),
        ['upsert:google-1:a,b,c'],
        reason: 'satu penulisan untuk ketiganya; sinkron awal tidak menulis karena kedua sisi kosong',
      );
    });

    test('gagal mendorong: entri tetap di lokal dan status tertunda', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      r.cloud.failOps.add('upsert');

      await r.history.add(entry('baru', minutes: 1));
      await settle();

      expect(await r.localIds(), ['baru']);
      expect(r.status, SyncStatus.pending);
      expect(r.cloud.idsOf('google-1'), isEmpty);
    });

    test('entri baru saat status tertunda memicu sinkron penuh yang mengejar semuanya', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      r.cloud.failOps.add('upsert');
      await r.history.add(entry('lama', minutes: 5));
      await settle();
      expect(r.status, SyncStatus.pending);

      r.cloud.failOps.clear();
      await r.history.add(entry('baru', minutes: 1));
      await settle(80);

      expect(r.status, SyncStatus.synced);
      expect(r.cloud.idsOf('google-1'), ['baru', 'lama'], reason: 'yang tertunda ikut terkirim');
    });
  });

  group('menghapus riwayat', () {
    test('hapus di perangkat ikut menghapus di cloud', () async {
      final r = Rig(local: [entry('a'), entry('b', minutes: 1)]);
      addTearDown(r.dispose);
      await r.start();
      expect(r.cloud.idsOf('google-1'), ['a', 'b']);

      await r.history.clear();
      await settle();

      expect(await r.localIds(), isEmpty);
      expect(r.cloud.idsOf('google-1'), isEmpty);
    });

    test('clear(syncToCloud: false) tidak menyentuh cloud (dipakai saat keluar akun)', () async {
      final r = Rig(local: [entry('a')]);
      addTearDown(r.dispose);
      await r.start();
      final before = r.cloud.log.length;

      await r.history.clear(syncToCloud: false);
      await settle();

      expect(await r.localIds(), isEmpty);
      expect(r.cloud.idsOf('google-1'), ['a']);
      expect(r.cloud.log.length, before);
    });

    test('gagal menghapus di cloud: penanda disimpan dan data lama TIDAK hidup kembali', () async {
      final r = Rig(local: [entry('a'), entry('b', minutes: 1)]);
      addTearDown(r.dispose);
      await r.start();

      r.cloud.failOps.add('deleteAll');
      await r.history.clear();
      await settle();
      expect(await flag(clearPendingKey), isTrue);
      expect(r.status, SyncStatus.pending);
      expect(r.cloud.idsOf('google-1'), ['a', 'b'], reason: 'cloud belum terhapus');

      r.cloud.failOps.clear();
      r.cloud.log.clear();
      await r.sync.syncNow();

      // Penghapusan diselesaikan SEBELUM membaca, jadi data lama tidak ditarik kembali.
      expect(r.cloud.log.first, 'deleteAll:google-1');
      expect(await r.localIds(), isEmpty);
      expect(r.cloud.idsOf('google-1'), isEmpty);
      expect(await flag(clearPendingKey), isNull);
      expect(r.status, SyncStatus.synced);
    });

    test('entri baru setelah hapus yang tertunda tetap terkirim', () async {
      final r = Rig(local: [entry('a')]);
      addTearDown(r.dispose);
      await r.start();
      r.cloud.failOps.add('deleteAll');
      await r.history.clear();
      await settle();

      r.cloud.failOps.clear();
      await r.history.add(entry('setelah', minutes: 1));
      await settle(80);

      expect(r.cloud.idsOf('google-1'), ['setelah']);
      expect(await r.localIds(), ['setelah']);
    });
  });

  group('berganti akun', () {
    test('keluar: status off dan entri berikutnya tidak dikirim', () async {
      final r = Rig(local: [entry('a')]);
      addTearDown(r.dispose);
      await r.start();
      expect(r.status, SyncStatus.synced);

      r.account.emit(const AccountInfo(uid: 'anon-baru', isAnonymous: true));
      await settle();
      final before = r.cloud.log.length;
      await r.history.add(entry('setelah-keluar', minutes: 1));
      await settle();

      expect(r.status, SyncStatus.off);
      expect(r.cloud.log.length, before);
      expect(r.cloud.idsOf('google-1'), ['a']);
    });

    test('akun lain: riwayat lokal digabung ke akun itu dan akun lama tidak tersentuh', () async {
      final r = Rig(local: [entry('hp', minutes: 1)]);
      addTearDown(r.dispose);
      r.cloud.seed('google-2', [entry('akun2', minutes: 9)]);
      await r.start();

      r.account.emit(const AccountInfo(uid: 'google-2', isAnonymous: false, email: 'dua@example.test'));
      await settle(80);

      expect(r.cloud.idsOf('google-2'), ['akun2', 'hp']);
      expect(await r.localIds(), ['hp', 'akun2']);
      expect(r.cloud.idsOf('google-1'), ['hp'], reason: 'akun lama hanya berisi yang sudah ada sebelumnya');
    });

    test('keluar saat sinkron sedang berjalan: lokal tidak ditimpa data akun lama', () async {
      final r = Rig(local: [entry('hp', minutes: 1)]);
      addTearDown(r.dispose);
      final gate = Completer<void>();
      r.cloud.seed('google-1', [entry('cloud', minutes: 5)]);
      r.cloud.gate = gate.future;
      await r.start();
      expect(r.status, SyncStatus.syncing);

      r.account.emit(const AccountInfo(uid: 'anon-baru', isAnonymous: true));
      await settle();
      gate.complete();
      await settle(80);

      expect(await r.localIds(), ['hp'], reason: 'data akun yang sudah keluar tidak boleh masuk ke lokal');
      expect(r.status, SyncStatus.off);
    });

    test('dua pemicu bersamaan tidak menjalankan sinkron tumpang tindih', () async {
      final r = Rig(local: [entry('a')]);
      addTearDown(r.dispose);
      await r.start();
      r.cloud.log.clear();

      await Future.wait([r.sync.syncNow(), r.sync.syncNow(), r.sync.syncNow()]);
      await settle();

      expect(r.cloud.count('fetch'), lessThanOrEqualTo(2), reason: 'satu jalan + paling banyak satu ulangan');
      expect(r.status, SyncStatus.synced);
    });
  });

  group('pilihan kota', () {
    test('belum ada profil: kota lokal dipublikasikan', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      expect(r.cloud.cities['google-1'], 'surabaya');
    });

    test('kota dari cloud dipakai bila lokal tidak berubah saat offline', () async {
      final r = Rig();
      addTearDown(r.dispose);
      r.cloud.cities['google-1'] = 'bandung';
      await r.start();

      expect(r.container.read(cityProvider), 'bandung');
      expect(r.cloud.cities['google-1'], 'bandung');
    });

    test('memilih kota saat masuk Google ikut dikirim', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      await r.container.read(cityProvider.notifier).select('bandung');
      await settle();
      expect(r.cloud.cities['google-1'], 'bandung');
    });

    test('kota diubah saat cloud gagal: penanda disimpan lalu kota LOKAL yang menang pada sinkron berikutnya', () async {
      final r = Rig();
      addTearDown(r.dispose);
      r.cloud.cities['google-1'] = 'surabaya';
      await r.start();

      r.cloud.failOps.add('setCity');
      await r.container.read(cityProvider.notifier).select('bandung');
      await settle();
      expect(await flag(cityDirtyKey), isTrue);
      expect(r.status, SyncStatus.pending);

      r.cloud.failOps.clear();
      await r.sync.syncNow();

      expect(r.container.read(cityProvider), 'bandung', reason: 'pilihan lokal tidak ditimpa kota cloud yang lama');
      expect(r.cloud.cities['google-1'], 'bandung');
      expect(await flag(cityDirtyKey), isNull);
    });

    test('kota dari cloud tidak dikirim balik (tidak ada pantulan)', () async {
      final r = Rig();
      addTearDown(r.dispose);
      r.cloud.cities['google-1'] = 'bandung';
      await r.start();
      expect(r.cloud.log.where((l) => l.startsWith('setCity')), isEmpty);
    });
  });

  group('forgetPending', () {
    test('membuang penanda dan mengembalikan status off', () async {
      final r = Rig();
      addTearDown(r.dispose);
      await r.start();
      r.cloud.failOps.addAll({'deleteAll', 'setCity'});
      await r.history.clear();
      await r.container.read(cityProvider.notifier).select('bandung');
      await settle();
      expect(await flag(clearPendingKey), isTrue);

      r.sync.forgetPending();
      await settle();

      expect(await flag(clearPendingKey), isNull);
      expect(await flag(cityDirtyKey), isNull);
      expect(r.status, SyncStatus.off);
    });
  });
}
