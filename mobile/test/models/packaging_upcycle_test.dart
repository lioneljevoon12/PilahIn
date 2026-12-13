import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/packaging_info.dart';
import 'package:pilahin/models/upcycle_idea.dart';

Map<String, Object?> json({
  String category = 'anorganik',
  Object? material = 'pet',
  Object? packaging = const {'resin_code': '1 (PET)', 'is_multilayer': false, 'note': ''},
  Object? ideas = const [
    {
      'title': 'Pot tanaman',
      'steps': ['Potong botol.', 'Isi tanah.'],
    },
  ],
}) =>
    {
      'item_name': 'Botol plastik PET',
      'category': category,
      'confidence': 'tinggi',
      'disposal_steps': ['Bilas.'],
      'recycle_tips': <String>[],
      'impact_fact': 'Fakta.',
      'material': material,
      'packaging': packaging,
      'upcycle_ideas': ideas,
    };

void main() {
  group('WasteMaterial.parseOrDefault', () {
    test('semua nilai server dikenali', () {
      for (final m in WasteMaterial.values) {
        expect(WasteMaterial.parseOrDefault(m.value), m);
      }
    });

    test('spasi dan huruf besar dinormalkan', () {
      expect(WasteMaterial.parseOrDefault('  PET '), WasteMaterial.pet);
      expect(WasteMaterial.parseOrDefault('Kaleng_Aluminium'), WasteMaterial.kalengAluminium);
    });

    test('tak dikenal, hilang, atau bukan string menjadi none', () {
      expect(WasteMaterial.parseOrDefault('titanium'), WasteMaterial.none);
      expect(WasteMaterial.parseOrDefault(null), WasteMaterial.none);
      expect(WasteMaterial.parseOrDefault(7), WasteMaterial.none);
    });
  });

  group('PackagingInfo.tryParse', () {
    test('kode resin valid', () {
      final p = PackagingInfo.tryParse({'resin_code': ' 1 (PET) ', 'is_multilayer': false, 'note': ''});
      expect(p, isNotNull);
      expect(p!.resinCode, '1 (PET)');
      expect(p.isMultilayer, isFalse);
    });

    test('sachet multilayer dengan catatan', () {
      final p = PackagingInfo.tryParse({
        'resin_code': null,
        'is_multilayer': true,
        'note': 'Berlapis aluminium foil.',
      });
      expect(p!.resinCode, isNull);
      expect(p.isMultilayer, isTrue);
      expect(p.note, contains('aluminium'));
    });

    test('bukan objek menjadi null', () {
      for (final bad in <Object?>[null, 'teks', 5, <Object?>[], true]) {
        expect(PackagingInfo.tryParse(bad), isNull);
      }
    });

    test('tanpa isi yang berarti menjadi null', () {
      expect(PackagingInfo.tryParse({'resin_code': null, 'is_multilayer': false, 'note': ''}), isNull);
      expect(PackagingInfo.tryParse({'resin_code': '  ', 'note': '  '}), isNull);
      expect(PackagingInfo.tryParse(<String, Object?>{}), isNull);
    });

    test('kode resin berisi kata "kosong" dianggap tidak ada', () {
      for (final empty in ['null', 'None', 'N/A', '-', 'tidak terlihat', 'Tidak ada']) {
        final p = PackagingInfo.tryParse({'resin_code': empty, 'is_multilayer': true});
        expect(p!.resinCode, isNull, reason: empty);
      }
    });

    test('is_multilayer hanya true jika boolean true', () {
      expect(PackagingInfo.tryParse({'resin_code': '5 (PP)', 'is_multilayer': 'true'})!.isMultilayer, isFalse);
      expect(PackagingInfo.tryParse({'resin_code': '5 (PP)', 'is_multilayer': 1})!.isMultilayer, isFalse);
      expect(PackagingInfo.tryParse({'resin_code': '5 (PP)', 'is_multilayer': true})!.isMultilayer, isTrue);
    });

    test('catatan dipotong 120 dan kode resin 40 karakter', () {
      final p = PackagingInfo.tryParse({
        'resin_code': 'X' * 100,
        'is_multilayer': true,
        'note': 'a' * 300,
      });
      expect(p!.note.length, 120);
      expect(p.resinCode!.length, 40);
    });
  });

  group('UpcycleIdea', () {
    Map<String, Object?> idea(String title, List<Object?> steps) => {'title': title, 'steps': steps};

    test('ide valid', () {
      final i = UpcycleIdea.tryParse(idea('Pot', ['a', 'b', 'c']));
      expect(i!.title, 'Pot');
      expect(i.steps, ['a', 'b', 'c']);
    });

    test('maksimal 2 ide', () {
      final list = UpcycleIdea.parseList([
        idea('A', ['1', '2']),
        idea('B', ['1', '2']),
        idea('C', ['1', '2']),
      ]);
      expect(list.map((i) => i.title), ['A', 'B']);
    });

    test('langkah dipotong 4 dan judul 60 karakter', () {
      final i = UpcycleIdea.tryParse(idea('J' * 200, ['1', '2', '3', '4', '5', '6']));
      expect(i!.steps.length, 4);
      expect(i.title.length, 60);
    });

    test('tanpa judul atau kurang dari 2 langkah dibuang', () {
      final list = UpcycleIdea.parseList([
        idea('', ['1', '2']),
        idea('Satu langkah', ['1']),
        idea('Langkah kosong', ['1', '', '  ']),
        idea('Valid', ['1', '2']),
      ]);
      expect(list.map((i) => i.title), ['Valid']);
    });

    test('bukan list atau elemen aneh tidak membuat crash', () {
      expect(UpcycleIdea.parseList('teks'), isEmpty);
      expect(UpcycleIdea.parseList(null), isEmpty);
      expect(UpcycleIdea.parseList([null, 'x', 3, idea('Valid', ['1', '2'])]).length, 1);
    });
  });

  group('ClassificationResult dengan field baru', () {
    test('hasil lengkap anorganik', () {
      final r = ClassificationResult.fromJson(json());
      expect(r.material, WasteMaterial.pet);
      expect(r.packaging!.resinCode, '1 (PET)');
      expect(r.upcycleIdeas, hasLength(1));
    });

    test('respons lama tanpa field baru tetap valid dengan nilai bawaan', () {
      final old = json()
        ..remove('material')
        ..remove('packaging')
        ..remove('upcycle_ideas');
      final r = ClassificationResult.fromJson(old);
      expect(r.material, WasteMaterial.none);
      expect(r.packaging, isNull);
      expect(r.upcycleIdeas, isEmpty);
    });

    test('baterai (B3): kreasi dan bahan dikosongkan walau server mengirimnya', () {
      final r = ClassificationResult.fromJson(json(category: 'b3', material: 'logam_lain'));
      expect(r.category, WasteCategory.b3);
      expect(r.upcycleIdeas, isEmpty);
      expect(r.material, WasteMaterial.none);
    });

    test('kreasi dikosongkan untuk semua kategori selain anorganik', () {
      for (final c in ['organik', 'b3', 'residu', 'tidak_yakin']) {
        expect(ClassificationResult.fromJson(json(category: c)).upcycleIdeas, isEmpty, reason: c);
      }
    });

    test('sachet (residu): info multilayer tetap ada', () {
      final r = ClassificationResult.fromJson(
        json(
          category: 'residu',
          packaging: {'resin_code': null, 'is_multilayer': true, 'note': 'Berlapis foil.'},
        ),
      );
      expect(r.packaging!.isMultilayer, isTrue);
      expect(r.upcycleIdeas, isEmpty);
    });

    test('field baru yang rusak tidak menggagalkan seluruh hasil', () {
      final r = ClassificationResult.fromJson(
        json(material: 123, packaging: 'oops', ideas: {'bukan': 'list'}),
      );
      expect(r.itemName, 'Botol plastik PET');
      expect(r.material, WasteMaterial.none);
      expect(r.packaging, isNull);
      expect(r.upcycleIdeas, isEmpty);
    });
  });
}
