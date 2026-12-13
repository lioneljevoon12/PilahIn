import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';

Map<String, Object?> validJson() => {
      'item_name': 'Botol plastik PET',
      'category': 'anorganik',
      'confidence': 'tinggi',
      'disposal_steps': ['Kosongkan isi botol.', 'Bilas.', 'Pipihkan.', 'Setor ke bank sampah.'],
      'recycle_tips': ['Jadikan pot tanaman.'],
      'impact_fact': 'Plastik butuh ratusan tahun untuk terurai.',
    };

void main() {
  group('ClassificationResult.fromJson', () {
    test('mengurai payload yang valid', () {
      final result = ClassificationResult.fromJson(validJson());
      expect(result.itemName, 'Botol plastik PET');
      expect(result.category, WasteCategory.anorganik);
      expect(result.confidence, ConfidenceLevel.tinggi);
      expect(result.disposalSteps, hasLength(4));
      expect(result.recycleTips, ['Jadikan pot tanaman.']);
      expect(result.impactFact, startsWith('Plastik'));
    });

    test('menerima semua kategori yang dikenal', () {
      for (final category in WasteCategory.values) {
        final json = validJson()..['category'] = category.value;
        expect(ClassificationResult.fromJson(json).category, category);
      }
    });

    test('kategori dinormalkan (spasi dan huruf besar)', () {
      final json = validJson()..['category'] = '  B3 ';
      expect(ClassificationResult.fromJson(json).category, WasteCategory.b3);
    });

    test('kategori tak dikenal ditolak sebagai invalidResponse', () {
      final json = validJson()..['category'] = 'logam';
      expect(
        () => ClassificationResult.fromJson(json),
        throwsA(
          isA<ClassifyException>().having((e) => e.kind, 'kind', ErrorKind.invalidResponse),
        ),
      );
    });

    test('kategori hilang ditolak', () {
      final json = validJson()..remove('category');
      expect(() => ClassificationResult.fromJson(json), throwsA(isA<ClassifyException>()));
    });

    test('item_name kosong atau hanya spasi ditolak', () {
      final json = validJson()..['item_name'] = '   ';
      expect(() => ClassificationResult.fromJson(json), throwsA(isA<ClassifyException>()));
    });

    test('data yang bukan objek ditolak', () {
      for (final bad in <Object?>[null, 'teks', 42, <Object?>[]]) {
        expect(
          () => ClassificationResult.fromJson(bad),
          throwsA(
            isA<ClassifyException>().having((e) => e.kind, 'kind', ErrorKind.invalidResponse),
          ),
        );
      }
    });

    test('confidence tak dikenal atau hilang menjadi sedang', () {
      final unknown = validJson()..['confidence'] = 'pasti';
      expect(ClassificationResult.fromJson(unknown).confidence, ConfidenceLevel.sedang);
      final missing = validJson()..remove('confidence');
      expect(ClassificationResult.fromJson(missing).confidence, ConfidenceLevel.sedang);
    });

    test('disposal_steps dipotong maksimal 4', () {
      final json = validJson()..['disposal_steps'] = ['1', '2', '3', '4', '5', '6'];
      expect(ClassificationResult.fromJson(json).disposalSteps, ['1', '2', '3', '4']);
    });

    test('recycle_tips dipotong maksimal 3', () {
      final json = validJson()..['recycle_tips'] = ['a', 'b', 'c', 'd'];
      expect(ClassificationResult.fromJson(json).recycleTips, ['a', 'b', 'c']);
    });

    test('elemen bukan string atau kosong dibuang dan teks dirapikan', () {
      final json = validJson()..['disposal_steps'] = ['  Bilas  ', '', 7, null, 'Setor'];
      expect(ClassificationResult.fromJson(json).disposalSteps, ['Bilas', 'Setor']);
    });

    test('disposal_steps hilang menjadi dua langkah bawaan', () {
      final json = validJson()..remove('disposal_steps');
      expect(ClassificationResult.fromJson(json).disposalSteps, hasLength(2));
    });

    test('recycle_tips hilang atau bukan list menjadi kosong', () {
      final missing = validJson()..remove('recycle_tips');
      expect(ClassificationResult.fromJson(missing).recycleTips, isEmpty);
      final wrongType = validJson()..['recycle_tips'] = 'bukan list';
      expect(ClassificationResult.fromJson(wrongType).recycleTips, isEmpty);
    });

    test('impact_fact kosong menjadi teks bawaan', () {
      final json = validJson()..['impact_fact'] = '';
      expect(ClassificationResult.fromJson(json).impactFact, isNotEmpty);
    });

    test('field tambahan dari server diabaikan', () {
      final json = validJson()..['field_baru'] = {'a': 1};
      expect(() => ClassificationResult.fromJson(json), returnsNormally);
    });
  });

  group('ClassifyException', () {
    test('foto bermasalah tidak boleh dicoba ulang dengan foto yang sama', () {
      const e = ClassifyException(ErrorKind.invalidFile, 't', 'm');
      expect(e.canRetryCurrentImage, isFalse);
      expect(e.isTransient, isFalse);
    });

    test('hanya timeout, respons rusak, dan error server yang sementara', () {
      for (final kind in ErrorKind.values) {
        final e = ClassifyException(kind, 't', 'm');
        final expected = kind == ErrorKind.timeout ||
            kind == ErrorKind.invalidResponse ||
            kind == ErrorKind.serverError;
        expect(e.isTransient, expected, reason: '$kind');
      }
    });
  });
}
