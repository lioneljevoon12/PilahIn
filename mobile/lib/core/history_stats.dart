import '../models/enums.dart';
import '../models/history_entry.dart';
import 'jakarta_time.dart';

/// Ringkasan riwayat untuk layar Riwayat dan counter di beranda.
class HistoryStats {
  const HistoryStats({
    required this.total,
    required this.today,
    required this.byCategory,
    required this.currentStreak,
    required this.longestStreak,
  });

  /// Keadaan saat belum ada riwayat sama sekali.
  static const HistoryStats empty = HistoryStats(
    total: 0,
    today: 0,
    byCategory: {},
    currentStreak: 0,
    longestStreak: 0,
  );

  final int total;

  /// Jumlah entri pada tanggal WIB hari ini.
  final int today;
  final Map<WasteCategory, int> byCategory;

  /// Hari berturut-turut sampai hari ini (atau sampai kemarin, jika hari ini belum ada entri).
  final int currentStreak;
  final int longestStreak;

  int countFor(WasteCategory category) => byCategory[category] ?? 0;
}

/// Menghitung statistik dari [entries] pada saat [now]. Fungsi murni.
///
/// Streak: jumlah hari WIB berturut-turut yang punya minimal satu entri. Streak saat ini
/// berakhir di hari ini; jika hari ini belum ada entri, boleh berakhir di kemarin
/// (supaya streak tidak "putus" sebelum hari ini berakhir). Jika kemarin pun kosong, streak 0.
HistoryStats computeStats(Iterable<HistoryEntry> entries, DateTime now) {
  final perDay = <int, int>{};
  final byCategory = <WasteCategory, int>{};
  var total = 0;

  for (final entry in entries) {
    total++;
    final day = jakartaDayNumber(entry.timestamp);
    perDay[day] = (perDay[day] ?? 0) + 1;
    byCategory[entry.category] = (byCategory[entry.category] ?? 0) + 1;
  }

  if (total == 0) return HistoryStats.empty;

  final today = jakartaDayNumber(now);

  // Streak saat ini.
  var cursor = perDay.containsKey(today) ? today : today - 1;
  var current = 0;
  while (perDay.containsKey(cursor)) {
    current++;
    cursor--;
  }

  // Streak terpanjang sepanjang riwayat.
  final days = perDay.keys.toList()..sort();
  var longest = 0;
  var run = 0;
  int? previous;
  for (final day in days) {
    run = (previous != null && day == previous + 1) ? run + 1 : 1;
    if (run > longest) longest = run;
    previous = day;
  }

  return HistoryStats(
    total: total,
    today: perDay[today] ?? 0,
    byCategory: Map.unmodifiable(byCategory),
    currentStreak: current,
    longestStreak: longest,
  );
}
