import '../models/history_entry.dart';

/// Batas entri riwayat, sama untuk lokal dan cloud.
const int maxSyncedHistory = 200;

/// Menggabungkan riwayat lokal dan cloud: gabungan berdasarkan `id` (tanpa duplikat), terbaru
/// dulu, dipotong ke [max] entri terbaru.
///
/// Murni dan deterministik: hasilnya tidak bergantung pada urutan masukan. Entri dengan `id`
/// yang sama dianggap identik (entri tidak pernah diubah setelah dibuat), jadi salinan lokal
/// yang dipertahankan. Waktu yang sama diurutkan menurut `id` agar urutannya stabil.
List<HistoryEntry> mergeHistory(
  Iterable<HistoryEntry> local,
  Iterable<HistoryEntry> remote, {
  int max = maxSyncedHistory,
}) {
  final byId = <String, HistoryEntry>{};
  for (final entry in remote) {
    byId[entry.id] = entry;
  }
  for (final entry in local) {
    byId[entry.id] = entry; // lokal menimpa, supaya hasil sama untuk salinan identik
  }

  final merged = byId.values.toList()
    ..sort((a, b) {
      final byTime = b.timestamp.compareTo(a.timestamp);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    });

  return merged.length > max ? merged.sublist(0, max) : merged;
}
