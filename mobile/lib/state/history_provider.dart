import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/history_stats.dart';
import '../models/history_entry.dart';
import '../services/history_repository.dart';

/// Batas jumlah entri riwayat. Yang terlama dibuang lebih dulu.
const int maxHistoryEntries = 200;

final historyRepositoryProvider = Provider<HistoryRepository>(
  (ref) => const LocalHistoryRepository(),
);

/// Jam yang dipakai untuk menandai waktu dan menghitung "hari ini". Bisa diganti di tes.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Daftar riwayat, terbaru dulu.
///
/// Kegagalan membaca atau menulis penyimpanan tidak boleh menjatuhkan app: membaca yang
/// gagal menghasilkan daftar kosong, menulis yang gagal hanya dicatat. Daftar di memori
/// tetap benar selama app berjalan.
class HistoryNotifier extends AsyncNotifier<List<HistoryEntry>> {
  @override
  Future<List<HistoryEntry>> build() async {
    try {
      return await ref.read(historyRepositoryProvider).load();
    } catch (e) {
      debugPrint('[PilahIn] Gagal memuat riwayat: $e');
      return const [];
    }
  }

  /// Menambah satu entri di paling atas dan memotong ke [maxHistoryEntries].
  Future<void> add(HistoryEntry entry) async {
    final current = await future;
    final updated = [entry, ...current].take(maxHistoryEntries).toList(growable: false);
    state = AsyncData(updated);
    try {
      await ref.read(historyRepositoryProvider).save(updated);
    } catch (e) {
      debugPrint('[PilahIn] Gagal menyimpan riwayat: $e');
    }
  }

  /// Menambah beberapa entri sekaligus dengan satu kali simpan. Urutan [entries] dipertahankan:
  /// yang pertama tampil paling atas. Dipakai audit, yang menghasilkan beberapa benda per foto.
  Future<void> addAll(List<HistoryEntry> entries) async {
    if (entries.isEmpty) return;
    final current = await future;
    final updated = [...entries, ...current].take(maxHistoryEntries).toList(growable: false);
    state = AsyncData(updated);
    try {
      await ref.read(historyRepositoryProvider).save(updated);
    } catch (e) {
      debugPrint('[PilahIn] Gagal menyimpan riwayat: $e');
    }
  }

  /// Menghapus semua riwayat.
  Future<void> clear() async {
    state = const AsyncData([]);
    try {
      await ref.read(historyRepositoryProvider).clear();
    } catch (e) {
      debugPrint('[PilahIn] Gagal menghapus riwayat: $e');
    }
  }
}

final historyProvider = AsyncNotifierProvider<HistoryNotifier, List<HistoryEntry>>(
  HistoryNotifier.new,
);

/// Statistik dari riwayat saat ini. Selama riwayat belum selesai dimuat, dianggap kosong.
final statsProvider = Provider<HistoryStats>((ref) {
  final entries = ref.watch(historyProvider).valueOrNull ?? const <HistoryEntry>[];
  final now = ref.watch(clockProvider)();
  return computeStats(entries, now);
});
