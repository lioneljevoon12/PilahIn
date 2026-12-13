import 'dart:async';

import 'package:pilahin/core/history_merge.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/history_entry.dart';
import 'package:pilahin/services/account_service.dart';
import 'package:pilahin/services/cloud_history_store.dart';

/// Entri riwayat untuk tes. Waktu dihitung dari [minutes] sebelum acuan tetap.
HistoryEntry entry(
  String id, {
  int minutes = 0,
  String name = 'Benda',
  WasteCategory category = WasteCategory.anorganik,
  WasteMaterial material = WasteMaterial.none,
  HistorySource source = HistorySource.photo,
}) =>
    HistoryEntry(
      id: id,
      timestamp: DateTime.utc(2026, 12, 13, 12).subtract(Duration(minutes: minutes)),
      itemName: name,
      category: category,
      material: material,
      source: source,
    );

/// Cloud palsu di memori. Mencatat semua operasi di [log] (urut) dan bisa dibuat gagal atau menggantung.
class FakeCloudStore implements CloudHistoryStore {
  final Map<String, Map<String, HistoryEntry>> histories = {};
  final Map<String, String> cities = {};
  final Set<String> profilesDeleted = {};

  /// Urutan operasi, mis. `fetch:uid1`, `upsert:uid1:a,b`, `deleteAll:uid1`.
  final List<String> log;

  /// Jika bukan null, semua operasi melempar ini.
  Object? error;

  /// Jika bukan null, semua operasi menunggu future ini dulu (untuk meniru cloud yang lambat/menggantung).
  Future<void>? gate;

  /// Gagal hanya untuk operasi dengan awalan ini (mis. `deleteAll`), sambil yang lain berjalan.
  final Set<String> failOps = {};

  FakeCloudStore([List<String>? sharedLog]) : log = sharedLog ?? [];

  Map<String, HistoryEntry> of(String uid) => histories.putIfAbsent(uid, () => {});

  void seed(String uid, List<HistoryEntry> entries) {
    for (final e in entries) {
      of(uid)[e.id] = e;
    }
  }

  List<String> idsOf(String uid) => (histories[uid]?.keys.toList() ?? [])..sort();

  Future<void> _enter(String op) async {
    log.add(op);
    if (gate != null) await gate;
    if (error != null) throw error!;
    if (failOps.any(op.startsWith)) throw StateError('gagal: $op');
  }

  int count(String prefix) => log.where((l) => l.startsWith(prefix)).length;

  @override
  Future<List<HistoryEntry>> fetchHistory(String uid, {int limit = maxSyncedHistory}) async {
    await _enter('fetch:$uid');
    final all = of(uid).values.toList()
      ..sort((a, b) {
        final t = b.timestamp.compareTo(a.timestamp);
        return t != 0 ? t : b.id.compareTo(a.id);
      });
    return all.take(limit).toList();
  }

  @override
  Future<void> upsertHistory(String uid, List<HistoryEntry> entries) async {
    await _enter('upsert:$uid:${entries.map((e) => e.id).join(',')}');
    for (final e in entries) {
      of(uid)[e.id] = e;
    }
  }

  @override
  Future<void> deleteHistory(String uid, List<String> ids) async {
    await _enter('delete:$uid:${ids.join(',')}');
    for (final id in ids) {
      of(uid).remove(id);
    }
  }

  @override
  Future<void> deleteAllHistory(String uid) async {
    await _enter('deleteAll:$uid');
    of(uid).clear();
  }

  @override
  Future<CloudProfile?> fetchProfile(String uid) async {
    await _enter('profile:$uid');
    final city = cities[uid];
    return city == null ? null : CloudProfile(city: city);
  }

  @override
  Future<void> setCity(String uid, String cityId) async {
    await _enter('setCity:$uid:$cityId');
    cities[uid] = cityId;
  }

  @override
  Future<void> deleteProfile(String uid) async {
    await _enter('deleteProfile:$uid');
    profilesDeleted.add(uid);
    cities.remove(uid);
  }
}

/// Backend akun palsu yang bisa dikendalikan tes.
class FakeAccountBackend implements AccountBackend {
  FakeAccountBackend({
    AccountInfo? user,
    this.available = true,
    List<String>? sharedLog,
  })  : _user = user,
        log = sharedLog ?? [];

  final List<String> log;
  final StreamController<AccountInfo?> _changes = StreamController<AccountInfo?>.broadcast();
  AccountInfo? _user;

  bool available;

  /// Hasil pemanggilan berikutnya.
  GoogleSignInOutcome signInOutcome = const GoogleSignInOutcome(GoogleSignInStatus.success);

  /// Pengguna setelah masuk berhasil (mis. akun Google).
  AccountInfo? userAfterSignIn;
  Object? signOutError;
  Object? deleteError;

  /// `false` meniru event ganti-sesi Firebase yang datang LEBIH LAMBAT dari pemanggilan `signOut()`:
  /// sesaat setelah keluar, pengendali lain masih melihat pengguna lama.
  bool emitOnSignOut = true;
  Completer<void>? signInGate;

  int signInCalls = 0;
  int signOutCalls = 0;
  int deleteCalls = 0;

  @override
  bool get isAvailable => available;

  @override
  AccountInfo? get currentUser => _user;

  @override
  Stream<AccountInfo?> get changes => _changes.stream;

  void emit(AccountInfo? user) {
    _user = user;
    _changes.add(user);
  }

  @override
  Future<GoogleSignInOutcome> signInWithGoogle() async {
    signInCalls++;
    log.add('backend:signIn');
    if (signInGate != null) await signInGate!.future;
    if (signInOutcome.status == GoogleSignInStatus.success && userAfterSignIn != null) {
      emit(userAfterSignIn);
    }
    return signInOutcome;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    log.add('backend:signOut');
    if (signOutError != null) throw signOutError!;
    if (emitOnSignOut) emit(const AccountInfo(uid: 'anon-baru', isAnonymous: true));
  }

  @override
  Future<void> deleteAccount() async {
    deleteCalls++;
    log.add('backend:delete');
    if (deleteError != null) throw deleteError!;
    emit(const AccountInfo(uid: 'anon-baru', isAnonymous: true));
  }

  void dispose() => _changes.close();
}

const googleUser = AccountInfo(uid: 'google-1', isAnonymous: false, displayName: 'Lionel', email: 'lionel@example.test');
const anonUser = AccountInfo(uid: 'anon-1', isAnonymous: true);
