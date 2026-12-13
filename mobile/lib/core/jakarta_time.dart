/// Waktu WIB (Asia/Jakarta, UTC+7, tanpa waktu musim panas).
///
/// Streak dan "hari ini" dihitung menurut kalender WIB, **bukan** zona waktu perangkat,
/// supaya hasilnya sama di mana pun HP itu berada.
const Duration jakartaOffset = Duration(hours: 7);

const int _millisPerDay = 24 * 60 * 60 * 1000;

const List<String> _monthShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

/// Waktu dinding WIB. Objek hasilnya bertanda UTC, tetapi `hour`, `day`, dan seterusnya
/// berisi jam dinding WIB.
DateTime jakartaWallClock(DateTime instant) => instant.toUtc().add(jakartaOffset);

/// Nomor hari menurut kalender WIB (jumlah hari sejak 1970-01-01 WIB).
/// Dua waktu yang jatuh di tanggal WIB yang sama punya nomor yang sama.
int jakartaDayNumber(DateTime instant) {
  final shifted = instant.toUtc().millisecondsSinceEpoch + jakartaOffset.inMilliseconds;
  return (shifted / _millisPerDay).floor();
}

String _two(int n) => n.toString().padLeft(2, '0');

/// "Hari ini, 10.42", "Kemarin, 09.05", atau "13 Des 2026, 10.42" (semuanya WIB).
String formatJakartaDateTime(DateTime instant, {required DateTime now}) {
  final wall = jakartaWallClock(instant);
  final time = '${_two(wall.hour)}.${_two(wall.minute)}';

  final diff = jakartaDayNumber(now) - jakartaDayNumber(instant);
  if (diff == 0) return 'Hari ini, $time';
  if (diff == 1) return 'Kemarin, $time';
  return '${wall.day} ${_monthShort[wall.month - 1]} ${wall.year}, $time';
}

/// "10 Des 2026" menurut kalender WIB.
String formatJakartaDate(DateTime instant) {
  final wall = jakartaWallClock(instant);
  return '${wall.day} ${_monthShort[wall.month - 1]} ${wall.year}';
}
