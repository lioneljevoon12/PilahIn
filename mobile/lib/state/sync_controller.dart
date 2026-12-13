import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/history_entry.dart';
import '../services/cloud_history_store.dart';
import '../services/sync_service.dart';
import 'account_controller.dart';
import 'history_provider.dart';
import 'price_providers.dart';

/// Kunci penanda: riwayat sudah dihapus di perangkat tetapi penghapusan di cloud belum berhasil.
/// Tanpa penanda ini, sinkron berikutnya akan "menghidupkan" kembali data yang sudah dihapus.
const String clearPendingKey = 'pilahin.sync.clearPending.v1';

/// Kunci penanda: pilihan kota diubah saat cloud tidak terjangkau.
const String cityDirtyKey = 'pilahin.sync.cityDirty.v1';

/// Cloud adalah cadangan, bukan penghalang: batas waktu supaya app tidak menggantung saat jaringan buruk.
const Duration cloudTimeout = Duration(seconds: 20);

/// Batas waktu operasi cloud. Bisa diganti di tes.
final syncTimeoutProvider = Provider<Duration>((ref) => cloudTimeout);

/// Penyimpanan cloud. Bawaan tidak tersedia (tes, atau tanpa Firebase); `main()` menggantinya.
final cloudHistoryStoreProvider = Provider<CloudHistoryStore>((ref) => const UnavailableCloudHistoryStore());

final syncServiceProvider = Provider<SyncService>((ref) => SyncService(ref.watch(cloudHistoryStoreProvider)));

enum SyncStatus {
  /// Tidak masuk dengan Google: tidak ada sinkron.
  off,
  syncing,
  synced,

  /// Ada perubahan yang belum sampai ke cloud. Bukan galat: sinkron berikutnya melanjutkannya.
  pending,
}

class SyncState {
  const SyncState(this.status, {this.lastSyncedAt});

  final SyncStatus status;
  final DateTime? lastSyncedAt;
}

/// Sinkron riwayat dan pilihan kota ke Firestore, **local-first**: layar membaca dari penyimpanan
/// lokal, dan app tetap berfungsi penuh tanpa jaringan. Kegagalan hanya mengubah status menjadi
/// [SyncStatus.pending] ("Belum tersinkron"); tidak pernah menjadi galat yang mengganggu.
///
/// Sinkron penuh berjalan saat masuk dan saat app dibuka (membaca ≤ 200 dokumen). Entri baru
/// didorong satu per satu tanpa membaca apa pun, agar hemat kuota Firestore.
class SyncController extends Notifier<SyncState> {
  bool _running = false;
  bool _resync = false;

  @override
  SyncState build() {
    ref.listen<AccountState>(accountProvider, (previous, next) {
      final before = _googleUid(previous);
      final after = _googleUid(next);
      if (after == null) {
        if (state.status != SyncStatus.off) state = const SyncState(SyncStatus.off);
      } else if (after != before) {
        unawaited(syncNow());
      }
    });

    // Sinkron saat app dibuka bila sudah masuk dengan Google. Ditunda sampai build selesai, dan
    // dilewati bila penyedianya sudah dibuang (mis. app ditutup) agar tidak membaca provider mati.
    var disposed = false;
    ref.onDispose(() => disposed = true);
    Future.microtask(() {
      if (disposed) return;
      if (_googleUid(ref.read(accountProvider)) != null) unawaited(syncNow());
    });
    return const SyncState(SyncStatus.off);
  }

  static String? _googleUid(AccountState? account) {
    if (account == null || !account.isGoogle) return null;
    return account.info!.uid;
  }

  String? get _uid => _googleUid(ref.read(accountProvider));

  SyncService get _service => ref.read(syncServiceProvider);

  Duration get _timeout => ref.read(syncTimeoutProvider);

  Future<bool> _flag(String key) async {
    try {
      return (await SharedPreferences.getInstance()).getBool(key) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _setFlag(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value) {
        await prefs.setBool(key, true);
      } else {
        await prefs.remove(key);
      }
    } catch (e) {
      debugPrint('[PilahIn] Gagal menyimpan penanda sinkron: ${e.runtimeType}');
    }
  }

