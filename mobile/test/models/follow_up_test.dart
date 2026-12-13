import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/follow_up.dart';

Map<String, Object?> question({
  Object? q = 'Botolnya masih ada isinya?',
  Object? options = const ['Masih ada isi', 'Sudah kosong'],
}) =>
    {'question': q, 'options': options};

Map<String, Object?> resultJson({
  String category = 'anorganik',
  String confidence = 'sedang',
  Object? followUp,
}) =>
    {
      'item_name': 'Botol plastik',
      'category': category,
      'confidence': confidence,
      'disposal_steps': ['Bilas.'],
      'recycle_tips': <String>[],
      'impact_fact': 'Fakta.',
      'follow_up': followUp ?? question(),
    };

void main() {
  group('FollowUp.tryParse', () {
    test('pertanyaan dan pilihan valid', () {
      final f = FollowUp.tryParse(question())!;
      expect(f.question, 'Botolnya masih ada isinya?');
      expect(f.options, ['Masih ada isi', 'Sudah kosong']);
    });

    test('bukan objek atau pertanyaan kosong menjadi null', () {
      for (final bad in <Object?>[null, 'teks', 5, <Object?>[], true]) {
        expect(FollowUp.tryParse(bad), isNull);
      }
      expect(FollowUp.tryParse(question(q: '   ')), isNull);
      expect(FollowUp.tryParse(question(q: 7)), isNull);
      expect(FollowUp.tryParse({'options': ['a', 'b']}), isNull);
    });

    test('kurang dari 2 pilihan menjadi null', () {
      expect(FollowUp.tryParse(question(options: ['Satu'])), isNull);
      expect(FollowUp.tryParse(question(options: <String>[])), isNull);
      expect(FollowUp.tryParse(question(options: 'bukan list')), isNull);
      expect(FollowUp.tryParse({'question': 'Tanya?'}), isNull);
    });

    test('pilihan kosong, bukan string, dan kembar dibuang', () {
      final f = FollowUp.tryParse(question(options: ['Ya', '  ', 7, null, 'ya', 'YA ', 'Tidak']))!;
      expect(f.options, ['Ya', 'Tidak']);
    });

    test('pilihan dipotong ke maksimal 4', () {
      final f = FollowUp.tryParse(question(options: ['a', 'b', 'c', 'd', 'e', 'f']))!;
      expect(f.options, ['a', 'b', 'c', 'd']);
    });

    test('panjang dibatasi: pertanyaan 100, pilihan 40', () {
      final f = FollowUp.tryParse({
        'question': 'Q' * 300,
        'options': ['O' * 200, 'P' * 200],
      })!;
      expect(f.question.length, 100);
      expect(f.options.first.length, 40);
    });

    test('spasi dan baris baru dirapikan', () {
      final f = FollowUp.tryParse({'question': ' Masih\n\nada   isi? ', 'options': ['Ya\t', ' Tidak ']})!;
      expect(f.question, 'Masih ada isi?');
      expect(f.options, ['Ya', 'Tidak']);
    });
  });

  group('Clarification', () {
    test('toJson hanya memuat pertanyaan dan jawaban', () {
      const c = Clarification(question: 'Ada isinya?', answer: 'Kosong');
      expect(c.toJson(), {'question': 'Ada isinya?', 'answer': 'Kosong'});
    });
  });

  group('ClassificationResult.followUp', () {
    test('sedang dan rendah pada sampah yang dikenali: pertanyaan dipertahankan', () {
      for (final confidence in ['sedang', 'rendah']) {
        final r = ClassificationResult.fromJson(resultJson(confidence: confidence));
        expect(r.followUp, isNotNull, reason: confidence);
      }
    });

    test('semua kategori sampah nyata boleh bertanya', () {
      for (final category in ['organik', 'anorganik', 'b3', 'residu']) {
        expect(ClassificationResult.fromJson(resultJson(category: category)).followUp, isNotNull, reason: category);
      }
    });

    test('confidence tinggi: pertanyaan dibuang walau server mengirimnya', () {
      expect(ClassificationResult.fromJson(resultJson(confidence: 'tinggi')).followUp, isNull);
    });

    test('tidak_yakin tidak pernah bertanya, apa pun confidence-nya', () {
      for (final confidence in ['tinggi', 'sedang', 'rendah']) {
        final r = ClassificationResult.fromJson(resultJson(category: 'tidak_yakin', confidence: confidence));
        expect(r.followUp, isNull, reason: confidence);
      }
    });

    test('respons tanpa field follow_up (klien/server lama) tidak bertanya', () {
      final json = resultJson()..remove('follow_up');
      expect(ClassificationResult.fromJson(json).followUp, isNull);
    });

    test('follow_up rusak tidak menggagalkan hasil', () {
      final r = ClassificationResult.fromJson(resultJson(followUp: question(options: ['Satu'])));
      expect(r.itemName, 'Botol plastik');
      expect(r.followUp, isNull);
    });

    test('confidence yang hilang menjadi sedang sehingga masih boleh bertanya', () {
      final json = resultJson()..remove('confidence');
      final r = ClassificationResult.fromJson(json);
      expect(r.confidence, ConfidenceLevel.sedang);
      expect(r.followUp, isNotNull);
    });

    test('withoutFollowUp menghapus pertanyaan dan mempertahankan semua field lain', () {
      final original = ClassificationResult.fromJson(resultJson());
      final plain = original.withoutFollowUp();
      expect(plain.followUp, isNull);
      expect(plain.itemName, original.itemName);
      expect(plain.category, original.category);
      expect(plain.confidence, original.confidence);
      expect(plain.disposalSteps, original.disposalSteps);
      expect(plain.recycleTips, original.recycleTips);
      expect(plain.impactFact, original.impactFact);
      expect(plain.material, original.material);
      expect(plain.upcycleIdeas, original.upcycleIdeas);
    });
  });
}
