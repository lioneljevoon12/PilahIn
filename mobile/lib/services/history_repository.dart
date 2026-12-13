import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/history_entry.dart';

/// Penyimpanan riwayat. Dibungkus antarmuka supaya Fase 8 bisa menambah sinkron cloud
/// tanpa mengubah layar maupun state.
abstract class HistoryRepository {
  /// Memuat semua entri, **terbaru dulu**. Tidak melempar; mengembalikan daftar kosong
  /// jika penyimpanan tidak terbaca.
  Future<List<HistoryEntry>> load();

  /// Menyimpan seluruh daftar (urutan terbaru dulu).
  Future<void> save(List<HistoryEntry> entries);

  /// Menghapus semua riwayat.
  Future<void> clear();
}

/// Riwayat di `shared_preferences`, satu string JSON pada kunci [storageKey].
class LocalHistoryRepository implements HistoryRepository {
  const LocalHistoryRepository();

  static const String storageKey = 'pilahin.history.v1';

  @override
  Future<List<HistoryEntry>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return const [];

      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];

      final entries = <HistoryEntry>[];
      for (final item in decoded) {
        final entry = HistoryEntry.tryParse(item);
        if (entry != null) entries.add(entry);
      }
      entries.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return entries;
    } catch (e) {
      debugPrint('[PilahIn] Gagal membaca riwayat: $e');
      return const [];
    }
  }

  @override
  Future<void> save(List<HistoryEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    final ok = await prefs.setString(
      storageKey,
      jsonEncode(entries.map((e) => e.toJson()).toList()),
    );
    if (!ok) throw StateError('Penyimpanan menolak menulis riwayat.');
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(storageKey);
  }
}
