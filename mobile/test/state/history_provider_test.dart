import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/history_entry.dart';
import 'package:pilahin/state/history_provider.dart';

import '../helpers/fakes.dart';

void main() {
  test('memuat riwayat yang sudah tersimpan', () async {
    final repo = InMemoryHistoryRepository([testEntry(id: 'a'), testEntry(id: 'b')]);
    final c = makeContainer(history: repo);
    addTearDown(c.dispose);

    final entries = await c.read(historyProvider.future);
    expect(entries.map((e) => e.id), ['a', 'b']);
  });

  test('add menaruh entri baru di paling atas dan menyimpannya', () async {
    final repo = InMemoryHistoryRepository([testEntry(id: 'lama')]);
    final c = makeContainer(history: repo);
    addTearDown(c.dispose);
    await c.read(historyProvider.future);

    await c.read(historyProvider.notifier).add(testEntry(id: 'baru'));

    expect(c.read(historyProvider).value!.map((e) => e.id), ['baru', 'lama']);
    expect(repo.stored.map((e) => e.id), ['baru', 'lama']);
    expect(repo.saveCalls, 1);
  });

  test('add sebelum riwayat selesai dimuat tidak menghilangkan data lama', () async {
    final repo = InMemoryHistoryRepository([testEntry(id: 'lama')]);
    final c = makeContainer(history: repo);
    addTearDown(c.dispose);

    // Sengaja tidak menunggu provider selesai dimuat.
    await c.read(historyProvider.notifier).add(testEntry(id: 'baru'));

    expect(repo.stored.map((e) => e.id), ['baru', 'lama']);
  });

  test('dipotong ke $maxHistoryEntries entri, yang terlama dibuang', () async {
    final initial = [for (var i = 0; i < maxHistoryEntries; i++) testEntry(id: 'e$i')];
    final repo = InMemoryHistoryRepository(initial);
    final c = makeContainer(history: repo);
    addTearDown(c.dispose);
    await c.read(historyProvider.future);

    await c.read(historyProvider.notifier).add(testEntry(id: 'terbaru'));

    final entries = c.read(historyProvider).value!;
    expect(entries.length, maxHistoryEntries);
    expect(entries.first.id, 'terbaru');
    expect(entries.map((e) => e.id), isNot(contains('e${maxHistoryEntries - 1}')),
        reason: 'entri terlama harus terbuang');
    expect(repo.stored.length, maxHistoryEntries);
  });

  test('batas tepat 200', () {
    expect(maxHistoryEntries, 200);
  });

  test('clear mengosongkan daftar dan penyimpanan', () async {
    final repo = InMemoryHistoryRepository([testEntry(id: 'a'), testEntry(id: 'b')]);
    final c = makeContainer(history: repo);
    addTearDown(c.dispose);
    await c.read(historyProvider.future);

    await c.read(historyProvider.notifier).clear();

    expect(c.read(historyProvider).value, isEmpty);
    expect(repo.stored, isEmpty);
    expect(repo.clearCalls, 1);
  });

  group('kegagalan penyimpanan tidak menjatuhkan app', () {
    test('gagal memuat → daftar kosong', () async {
      final repo = InMemoryHistoryRepository([testEntry(id: 'a')])..failLoad = true;
      final c = makeContainer(history: repo);
      addTearDown(c.dispose);

      expect(await c.read(historyProvider.future), isEmpty);
      expect(c.read(historyProvider), isNot(isA<AsyncError<List<HistoryEntry>>>()));
    });

    test('gagal menyimpan → daftar di memori tetap benar dan tidak melempar', () async {
      final repo = InMemoryHistoryRepository()..failSave = true;
      final c = makeContainer(history: repo);
      addTearDown(c.dispose);
      await c.read(historyProvider.future);

      await c.read(historyProvider.notifier).add(testEntry(id: 'a'));

      expect(c.read(historyProvider).value!.map((e) => e.id), ['a']);
      expect(c.read(historyProvider), isNot(isA<AsyncError<List<HistoryEntry>>>()));
    });

    test('gagal menghapus → daftar di memori tetap kosong dan tidak melempar', () async {
      final repo = InMemoryHistoryRepository([testEntry(id: 'a')])..failClear = true;
      final c = makeContainer(history: repo);
      addTearDown(c.dispose);
      await c.read(historyProvider.future);

      await c.read(historyProvider.notifier).clear();

      expect(c.read(historyProvider).value, isEmpty);
    });
  });

  group('statsProvider', () {
    test('kosong sebelum dimuat dan tidak melempar', () {
      final c = makeContainer();
      addTearDown(c.dispose);
      final stats = c.read(statsProvider);
      expect(stats.total, 0);
      expect(stats.today, 0);
    });

    test('mengikuti riwayat dan jam yang disuntikkan', () async {
      final now = DateTime.utc(2026, 12, 13, 3); // 13 Des 10.00 WIB
      final repo = InMemoryHistoryRepository([
        testEntry(id: 'a', ts: now),
        testEntry(id: 'b', ts: now.subtract(const Duration(days: 1))),
        testEntry(id: 'c', ts: now.subtract(const Duration(days: 5)), category: WasteCategory.b3),
      ]);
      final c = makeContainer(history: repo, now: now);
      addTearDown(c.dispose);
      await c.read(historyProvider.future);

      final stats = c.read(statsProvider);
      expect(stats.total, 3);
      expect(stats.today, 1);
      expect(stats.currentStreak, 2);
      expect(stats.countFor(WasteCategory.b3), 1);
    });

    test('berubah saat entri ditambah', () async {
      final now = DateTime.utc(2026, 12, 13, 3);
      final c = makeContainer(now: now);
      addTearDown(c.dispose);
      await c.read(historyProvider.future);
      expect(c.read(statsProvider).today, 0);

      await c.read(historyProvider.notifier).add(testEntry(ts: now));
      expect(c.read(statsProvider).today, 1);
      expect(c.read(statsProvider).currentStreak, 1);
    });
  });
}