  /// Sinkron penuh: gabungkan lokal dan cloud, simpan hasilnya ke lokal, dan samakan cloud.
  /// Tidak pernah melempar.
  Future<void> syncNow() async {
    final uid = _uid;
    if (uid == null) {
      if (state.status != SyncStatus.off) state = const SyncState(SyncStatus.off);
      return;
    }
    if (_running) {
      _resync = true; // ada yang berubah selama sinkron berjalan; ulangi setelah selesai
      return;
    }

    _running = true;
    state = SyncState(SyncStatus.syncing, lastSyncedAt: state.lastSyncedAt);
    var ok = false;
    try {
      if (await _flag(clearPendingKey)) {
        await _service.clearAll(uid).timeout(_timeout);
        await _setFlag(clearPendingKey, false);
      }

      final local = await ref.read(historyProvider.future);
      final merged = await _service.reconcile(uid, local).timeout(_timeout);

      // Pengguna keluar atau berganti akun selama sinkron: jangan menimpa lokal dengan data akun lain.
      if (_uid == uid) {
        await ref.read(historyProvider.notifier).replaceAll(merged);
        await _syncCity(uid);
        ok = true;
      }
    } catch (e) {
      debugPrint('[PilahIn] Sinkron belum berhasil (${e.runtimeType}).');
    } finally {
      _running = false;
    }

    if (_uid == null) {
      state = const SyncState(SyncStatus.off);
    } else if (ok) {
      state = SyncState(SyncStatus.synced, lastSyncedAt: DateTime.now());
    } else {
      state = SyncState(SyncStatus.pending, lastSyncedAt: state.lastSyncedAt);
    }

    if (_resync) {
      _resync = false;
      await syncNow();
    }
  }

  /// Pilihan kota: kota lokal didorong bila diubah saat offline; selain itu kota cloud dipakai.
  Future<void> _syncCity(String uid) async {
    final cloud = ref.read(cloudHistoryStoreProvider);
    final localCity = ref.read(cityProvider);

    if (await _flag(cityDirtyKey)) {
      await cloud.setCity(uid, localCity).timeout(_timeout);
      await _setFlag(cityDirtyKey, false);
      return;
    }

    final profile = await cloud.fetchProfile(uid).timeout(_timeout);
    final remoteCity = profile?.city;
    if (remoteCity == null) {
      await cloud.setCity(uid, localCity).timeout(_timeout);
    } else if (remoteCity != localCity) {
      await ref.read(cityProvider.notifier).adoptRemote(remoteCity);
    }
  }

  /// Dipanggil saat entri baru dicatat di lokal. Mendorong entri itu saja; bila sebelumnya ada yang
  /// tertunda atau sinkron sedang berjalan, menjalankan sinkron penuh agar semuanya terkejar.
  Future<void> onLocalAdded(List<HistoryEntry> entries) async {
    final uid = _uid;
    if (uid == null || entries.isEmpty) return;

    if (_running || state.status == SyncStatus.pending) {
      await syncNow();
      return;
    }

    try {
      await _service.push(uid, entries).timeout(_timeout);
      state = SyncState(SyncStatus.synced, lastSyncedAt: DateTime.now());
    } catch (e) {
      debugPrint('[PilahIn] Mendorong riwayat belum berhasil (${e.runtimeType}).');
      state = SyncState(SyncStatus.pending, lastSyncedAt: state.lastSyncedAt);
    }
  }

  /// Dipanggil saat riwayat dihapus di perangkat. Menghapus di cloud juga; bila gagal, penanda disimpan
  /// supaya sinkron berikutnya menyelesaikannya dan data lama tidak muncul kembali.
  Future<void> onLocalCleared() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await _service.clearAll(uid).timeout(_timeout);
      state = SyncState(SyncStatus.synced, lastSyncedAt: DateTime.now());
    } catch (e) {
      debugPrint('[PilahIn] Menghapus riwayat di cloud belum berhasil (${e.runtimeType}).');
      await _setFlag(clearPendingKey, true);
      state = SyncState(SyncStatus.pending, lastSyncedAt: state.lastSyncedAt);
    }
  }

  /// Dipanggil saat pilihan kota diubah di lokal.
  Future<void> onCityChanged(String cityId) async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await ref.read(cloudHistoryStoreProvider).setCity(uid, cityId).timeout(_timeout);
    } catch (e) {
      debugPrint('[PilahIn] Menyimpan kota di cloud belum berhasil (${e.runtimeType}).');
      await _setFlag(cityDirtyKey, true);
      state = SyncState(SyncStatus.pending, lastSyncedAt: state.lastSyncedAt);
    }
  }

  /// Membuang semua penanda tertunda (setelah akun dihapus, tidak ada lagi yang perlu dikejar).
  void forgetPending() {
    unawaited(_setFlag(clearPendingKey, false));
    unawaited(_setFlag(cityDirtyKey, false));
    state = const SyncState(SyncStatus.off);
  }
}

final syncControllerProvider = NotifierProvider<SyncController, SyncState>(SyncController.new);
