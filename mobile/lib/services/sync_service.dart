import '../core/history_merge.dart';
import '../models/history_entry.dart';
import 'cloud_history_store.dart';

/// Logika sinkron riwayat, tanpa Firebase dan tanpa state, sehingga bisa dites penuh.
///
/// **Local-first**: layar selalu membaca dari penyimpanan lokal. Layanan ini hanya mencocokkan
/// lokal dengan cloud. Kegagalan melempar ke pemanggil ([SyncController]), yang mengubahnya
/// menjadi status kecil "Belum tersinkron", bukan galat yang mengganggu.
class SyncService {
  const SyncService(this._cloud);

  final CloudHistoryStore _cloud;

  /// Menggabungkan [local] dengan riwayat cloud milik [uid] lalu menyamakan cloud dengan hasilnya:
  /// entri yang hanya ada di lokal didorong, dan entri cloud di luar 200 terbaru dihapus.
  ///
  /// Mengembalikan daftar gabungan (terbaru dulu, maks 200), yang harus disimpan ke lokal.
  Future<List<HistoryEntry>> reconcile(String uid, List<HistoryEntry> local) async {
    final remote = await _cloud.fetchHistory(uid, limit: maxSyncedHistory);
    final merged = mergeHistory(local, remote);

    final remoteIds = {for (final e in remote) e.id};
    final mergedIds = {for (final e in merged) e.id};

    final toPush = [for (final e in merged) if (!remoteIds.contains(e.id)) e];
    final toDelete = [for (final e in remote) if (!mergedIds.contains(e.id)) e.id];

    if (toPush.isNotEmpty) await _cloud.upsertHistory(uid, toPush);
    if (toDelete.isNotEmpty) await _cloud.deleteHistory(uid, toDelete);
    return merged;
  }

  /// Mendorong entri baru ke cloud tanpa membaca apa pun (hemat kuota baca).
  Future<void> push(String uid, List<HistoryEntry> entries) async {
    if (entries.isEmpty) return;
    await _cloud.upsertHistory(uid, entries);
  }

  /// Menghapus seluruh riwayat cloud milik [uid].
  Future<void> clearAll(String uid) => _cloud.deleteAllHistory(uid);
}
