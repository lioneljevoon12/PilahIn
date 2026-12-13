import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/history_merge.dart';
import '../models/enums.dart';
import '../models/history_entry.dart';

/// Profil pengguna di cloud. Hanya pilihan kota; **tanpa nama atau email**.
class CloudProfile {
  const CloudProfile({this.city});

  final String? city;
}

/// Penyimpanan riwayat di cloud, per pengguna (`uid`). Dipisah dari [SyncService] supaya logika
/// sinkron bisa dites tanpa Firestore.
abstract class CloudHistoryStore {
  /// Riwayat terbaru dulu, paling banyak [limit]. Melempar jika server tidak terjangkau.
  Future<List<HistoryEntry>> fetchHistory(String uid, {int limit = maxSyncedHistory});

  /// Menulis (membuat atau menimpa) entri berdasarkan `id`.
  Future<void> upsertHistory(String uid, List<HistoryEntry> entries);

  /// Menghapus entri berdasarkan `id`.
  Future<void> deleteHistory(String uid, List<String> ids);

  /// Menghapus **semua** entri riwayat milik [uid].
  Future<void> deleteAllHistory(String uid);

  /// `null` jika belum ada profil.
  Future<CloudProfile?> fetchProfile(String uid);

  Future<void> setCity(String uid, String cityId);

  /// Menghapus dokumen profil `users/{uid}` (bukan riwayatnya; lihat [deleteAllHistory]).
  Future<void> deleteProfile(String uid);
}

/// Pengganti saat cloud tidak dipakai (tes, atau Firebase tidak dikonfigurasi). Tidak pernah
/// dipanggil karena sinkron hanya berjalan untuk pengguna yang masuk dengan Google.
class UnavailableCloudHistoryStore implements CloudHistoryStore {
  const UnavailableCloudHistoryStore();

  Never _fail() => throw StateError('Cloud tidak tersedia');

  @override
  Future<List<HistoryEntry>> fetchHistory(String uid, {int limit = maxSyncedHistory}) async => _fail();
  @override
  Future<void> upsertHistory(String uid, List<HistoryEntry> entries) async => _fail();
  @override
  Future<void> deleteHistory(String uid, List<String> ids) async => _fail();
  @override
  Future<void> deleteAllHistory(String uid) async => _fail();
  @override
  Future<CloudProfile?> fetchProfile(String uid) async => _fail();
  @override
  Future<void> setCity(String uid, String cityId) async => _fail();
  @override
  Future<void> deleteProfile(String uid) async => _fail();
}

/// Implementasi Firestore. Model data (PRD bagian 14):
///
/// ```
/// users/{uid}                    { city, updated_at }
/// users/{uid}/history/{entryId}  { ts, item_name, category, material, source }
/// ```
///
/// Hanya field itu: **tanpa foto, tanpa nama atau email**. Aturan keamanan di
/// `firebase/firestore.rules` menolak field lain.
class FirestoreHistoryStore implements CloudHistoryStore {
  FirestoreHistoryStore({FirebaseFirestore? firestore}) : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  /// Firestore membatasi 500 operasi per batch.
  static const int _batchSize = 400;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) => _db.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _history(String uid) => _userDoc(uid).collection('history');

  @override
  Future<List<HistoryEntry>> fetchHistory(String uid, {int limit = maxSyncedHistory}) async {
    // Source.server: offline harus gagal (jadi status "Belum tersinkron"), bukan diam-diam
    // memberi cache lama.
    final snapshot = await _history(uid)
        .orderBy('ts', descending: true)
        .limit(limit)
        .get(const GetOptions(source: Source.server));

    final entries = <HistoryEntry>[];
    for (final doc in snapshot.docs) {
      final entry = entryFromDocument(doc.id, doc.data());
      if (entry != null) entries.add(entry);
    }
    return entries;
  }

  @override
  Future<void> upsertHistory(String uid, List<HistoryEntry> entries) async {
    for (var i = 0; i < entries.length; i += _batchSize) {
      final batch = _db.batch();
      for (final entry in entries.skip(i).take(_batchSize)) {
        batch.set(_history(uid).doc(entry.id), documentFromEntry(entry));
      }
      await batch.commit();
    }
  }

  @override
  Future<void> deleteHistory(String uid, List<String> ids) async {
    for (var i = 0; i < ids.length; i += _batchSize) {
      final batch = _db.batch();
      for (final id in ids.skip(i).take(_batchSize)) {
        batch.delete(_history(uid).doc(id));
      }
      await batch.commit();
    }
  }

  @override
  Future<void> deleteAllHistory(String uid) async {
    while (true) {
      final snapshot = await _history(uid).limit(_batchSize).get(const GetOptions(source: Source.server));
      if (snapshot.docs.isEmpty) return;
      final batch = _db.batch();
      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    }
  }

  @override
  Future<CloudProfile?> fetchProfile(String uid) async {
    final doc = await _userDoc(uid).get(const GetOptions(source: Source.server));
    if (!doc.exists) return null;
    final city = doc.data()?['city'];
    return CloudProfile(city: city is String && city.isNotEmpty ? city : null);
  }

  @override
  Future<void> setCity(String uid, String cityId) {
    return _userDoc(uid).set({
      'city': cityId,
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deleteProfile(String uid) => _userDoc(uid).delete();

  /// Batas nama benda di cloud. Aturan keamanan menolak lebih dari 120; di sini dipotong ke 100
  /// supaya satu nama panjang dari model (server tidak membatasinya) tidak pernah menggagalkan
  /// seluruh sinkron. Salinan lokal tetap utuh.
  static const int maxItemNameLength = 100;

  static String cloudItemName(String name) {
    final trimmed = name.trim();
    return trimmed.length > maxItemNameLength ? trimmed.substring(0, maxItemNameLength).trim() : trimmed;
  }

  /// Bentuk dokumen untuk satu entri. Persis field yang diizinkan aturan keamanan.
  static Map<String, Object?> documentFromEntry(HistoryEntry entry) => {
        'ts': Timestamp.fromDate(entry.timestamp),
        'item_name': cloudItemName(entry.itemName),
        'category': entry.category.value,
        'material': entry.material.value,
        'source': entry.source.value,
      };

  /// Mengurai dokumen menjadi entri. `null` jika rusak; satu dokumen buruk tidak boleh
  /// menggagalkan seluruh sinkron.
  static HistoryEntry? entryFromDocument(String id, Map<String, dynamic> data) {
    final ts = data['ts'];
    if (ts is! Timestamp) return null;
    return HistoryEntry.tryParse({
      'id': id,
      'ts': ts.millisecondsSinceEpoch,
      'item_name': data['item_name'],
      'category': data['category'],
      'material': data['material'],
      'source': data['source'],
    });
  }
}

/// Nilai material yang diizinkan aturan keamanan. Dipakai tes agar daftar di sini dan di
/// `firestore.rules` tidak menyimpang dari enum aplikasi.
List<String> get allowedMaterialValues => [for (final m in WasteMaterial.values) m.value];
