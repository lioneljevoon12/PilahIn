import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/history_entry.dart';
import 'package:pilahin/services/cloud_history_store.dart';

import '../helpers/sync_fakes.dart';

void main() {
  group('documentFromEntry', () {
    test('hanya field yang diizinkan aturan: tanpa foto, nama, atau email', () {
      final doc = FirestoreHistoryStore.documentFromEntry(
        entry('a', name: 'Botol', category: WasteCategory.anorganik, material: WasteMaterial.pet, source: HistorySource.audit),
      );
      expect(doc.keys.toSet(), {'ts', 'item_name', 'category', 'material', 'source'});
      for (final forbidden in ['photo', 'image', 'email', 'name', 'display_name', 'uid', 'id']) {
        expect(doc.containsKey(forbidden), isFalse, reason: forbidden);
      }
    });

    test('nilai memakai string yang sama dengan server dan aturan', () {
      final doc = FirestoreHistoryStore.documentFromEntry(
        entry('a', category: WasteCategory.b3, material: WasteMaterial.ldpeFilm, source: HistorySource.text),
      );
      expect(doc['category'], 'b3');
      expect(doc['material'], 'ldpe_film');
      expect(doc['source'], 'text');
    });

    test('ts berupa Timestamp dengan waktu yang sama', () {
      final e = entry('a', minutes: 7);
      final ts = FirestoreHistoryStore.documentFromEntry(e)['ts'];
      expect(ts, isA<Timestamp>());
      expect((ts! as Timestamp).toDate().toUtc(), e.timestamp);
    });

    test('nama panjang dipotong di bawah batas aturan (120) supaya tidak menggagalkan sinkron', () {
      final doc = FirestoreHistoryStore.documentFromEntry(entry('a', name: 'x' * 500));
      expect((doc['item_name']! as String).length, FirestoreHistoryStore.maxItemNameLength);
      expect(FirestoreHistoryStore.maxItemNameLength, lessThan(120));
    });

    test('nama pendek tidak berubah; spasi pinggir dibuang; hasil tidak pernah kosong', () {
      expect(FirestoreHistoryStore.cloudItemName('  Botol  '), 'Botol');
      expect(FirestoreHistoryStore.cloudItemName('a'), 'a');
      expect(FirestoreHistoryStore.cloudItemName('${'x' * 99} ${'y' * 50}').length, lessThanOrEqualTo(100));
      expect(FirestoreHistoryStore.cloudItemName('x' * 500), isNotEmpty);
    });

    test('salinan lokal tidak berubah oleh pemotongan', () {
      final e = entry('a', name: 'x' * 300);
      FirestoreHistoryStore.documentFromEntry(e);
      expect(e.itemName.length, 300);
    });
  });

  group('entryFromDocument', () {
    Map<String, dynamic> doc({Object? ts, Object? name = 'Botol', Object? category = 'anorganik'}) => {
          'ts': ts ?? Timestamp.fromDate(DateTime.utc(2026, 12, 13, 12)),
          'item_name': name,
          'category': category,
          'material': 'pet',
          'source': 'photo',
        };

    test('dokumen valid menjadi entri dengan id dari dokumen', () {
      final e = FirestoreHistoryStore.entryFromDocument('abc-1', doc())!;
      expect(e.id, 'abc-1');
      expect(e.itemName, 'Botol');
      expect(e.category, WasteCategory.anorganik);
      expect(e.material, WasteMaterial.pet);
      expect(e.source, HistorySource.photo);
      expect(e.timestamp, DateTime.utc(2026, 12, 13, 12));
    });

    test('bolak-balik: entri → dokumen → entri sama', () {
      final original = entry('r1', minutes: 3, name: 'Kardus', category: WasteCategory.anorganik, material: WasteMaterial.kardus, source: HistorySource.audit);
      final back = FirestoreHistoryStore.entryFromDocument('r1', FirestoreHistoryStore.documentFromEntry(original))!;
      expect(back.id, original.id);
      expect(back.itemName, original.itemName);
      expect(back.category, original.category);
      expect(back.material, original.material);
      expect(back.source, original.source);
      expect(back.timestamp, original.timestamp);
    });

    test('dokumen rusak menjadi null (satu dokumen buruk tidak menggagalkan sinkron)', () {
      expect(FirestoreHistoryStore.entryFromDocument('x', doc(ts: 'kemarin')), isNull);
      expect(FirestoreHistoryStore.entryFromDocument('x', doc(ts: 12345)), isNull);
      expect(FirestoreHistoryStore.entryFromDocument('x', doc(name: '')), isNull);
      expect(FirestoreHistoryStore.entryFromDocument('x', doc(name: 5)), isNull);
      expect(FirestoreHistoryStore.entryFromDocument('x', doc(category: 'tidak_yakin')), isNull);
      expect(FirestoreHistoryStore.entryFromDocument('x', doc(category: 'zzz')), isNull);
      expect(FirestoreHistoryStore.entryFromDocument('x', <String, dynamic>{}), isNull);
    });

    test('material atau source tidak dikenal memakai nilai bawaan, bukan gagal', () {
      final e = FirestoreHistoryStore.entryFromDocument('x', {...doc(), 'material': 'emas', 'source': 'kamera'})!;
      expect(e.material, WasteMaterial.none);
      expect(e.source, HistorySource.photo);
    });
  });

  test('UnavailableCloudHistoryStore selalu gagal (tidak pernah berpura-pura berhasil)', () async {
    const store = UnavailableCloudHistoryStore();
    await expectLater(store.fetchHistory('u'), throwsStateError);
    await expectLater(store.upsertHistory('u', [entry('a')]), throwsStateError);
    await expectLater(store.deleteAllHistory('u'), throwsStateError);
    await expectLater(store.fetchProfile('u'), throwsStateError);
    await expectLater(store.setCity('u', 'x'), throwsStateError);
    await expectLater(store.deleteProfile('u'), throwsStateError);
    await expectLater(store.deleteHistory('u', ['a']), throwsStateError);
  });
}
