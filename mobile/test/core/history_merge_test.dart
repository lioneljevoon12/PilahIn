import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/history_merge.dart';

import '../helpers/sync_fakes.dart';

void main() {
  group('mergeHistory', () {
    test('gabungan tanpa duplikat berdasarkan id', () {
      final merged = mergeHistory(
        [entry('a', minutes: 1), entry('b', minutes: 2)],
        [entry('b', minutes: 2), entry('c', minutes: 3)],
      );
      expect(merged.map((e) => e.id), ['a', 'b', 'c']);
    });

    test('terbaru dulu', () {
      final merged = mergeHistory(
        [entry('lama', minutes: 100), entry('baru', minutes: 1)],
        [entry('tengah', minutes: 50)],
      );
      expect(merged.map((e) => e.id), ['baru', 'tengah', 'lama']);
    });

    test('entri dengan id sama: salinan lokal yang dipertahankan', () {
      final merged = mergeHistory(
        [entry('a', name: 'Lokal')],
        [entry('a', name: 'Cloud')],
      );
      expect(merged.single.itemName, 'Lokal');
    });

    test('hasil tidak bergantung pada urutan masukan', () {
      final a = [for (var i = 0; i < 30; i++) entry('l$i', minutes: i * 3)];
      final b = [for (var i = 0; i < 30; i++) entry('r$i', minutes: i * 3 + 1)];
      final one = mergeHistory(a, b).map((e) => e.id).toList();
      final two = mergeHistory(b.reversed, a.reversed).map((e) => e.id).toList();
      expect(two, one);
    });

    test('waktu sama diurutkan stabil menurut id', () {
      final merged = mergeHistory([entry('a'), entry('c')], [entry('b'), entry('d')]);
      expect(merged.map((e) => e.id), ['d', 'c', 'b', 'a']);
      final again = mergeHistory([entry('d'), entry('b')], [entry('c'), entry('a')]);
      expect(again.map((e) => e.id), ['d', 'c', 'b', 'a']);
    });

    test('dipotong ke 200 entri TERBARU', () {
      final local = [for (var i = 0; i < 150; i++) entry('l$i', minutes: i * 2)];
      final remote = [for (var i = 0; i < 150; i++) entry('r$i', minutes: i * 2 + 1)];
      final merged = mergeHistory(local, remote);
      expect(merged.length, 200);
      // entri tertua (menit terbesar) yang terbuang
      expect(merged.first.id, 'l0');
      final oldestKept = merged.last.timestamp;
      final all = [...local, ...remote]..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      expect(oldestKept, all[199].timestamp);
      expect(merged.any((e) => e.id == 'r149'), isFalse);
    });

    test('batas dapat diubah', () {
      final merged = mergeHistory([entry('a', minutes: 1), entry('b', minutes: 2), entry('c', minutes: 3)], [], max: 2);
      expect(merged.map((e) => e.id), ['a', 'b']);
    });

    test('kosong: salah satu atau keduanya', () {
      expect(mergeHistory([], []), isEmpty);
      expect(mergeHistory([entry('a')], []).map((e) => e.id), ['a']);
      expect(mergeHistory([], [entry('a')]).map((e) => e.id), ['a']);
    });

    test('masukan tidak diubah', () {
      final local = [entry('b', minutes: 5), entry('a', minutes: 1)];
      final remote = [entry('c', minutes: 3)];
      mergeHistory(local, remote);
      expect(local.map((e) => e.id), ['b', 'a']);
      expect(remote.map((e) => e.id), ['c']);
    });

    test('kasus credential-already-in-use: riwayat lokal digabung ke akun yang ada tanpa kehilangan', () {
      final anonymousLocal = [entry('hp-1', minutes: 1), entry('hp-2', minutes: 2)];
      final existingAccount = [entry('lama-1', minutes: 500), entry('lama-2', minutes: 600), entry('hp-2', minutes: 2)];
      final merged = mergeHistory(anonymousLocal, existingAccount);
      expect(merged.map((e) => e.id).toSet(), {'hp-1', 'hp-2', 'lama-1', 'lama-2'});
      expect(merged.length, 4, reason: 'hp-2 tidak ganda');
    });
  });
}
