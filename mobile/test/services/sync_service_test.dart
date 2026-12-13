import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/services/sync_service.dart';

import '../helpers/sync_fakes.dart';

void main() {
  const uid = 'u1';

  group('reconcile', () {
    test('cloud kosong: seluruh riwayat lokal didorong', () async {
      final cloud = FakeCloudStore();
      final merged = await SyncService(cloud).reconcile(uid, [entry('a', minutes: 1), entry('b', minutes: 2)]);
      expect(merged.map((e) => e.id), ['a', 'b']);
      expect(cloud.idsOf(uid), ['a', 'b']);
    });

    test('lokal kosong: riwayat cloud dikembalikan dan tidak ada yang ditulis', () async {
      final cloud = FakeCloudStore()..seed(uid, [entry('a', minutes: 1), entry('b', minutes: 2)]);
      final merged = await SyncService(cloud).reconcile(uid, []);
      expect(merged.map((e) => e.id), ['a', 'b']);
      expect(cloud.count('upsert'), 0);
      expect(cloud.count('delete'), 0);
    });

    test('hanya entri yang belum ada di cloud yang didorong', () async {
      final cloud = FakeCloudStore()..seed(uid, [entry('a', minutes: 1)]);
      await SyncService(cloud).reconcile(uid, [entry('a', minutes: 1), entry('b', minutes: 2)]);
      expect(cloud.log.where((l) => l.startsWith('upsert')), ['upsert:u1:b']);
    });

    test('sudah sama: tidak ada penulisan sama sekali', () async {
      final cloud = FakeCloudStore()..seed(uid, [entry('a', minutes: 1), entry('b', minutes: 2)]);
      await SyncService(cloud).reconcile(uid, [entry('a', minutes: 1), entry('b', minutes: 2)]);
      expect(cloud.log, ['fetch:u1']);
    });

    test('gabungan dari dua sisi, tanpa duplikat, dan cloud disamakan', () async {
      final cloud = FakeCloudStore()..seed(uid, [entry('c', minutes: 3), entry('d', minutes: 4)]);
      final merged = await SyncService(cloud).reconcile(uid, [entry('a', minutes: 1), entry('d', minutes: 4)]);
      expect(merged.map((e) => e.id), ['a', 'c', 'd']);
      expect(cloud.idsOf(uid), ['a', 'c', 'd']);
    });

    test('lebih dari 200: yang terlama dipotong dan dihapus dari cloud', () async {
      final cloud = FakeCloudStore()
        ..seed(uid, [for (var i = 0; i < 150; i++) entry('r$i', minutes: 1000 + i)]);
      final local = [for (var i = 0; i < 100; i++) entry('l$i', minutes: i)];
      final merged = await SyncService(cloud).reconcile(uid, local);

      expect(merged.length, 200);
      expect(cloud.of(uid).length, 200, reason: 'cloud ikut dipotong ke 200');
      expect(merged.map((e) => e.id).toSet(), cloud.of(uid).keys.toSet());
      // 100 lokal (terbaru) + 100 cloud terbaru; 50 cloud tertua terbuang
      expect(cloud.of(uid).containsKey('r149'), isFalse);
      expect(cloud.of(uid).containsKey('r0'), isTrue);
    });

    test('gagal membaca cloud: melempar dan tidak menulis apa pun', () async {
      final cloud = FakeCloudStore()..error = StateError('offline');
      await expectLater(SyncService(cloud).reconcile(uid, [entry('a')]), throwsStateError);
      expect(cloud.count('upsert'), 0);
      expect(cloud.count('delete'), 0);
    });

    test('hanya menyentuh data uid sendiri', () async {
      final cloud = FakeCloudStore()
        ..seed('u1', [entry('mine')])
        ..seed('u2', [entry('orang-lain')]);
      await SyncService(cloud).reconcile('u1', [entry('baru', minutes: 1)]);
      expect(cloud.idsOf('u2'), ['orang-lain']);
      expect(cloud.idsOf('u1'), ['baru', 'mine']);
    });
  });

  group('push dan clearAll', () {
    test('push mendorong tanpa membaca (hemat kuota baca)', () async {
      final cloud = FakeCloudStore();
      await SyncService(cloud).push(uid, [entry('a'), entry('b')]);
      expect(cloud.log, ['upsert:u1:a,b']);
    });

    test('push kosong tidak memanggil cloud', () async {
      final cloud = FakeCloudStore();
      await SyncService(cloud).push(uid, []);
      expect(cloud.log, isEmpty);
    });

    test('clearAll menghapus semua riwayat uid itu saja', () async {
      final cloud = FakeCloudStore()
        ..seed('u1', [entry('a'), entry('b')])
        ..seed('u2', [entry('x')]);
      await SyncService(cloud).clearAll('u1');
      expect(cloud.idsOf('u1'), isEmpty);
      expect(cloud.idsOf('u2'), ['x']);
    });
  });
}
