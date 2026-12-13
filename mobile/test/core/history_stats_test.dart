import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/history_stats.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/history_entry.dart';

import '../helpers/fakes.dart';

// Patokan: "sekarang" = 13 Des 2026 10.00 WIB (03.00 UTC).
final now = DateTime.utc(2026, 12, 13, 3);

/// Entri pada [daysAgo] hari WIB sebelum hari ini, pada jam [wibHour] WIB.
HistoryEntry on(int daysAgo, {int wibHour = 10, WasteCategory category = WasteCategory.anorganik}) {
  // Tengah malam WIB hari ini = 12 Des 17:00 UTC.
  final todayMidnightWibInUtc = DateTime.utc(2026, 12, 12, 17);
  final utc = todayMidnightWibInUtc.subtract(Duration(days: daysAgo)).add(Duration(hours: wibHour));
  return testEntry(ts: utc, name: 'Benda $daysAgo-$wibHour', category: category);
}

void main() {
  group('tanpa riwayat', () {
    test('semuanya nol', () {
      final s = computeStats(const [], now);
      expect(s.total, 0);
      expect(s.today, 0);
      expect(s.currentStreak, 0);
      expect(s.longestStreak, 0);
      expect(s.byCategory, isEmpty);
    });
  });

  group('hitungan', () {
    test('total dan hari ini', () {
      final s = computeStats([on(0), on(0, wibHour: 15), on(1), on(5)], now);
      expect(s.total, 4);
      expect(s.today, 2);
    });

    test('per kategori', () {
      final s = computeStats([
        on(0, category: WasteCategory.organik),
        on(0, category: WasteCategory.organik, wibHour: 11),
        on(1, category: WasteCategory.b3),
        on(2),
      ], now);
      expect(s.countFor(WasteCategory.organik), 2);
      expect(s.countFor(WasteCategory.b3), 1);
      expect(s.countFor(WasteCategory.anorganik), 1);
      expect(s.countFor(WasteCategory.residu), 0);
    });

    test('urutan masukan tidak memengaruhi hasil', () {
      final entries = [on(3), on(0), on(1), on(2)];
      final a = computeStats(entries, now);
      final b = computeStats(entries.reversed, now);
      expect(a.currentStreak, b.currentStreak);
      expect(a.longestStreak, b.longestStreak);
      expect(a.total, b.total);
    });
  });

  group('streak saat ini', () {
    test('hanya hari ini → 1', () {
      expect(computeStats([on(0)], now).currentStreak, 1);
    });

    test('beberapa entri di hari yang sama dihitung satu hari', () {
      expect(computeStats([on(0), on(0, wibHour: 8), on(0, wibHour: 22)], now).currentStreak, 1);
    });

    test('hari ini, kemarin, dan lusa → 3', () {
      expect(computeStats([on(0), on(1), on(2)], now).currentStreak, 3);
    });

    test('hari ini kosong tetapi kemarin ada → streak kemarin tetap hidup', () {
      final s = computeStats([on(1), on(2), on(3)], now);
      expect(s.currentStreak, 3);
      expect(s.today, 0);
    });

    test('kemarin dan hari ini kosong → 0', () {
      expect(computeStats([on(2), on(3)], now).currentStreak, 0);
    });

    test('ada celah satu hari memutus streak', () {
      // hari ini, kemarin, (lusa kosong), 3 hari lalu
      expect(computeStats([on(0), on(1), on(3)], now).currentStreak, 2);
    });

    test('streak panjang 30 hari', () {
      final entries = [for (var i = 0; i < 30; i++) on(i)];
      final s = computeStats(entries, now);
      expect(s.currentStreak, 30);
      expect(s.longestStreak, 30);
    });
  });

  group('batas tengah malam WIB', () {
    test('23.59 WIB dan 00.00 WIB hari berikutnya adalah dua hari berbeda', () {
      // 12 Des 23.59 WIB = 12 Des 16.59 UTC ; 13 Des 00.00 WIB = 12 Des 17.00 UTC
      final lateYesterday = testEntry(id: 'a', ts: DateTime.utc(2026, 12, 12, 16, 59));
      final earlyToday = testEntry(id: 'b', ts: DateTime.utc(2026, 12, 12, 17, 0));
      final s = computeStats([lateYesterday, earlyToday], now);
      expect(s.currentStreak, 2);
      expect(s.today, 1);
    });

    test('00.10 WIB hari ini menghitung sebagai hari ini walau di UTC masih kemarin', () {
      final entry = testEntry(ts: DateTime.utc(2026, 12, 12, 17, 10)); // 13 Des 00.10 WIB
      final s = computeStats([entry], DateTime.utc(2026, 12, 12, 18)); // 13 Des 01.00 WIB
      expect(s.today, 1);
      expect(s.currentStreak, 1);
    });

    test('tepat sebelum tengah malam WIB masih hari yang sama', () {
      final entry = testEntry(ts: DateTime.utc(2026, 12, 13, 16, 59, 59)); // 13 Des 23.59.59 WIB
      final s = computeStats([entry], DateTime.utc(2026, 12, 13, 3)); // 13 Des 10.00 WIB
      expect(s.today, 1);
    });

    test('lewat tengah malam WIB tanpa entri baru: hari ini menjadi 0 tetapi streak bertahan', () {
      final entry = testEntry(ts: DateTime.utc(2026, 12, 13, 3)); // 13 Des 10.00 WIB
      final nextDayEarly = DateTime.utc(2026, 12, 13, 17, 30); // 14 Des 00.30 WIB
      final s = computeStats([entry], nextDayEarly);
      expect(s.today, 0);
      expect(s.currentStreak, 1, reason: 'kemarin ada entri, streak belum putus');
    });

    test('dua hari terlewat tanpa entri memutus streak', () {
      final entry = testEntry(ts: DateTime.utc(2026, 12, 13, 3));
      final twoDaysLater = DateTime.utc(2026, 12, 15, 3);
      expect(computeStats([entry], twoDaysLater).currentStreak, 0);
    });

    test('pergantian bulan dan tahun tetap berurutan', () {
      final dec31 = testEntry(id: 'd31', ts: DateTime.utc(2026, 12, 31, 3));
      final jan1 = testEntry(id: 'j1', ts: DateTime.utc(2027, 1, 1, 3));
      final s = computeStats([dec31, jan1], DateTime.utc(2027, 1, 1, 5));
      expect(s.currentStreak, 2);
      expect(s.longestStreak, 2);
    });
  });

  group('streak terpanjang', () {
    test('mengambil rangkaian terpanjang di masa lalu, bukan yang sekarang', () {
      // rangkaian 4 hari di masa lalu (10..13 hari lalu), lalu hari ini sendirian
      final entries = [on(0), on(10), on(11), on(12), on(13)];
      final s = computeStats(entries, now);
      expect(s.longestStreak, 4);
      expect(s.currentStreak, 1);
    });

    test('satu entri → 1', () {
      expect(computeStats([on(7)], now).longestStreak, 1);
    });

    test('dua rangkaian sama panjang → panjangnya', () {
      final s = computeStats([on(0), on(1), on(5), on(6)], now);
      expect(s.longestStreak, 2);
    });

    test('tidak pernah lebih kecil dari streak saat ini', () {
      final s = computeStats([on(0), on(1), on(2), on(9)], now);
      expect(s.longestStreak, greaterThanOrEqualTo(s.currentStreak));
    });
  });

  group('entri bertanggal di masa depan (jam perangkat bergeser)', () {
    test('tidak membuat crash dan tidak menambah streak saat ini', () {
      final future = testEntry(ts: DateTime.utc(2026, 12, 20, 3));
      final s = computeStats([future], now);
      expect(s.total, 1);
      expect(s.today, 0);
      expect(s.currentStreak, 0);
      expect(s.longestStreak, 1);
    });
  });
}
