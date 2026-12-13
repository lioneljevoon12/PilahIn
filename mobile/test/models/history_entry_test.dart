import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/history_entry.dart';

Map<String, Object?> validJson() => {
      'id': 'abc-123',
      'ts': 1797131511684,
      'item_name': 'Botol plastik PET',
      'category': 'anorganik',
      'material': 'pet',
      'source': 'photo',
    };

void main() {
  group('HistoryEntry.tryParse', () {
    test('entri valid', () {
      final e = HistoryEntry.tryParse(validJson())!;
      expect(e.id, 'abc-123');
      expect(e.itemName, 'Botol plastik PET');
      expect(e.category, WasteCategory.anorganik);
      expect(e.material, WasteMaterial.pet);
      expect(e.source, HistorySource.photo);
      expect(e.timestamp.isUtc, isTrue);
      expect(e.timestamp.millisecondsSinceEpoch, 1797131511684);
    });

    test('toJson lalu tryParse menghasilkan entri yang sama', () {
      final original = HistoryEntry(
        id: 'x1',
        timestamp: DateTime.utc(2026, 12, 13, 3, 42, 7, 123),
        itemName: 'Kulit pisang',
        category: WasteCategory.organik,
        material: WasteMaterial.none,
        source: HistorySource.text,
      );
      final copy = HistoryEntry.tryParse(original.toJson())!;
      expect(copy.id, original.id);
      expect(copy.timestamp, original.timestamp);
      expect(copy.itemName, original.itemName);
      expect(copy.category, original.category);
      expect(copy.material, original.material);
      expect(copy.source, original.source);
    });

    test('tidak memuat field foto apa pun', () {
      final keys = HistoryEntry.tryParse(validJson())!.toJson().keys.toSet();
      expect(keys, {'id', 'ts', 'item_name', 'category', 'material', 'source'});
    });

    test('bukan objek menjadi null', () {
      for (final bad in <Object?>[null, 'teks', 5, <Object?>[], true]) {
        expect(HistoryEntry.tryParse(bad), isNull);
      }
    });

    test('field wajib hilang atau salah tipe menjadi null', () {
      for (final key in ['id', 'ts', 'item_name', 'category']) {
        final json = validJson()..remove(key);
        expect(HistoryEntry.tryParse(json), isNull, reason: 'tanpa $key');
      }
      expect(HistoryEntry.tryParse(validJson()..['ts'] = '123'), isNull);
      expect(HistoryEntry.tryParse(validJson()..['id'] = 5), isNull);
      expect(HistoryEntry.tryParse(validJson()..['id'] = ''), isNull);
      expect(HistoryEntry.tryParse(validJson()..['item_name'] = '   '), isNull);
    });

    test('kategori tak dikenal dan tidak_yakin ditolak', () {
      expect(HistoryEntry.tryParse(validJson()..['category'] = 'logam'), isNull);
      expect(HistoryEntry.tryParse(validJson()..['category'] = 'tidak_yakin'), isNull);
    });

    test('material dan source yang rusak memakai nilai bawaan', () {
      final e = HistoryEntry.tryParse(validJson()
        ..['material'] = 'titanium'
        ..['source'] = 'hologram')!;
      expect(e.material, WasteMaterial.none);
      expect(e.source, HistorySource.photo);
      final missing = HistoryEntry.tryParse(validJson()
        ..remove('material')
        ..remove('source'))!;
      expect(missing.material, WasteMaterial.none);
      expect(missing.source, HistorySource.photo);
    });

    test('nama benda dirapikan', () {
      expect(HistoryEntry.tryParse(validJson()..['item_name'] = '  Kaleng  ')!.itemName, 'Kaleng');
    });
  });

  group('HistorySource.parseOrDefault', () {
    test('semua nilai dikenali, spasi dan huruf besar diabaikan', () {
      expect(HistorySource.parseOrDefault('text'), HistorySource.text);
      expect(HistorySource.parseOrDefault(' AUDIT '), HistorySource.audit);
      expect(HistorySource.parseOrDefault(null), HistorySource.photo);
    });
  });

  group('generateId', () {
    test('ID unik walau dibuat pada waktu yang sama', () {
      final now = DateTime.utc(2026, 12, 13);
      final ids = {for (var i = 0; i < 500; i++) HistoryEntry.generateId(now)};
      expect(ids.length, 500);
    });

    test('tidak kosong', () {
      expect(HistoryEntry.generateId(DateTime.now()), isNotEmpty);
    });
  });
}
