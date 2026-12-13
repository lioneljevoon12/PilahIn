import '../models/classification_result.dart';
import '../models/enums.dart';
import 'category_meta.dart';
import 'history_stats.dart';
import 'value_estimate.dart';

/// Pencarian "titik terdekat" untuk satu kategori: label tombol dan kata kunci Maps.
class NearbySearch {
  const NearbySearch({required this.label, required this.query});

  final String label;
  final String query;

  /// Tautan pencarian Google Maps. Dibuka lewat `url_launcher`; **tanpa izin lokasi**: Maps
  /// sendiri yang menentukan lokasi pengguna.
  Uri get uri => Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': query});
}

/// Pencarian terdekat yang masuk akal untuk [category], atau `null` bila tidak ada.
///
/// Hanya anorganik (bank sampah) dan B3 (titik pengumpulan limbah B3). Organik dan residu tidak
/// punya tujuan khusus, jadi tombolnya tidak ditampilkan.
NearbySearch? nearbySearchFor(WasteCategory category) {
  switch (category) {
    case WasteCategory.anorganik:
      return const NearbySearch(label: 'Cari bank sampah terdekat', query: 'bank sampah');
    case WasteCategory.b3:
      return const NearbySearch(
        label: 'Cari titik pengumpulan B3 terdekat',
        query: 'dropbox e-waste pengumpulan limbah B3',
      );
    case WasteCategory.organik:
    case WasteCategory.residu:
    case WasteCategory.tidakYakin:
      return null;
  }
}

/// Teks untuk dibagikan dari satu hasil. **Tanpa foto**, hanya ringkasan teks.
String resultShareText(ClassificationResult result) {
  final label = categoryMeta[result.category]!.label;
  final buffer = StringBuffer()
    ..writeln('Aku baru memilah: ${result.itemName}')
    ..writeln('Kategori: $label');

  if (result.disposalSteps.isNotEmpty) {
    buffer.writeln('Cara membuang: ${result.disposalSteps.first}');
  }
  buffer.write('Dipilah dengan PilahIn');
  return buffer.toString();
}

/// Teks untuk dibagikan dari Riwayat: streak, jumlah sampah, dan (bila ada) tabungan.
///
/// [savings] hanya disertakan bila ada benda yang bisa dihitung; angkanya tetap perkiraan.
String historyShareText(HistoryStats stats, {Savings? savings}) {
  final buffer = StringBuffer()..writeln('Ringkasan PilahIn-ku');
  buffer.writeln('Total ${stats.total} sampah dipilah, ${stats.today} hari ini.');
  buffer.writeln('Streak ${stats.currentStreak} hari (terpanjang ${stats.longestStreak} hari).');

  if (savings != null && savings.countedItems > 0) {
    buffer.writeln('Perkiraan nilai tabungan sampah: ≈ ${formatRupiah(savings.totalRupiah)}.');
  }
  buffer.write('Dipilah dengan PilahIn');
  return buffer.toString();
}
