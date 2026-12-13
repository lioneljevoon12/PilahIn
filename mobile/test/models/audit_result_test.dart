import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/models/audit_result.dart';
import 'package:pilahin/models/enums.dart';

Map<String, Object?> item({
  Object? name = 'Botol plastik',
  Object? category = 'anorganik',
  Object? material = 'pet',
  Object? note = '',
}) =>
    {'item_name': name, 'category': category, 'material': material, 'note': note};

Matcher invalidResponse() => throwsA(
      isA<ClassifyException>().having((e) => e.kind, 'kind', ErrorKind.invalidResponse),
    );

void main() {
  group('AuditResult.fromJson', () {
    test('hasil normal terurai lengkap', () {
      final r = AuditResult.fromJson({
        'items': [item(), item(name: 'Kulit pisang', category: 'organik', material: 'none', note: 'Bisa dikompos.')],
        'summary': 'Dua benda.',
      });
      expect(r.items.length, 2);
      expect(r.items[0].itemName, 'Botol plastik');
      expect(r.items[0].category, WasteCategory.anorganik);
      expect(r.items[0].material, WasteMaterial.pet);
      expect(r.items[1].note, 'Bisa dikompos.');
      expect(r.summary, 'Dua benda.');
      expect(r.declaredBin, isNull);
    });

    test('paling banyak 8 benda walau server mengirim lebih', () {
      final r = AuditResult.fromJson({
        'items': [for (var i = 0; i < 20; i++) item(name: 'Benda $i')],
        'summary': 's',
      });
      expect(r.items.length, AuditResult.maxItems);
      expect(r.items.last.itemName, 'Benda 7');
    });

    test('benda rusak dibuang, yang sehat tetap', () {
      final r = AuditResult.fromJson({
        'items': [
          item(name: 'A'),
          item(name: ''),
          item(name: '   '),
          item(name: 5),
          item(category: 'zzz'),
          item(category: null),
          'bukan peta',
          null,
          item(name: 'B', category: 'organik', material: 'none'),
        ],
        'summary': 's',
      });
      expect(r.items.map((i) => i.itemName), ['A', 'B']);
    });

    test('kategori tidak_yakin tidak diterima sebagai benda audit', () {
      final r = AuditResult.fromJson({
        'items': [item(name: 'A'), item(name: 'Entah', category: 'tidak_yakin')],
        'summary': 's',
      });
      expect(r.items.map((i) => i.itemName), ['A']);
    });

    test('kategori dirapikan huruf besar dan spasi', () {
      final r = AuditResult.fromJson({
        'items': [item(category: '  ANORGANIK ')],
        'summary': 's',
      });
      expect(r.items.single.category, WasteCategory.anorganik);
    });

    test('bahan hanya berlaku untuk anorganik', () {
      final r = AuditResult.fromJson({
        'items': [
          item(category: 'organik', material: 'pet'),
          item(category: 'b3', material: 'kaca'),
          item(category: 'residu', material: 'kardus'),
          item(category: 'anorganik', material: 'kardus'),
          item(category: 'anorganik', material: 'emas'),
        ],
        'summary': 's',
      });
      expect(r.items.map((i) => i.material), [
        WasteMaterial.none,
        WasteMaterial.none,
        WasteMaterial.none,
        WasteMaterial.kardus,
        WasteMaterial.none,
      ]);
    });

    test('note bukan string menjadi kosong, nama dirapikan', () {
      final r = AuditResult.fromJson({
        'items': [item(name: '  Botol  ', note: 42)],
        'summary': 's',
      });
      expect(r.items.single.itemName, 'Botol');
      expect(r.items.single.note, '');
    });

    test('ringkasan kosong atau hilang diganti ringkasan bawaan', () {
      for (final summary in [null, '', '   ', 5]) {
        final r = AuditResult.fromJson({'items': [item()], 'summary': summary});
        expect(r.summary, isNotEmpty);
      }
    });

    test('items kosong diterima (tidak ada benda terlihat)', () {
      final r = AuditResult.fromJson({'items': [], 'summary': 'Gelap.'});
      expect(r.items, isEmpty);
      expect(r.misplaced, isEmpty);
    });

    test('bentuk salah menjadi invalidResponse', () {
      for (final bad in [null, 'teks', 5, [], <String, Object?>{}, {'items': 'x'}, {'items': {}}, {'summary': 'a'}]) {
        expect(() => AuditResult.fromJson(bad), invalidResponse(), reason: '$bad');
      }
    });

    test('ada benda tetapi semuanya rusak menjadi invalidResponse', () {
      expect(
        () => AuditResult.fromJson({
          'items': [item(name: ''), item(category: 'zzz'), null],
          'summary': 's',
        }),
        invalidResponse(),
      );
    });

    test('daftar "misplaced" dari server diabaikan; klien menghitung sendiri', () {
      final r = AuditResult.fromJson(
        {
          'items': [item(category: 'organik', material: 'none')],
          'summary': 's',
          'misplaced': [0, 99, -1],
        },
        declaredBin: DeclaredBin.organik,
      );
      expect(r.misplaced, isEmpty);
    });

    test('declaredBin yang diminta ikut tersimpan, bukan yang dikirim balik server', () {
      final r = AuditResult.fromJson(
        {'items': [item()], 'summary': 's', 'declared_bin': 'residu'},
        declaredBin: DeclaredBin.organik,
      );
      expect(r.declaredBin, DeclaredBin.organik);
    });
  });

  group('computeMisplaced', () {
    const mixed = [
      AuditItem(itemName: 'a', category: WasteCategory.organik),
      AuditItem(itemName: 'b', category: WasteCategory.anorganik),
      AuditItem(itemName: 'c', category: WasteCategory.b3),
      AuditItem(itemName: 'd', category: WasteCategory.residu),
    ];

    test('tanpa jenis kantong: kosong', () {
      expect(computeMisplaced(mixed, null), isEmpty);
    });

    test('"lainnya": tidak ada yang dinilai', () {
      expect(computeMisplaced(mixed, DeclaredBin.lainnya), isEmpty);
    });

    test('organik', () => expect(computeMisplaced(mixed, DeclaredBin.organik), [1, 2, 3]));
    test('anorganik', () => expect(computeMisplaced(mixed, DeclaredBin.anorganik), [0, 2, 3]));
    test('residu', () => expect(computeMisplaced(mixed, DeclaredBin.residu), [0, 1, 2]));

    test('B3 selalu salah tempat pada kantong yang dinilai', () {
      for (final bin in [DeclaredBin.organik, DeclaredBin.anorganik, DeclaredBin.residu]) {
        expect(computeMisplaced(const [AuditItem(itemName: 'x', category: WasteCategory.b3)], bin), [0]);
      }
    });

    test('semua cocok: kosong', () {
      expect(
        computeMisplaced(const [AuditItem(itemName: 'x', category: WasteCategory.organik)], DeclaredBin.organik),
        isEmpty,
      );
    });
  });

  group('AuditResult properti', () {
    test('hasB3 benar bila ada B3, terlepas dari jenis kantong', () {
      for (final bin in [null, ...DeclaredBin.values]) {
        final r = AuditResult(
          declaredBin: bin,
          summary: 's',
          items: const [AuditItem(itemName: 'Baterai', category: WasteCategory.b3)],
        );
        expect(r.hasB3, isTrue, reason: '$bin');
      }
    });

    test('hasB3 salah tanpa benda B3', () {
      final r = AuditResult(
        summary: 's',
        items: const [AuditItem(itemName: 'x', category: WasteCategory.organik)],
      );
      expect(r.hasB3, isFalse);
    });

    test('isJudged hanya untuk organik, anorganik, residu', () {
      expect(AuditResult(items: const [], summary: 's').isJudged, isFalse);
      expect(AuditResult(items: const [], summary: 's', declaredBin: DeclaredBin.lainnya).isJudged, isFalse);
      expect(AuditResult(items: const [], summary: 's', declaredBin: DeclaredBin.organik).isJudged, isTrue);
    });

    test('nilai DeclaredBin sama persis dengan yang dikirim ke server', () {
      expect(DeclaredBin.values.map((b) => b.value), ['organik', 'anorganik', 'residu', 'lainnya']);
    });
  });
}
