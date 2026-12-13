import '../models/enums.dart';
import '../models/history_entry.dart';
import '../models/material_price.dart';

/// Perhitungan perkiraan nilai sampah. Semuanya fungsi murni.
///
/// Semua angka harga dan berat berasal dari [MaterialPrice] (data server); di sini hanya rumus.

/// Harga tengah per kg: rata-rata harga terendah dan tertinggi.
double midPricePerKg(MaterialPrice price) => (price.minPerKg + price.maxPerKg) / 2;

/// Berapa benda tipikal dalam 1 kg. `null` jika berat satu benda belum diketahui.
/// Dibulatkan ke bilangan bulat terdekat dan paling sedikit 1.
int? itemsPerKg(MaterialPrice price) {
  final weight = price.weightGPerItem;
  if (weight == null) return null;
  final count = (1000 / weight).round();
  return count < 1 ? 1 : count;
}

/// Perkiraan nilai satu benda tipikal (Rupiah) = berat × harga tengah. `null` tanpa berat.
double? valuePerItem(MaterialPrice price) {
  final weight = price.weightGPerItem;
  if (weight == null) return null;
  return midPricePerKg(price) * weight / 1000;
}

/// "Rp 12.500". Dibulatkan ke Rupiah terdekat; nilai positif yang terlalu kecil tampil "< Rp 1".
String formatRupiah(double value) {
  if (!value.isFinite || value <= 0) return 'Rp 0';
  final rounded = value.round();
  if (rounded == 0) return '< Rp 1';
  return 'Rp ${_groupThousands(rounded)}';
}

/// "Rp 1.500–3.700", atau "Rp 2.000" jika min dan max sama setelah dibulatkan.
String formatRupiahRange(double min, double max) {
  final lo = min.round();
  final hi = max.round();
  if (lo == hi) return formatRupiah(min);
  return 'Rp ${_groupThousands(lo)}–${_groupThousands(hi)}';
}

String _groupThousands(int n) {
  final digits = n.toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write('.');
    out.write(digits[i]);
  }
  return out.toString();
}

/// Hasil perhitungan tabungan sampah.
class Savings {
  const Savings({required this.totalRupiah, required this.countedItems, required this.skippedItems});

  static const Savings empty = Savings(totalRupiah: 0, countedItems: 0, skippedItems: 0);

  /// Perkiraan total nilai (Rupiah) dari benda yang bisa dihitung.
  final double totalRupiah;

  /// Banyak benda yang ikut dihitung.
  final int countedItems;

  /// Banyak benda yang punya bahan tetapi belum bisa dihitung (belum ada harga atau berat).
  final int skippedItems;
}

/// Menjumlahkan perkiraan nilai riwayat memakai tabel harga terbaru.
///
/// - Benda dengan bahan yang punya harga **dan** berat tipikal ikut dihitung.
/// - Benda dengan bahan tetapi tanpa harga atau berat dihitung sebagai [Savings.skippedItems].
/// - Benda tanpa bahan (organik, B3, residu, dan seterusnya) diabaikan sepenuhnya: memang tidak
///   bernilai jual, jadi bukan "belum dihitung".
Savings computeSavings(Iterable<HistoryEntry> entries, Map<WasteMaterial, MaterialPrice> prices) {
  var total = 0.0;
  var counted = 0;
  var skipped = 0;

  for (final entry in entries) {
    if (entry.material == WasteMaterial.none) continue;
    final price = prices[entry.material];
    final value = price == null ? null : valuePerItem(price);
    if (value == null) {
      skipped++;
    } else {
      total += value;
      counted++;
    }
  }

  return Savings(totalRupiah: total, countedItems: counted, skippedItems: skipped);
}
