import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/jakarta_time.dart';

void main() {
  group('jakartaDayNumber', () {
    test('1970-01-01 00:00 WIB (= 1969-12-31 17:00 UTC) adalah hari 0', () {
      expect(jakartaDayNumber(DateTime.utc(1969, 12, 31, 17)), 0);
    });

    test('pergantian hari terjadi pukul 17:00 UTC (tengah malam WIB)', () {
      final before = jakartaDayNumber(DateTime.utc(2026, 12, 13, 16, 59, 59));
      final after = jakartaDayNumber(DateTime.utc(2026, 12, 13, 17, 0, 0));
      expect(after, before + 1);
    });

    test('sepanjang satu hari WIB nomornya sama', () {
      // 13 Des 2026 00:00 WIB = 12 Des 17:00 UTC; 13 Des 23:59 WIB = 13 Des 16:59 UTC.
      final start = jakartaDayNumber(DateTime.utc(2026, 12, 12, 17, 0, 0));
      final end = jakartaDayNumber(DateTime.utc(2026, 12, 13, 16, 59, 59));
      expect(end, start);
    });

    test('zona waktu objek DateTime tidak memengaruhi hasil (lokal vs UTC)', () {
      final utc = DateTime.utc(2026, 12, 13, 20, 30);
      expect(jakartaDayNumber(utc.toLocal()), jakartaDayNumber(utc));
    });

    test('hari berurutan menaikkan nomor tepat satu', () {
      final a = jakartaDayNumber(DateTime.utc(2026, 1, 31, 5));
      final b = jakartaDayNumber(DateTime.utc(2026, 2, 1, 5));
      final c = jakartaDayNumber(DateTime.utc(2026, 3, 1, 5));
      expect(b, a + 1);
      expect(c, b + 28); // Februari 2026 punya 28 hari
    });
  });

  group('jakartaWallClock', () {
    test('jam dinding WIB = UTC + 7', () {
      final wall = jakartaWallClock(DateTime.utc(2026, 12, 13, 3, 42));
      expect([wall.year, wall.month, wall.day, wall.hour, wall.minute], [2026, 12, 13, 10, 42]);
    });

    test('melewati tengah malam menggeser tanggal', () {
      final wall = jakartaWallClock(DateTime.utc(2026, 12, 31, 18, 5));
      expect([wall.year, wall.month, wall.day, wall.hour, wall.minute], [2027, 1, 1, 1, 5]);
    });
  });

  group('formatJakartaDateTime', () {
    final now = DateTime.utc(2026, 12, 13, 3, 0); // 13 Des 2026 10.00 WIB

    test('hari ini', () {
      expect(formatJakartaDateTime(DateTime.utc(2026, 12, 13, 2, 5), now: now), 'Hari ini, 09.05');
    });

    test('kemarin', () {
      expect(formatJakartaDateTime(DateTime.utc(2026, 12, 12, 3, 42), now: now), 'Kemarin, 10.42');
    });

    test('lebih lama memakai tanggal dan nama bulan Indonesia', () {
      expect(formatJakartaDateTime(DateTime.utc(2026, 12, 10, 3, 42), now: now), '10 Des 2026, 10.42');
      expect(formatJakartaDateTime(DateTime.utc(2026, 5, 2, 3, 0), now: now), '2 Mei 2026, 10.00');
      expect(formatJakartaDateTime(DateTime.utc(2026, 8, 17, 3, 0), now: now), '17 Agu 2026, 10.00');
    });

    test('"hari ini" menurut WIB, bukan UTC: 00.30 WIB masih hari ini walau UTC kemarin', () {
      final nowEarly = DateTime.utc(2026, 12, 12, 17, 30); // 13 Des 00.30 WIB
      expect(
        formatJakartaDateTime(DateTime.utc(2026, 12, 12, 17, 10), now: nowEarly),
        'Hari ini, 00.10',
      );
    });

    test('semua bulan terbaca benar', () {
      const expected = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
      final farNow = DateTime.utc(2030, 1, 1);
      for (var m = 1; m <= 12; m++) {
        final text = formatJakartaDateTime(DateTime.utc(2026, m, 15, 3), now: farNow);
        expect(text, '15 ${expected[m - 1]} 2026, 10.00');
      }
    });
  });
}
