import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/follow_up.dart';
import 'package:pilahin/services/api_client.dart';

import '../helpers/fake_http.dart';

void main() {
  group('ApiClient.classify', () {
    test('200 dengan hasil valid â†’ ClassificationResult', () async {
      final t = buildClient((_) async => jsonResponse(200, validResult()));
      final result = await t.client.classify(image);
      expect(result.itemName, 'Botol plastik PET');
      expect(result.category, WasteCategory.anorganik);
      expect(t.adapter.calls, 1);
    });

    test('mengirim body, path, dan header yang benar', () async {
      final t = buildClient((_) async => jsonResponse(200, validResult()));
      await t.client.classify(image);
      final request = t.adapter.lastRequest!;
      expect(request.method, 'POST');
      expect(request.path, '/api/classify');
      expect(request.data, {'imageBase64': 'QUJD', 'mimeType': 'image/jpeg', 'allowFollowUp': true});
      expect(request.contentType, contains('application/json'));
    });

    test('400 â†’ invalidFile, tidak diulang', () async {
      final t = buildClient(
        (_) async => jsonResponse(400, {'error': 'Data foto tidak valid.', 'detail': 'MimeType: x'}),
      );
      await expectLater(t.client.classify(image), failsWith(ErrorKind.invalidFile));
      expect(t.adapter.calls, 1);
    });

    test('pesan error dari server ikut diteruskan pada 400', () async {
      final t = buildClient((_) async => jsonResponse(400, {'error': 'Data foto tidak valid.'}));
      try {
        await t.client.classify(image);
        fail('seharusnya gagal');
      } on ClassifyException catch (e) {
        expect(e.message, 'Data foto tidak valid.');
      }
    });

    test('429 â†’ rateLimit, tidak diulang', () async {
      final t = buildClient((_) async => jsonResponse(429, {'error': 'Terlalu banyak'}));
      await expectLater(t.client.classify(image), failsWith(ErrorKind.rateLimit));
      expect(t.adapter.calls, 1);
    });

    test('504 â†’ timeout, diulang satu kali', () async {
      final t = buildClient((_) async => jsonResponse(504, {'error': 'Lama'}));
      await expectLater(t.client.classify(image), failsWith(ErrorKind.timeout));
      expect(t.adapter.calls, 2);
    });

    test('500 â†’ serverError, diulang satu kali', () async {
      final t = buildClient((_) async => jsonResponse(500, {'error': 'Rusak'}));
      await expectLater(t.client.classify(image), failsWith(ErrorKind.serverError));
      expect(t.adapter.calls, 2);
    });

    test('502 â†’ serverError', () async {
      final t = buildClient((_) async => jsonResponse(502, {'error': 'Gemini gagal'}));
      await expectLater(t.client.classify(image), failsWith(ErrorKind.serverError));
    });

    test('gagal lalu berhasil pada percobaan kedua', () async {
      var n = 0;
      final t = buildClient((_) async {
        n++;
        return n == 1 ? jsonResponse(500, {'error': 'Sesaat'}) : jsonResponse(200, validResult());
      });
      final result = await t.client.classify(image);
      expect(result.category, WasteCategory.anorganik);
      expect(t.adapter.calls, 2);
    });

    test('200 tetapi kategori tidak dikenal â†’ invalidResponse, diulang', () async {
      final bad = validResult()..['category'] = 'logam';
      final t = buildClient((_) async => jsonResponse(200, bad));
      await expectLater(t.client.classify(image), failsWith(ErrorKind.invalidResponse));
      expect(t.adapter.calls, 2);
    });

    test('200 berisi HTML (bukan JSON) â†’ invalidResponse', () async {
      final t = buildClient(
        (_) async => ResponseBody.fromString(
          '<html>halo</html>',
          200,
          headers: {
            Headers.contentTypeHeader: ['text/html'],
          },
        ),
      );
      await expectLater(t.client.classify(image), failsWith(ErrorKind.invalidResponse));
    });

    test('tanpa jaringan â†’ offline, server tidak dipanggil', () async {
      final t = buildClient((_) async => jsonResponse(200, validResult()), online: false);
      await expectLater(t.client.classify(image), failsWith(ErrorKind.offline));
      expect(t.adapter.calls, 0);
    });

    test('server tidak terjangkau â†’ serverError "tidak dapat dihubungi"', () async {
      final t = buildClient((options) async {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          message: 'Connection refused',
        );
      });
      try {
        await t.client.classify(image);
        fail('seharusnya gagal');
      } on ClassifyException catch (e) {
        expect(e.kind, ErrorKind.serverError);
        expect(e.title, 'Server tidak dapat dihubungi');
        expect(e.detail, contains('Connection refused'));
      }
      expect(t.adapter.calls, 2);
    });

    test('permintaan yang menggantung melewati batas waktu â†’ timeout', () async {
      final never = Completer<ResponseBody>();
      final t = buildClient(
        (_) => never.future,
        maxRetries: 0,
        requestTimeout: const Duration(milliseconds: 50),
      );
      await expectLater(t.client.classify(image), failsWith(ErrorKind.timeout));
    });
  });

  group('ApiClient.classify dengan klarifikasi', () {
    test('putaran pertama mengizinkan pertanyaan lanjutan dan tanpa klarifikasi', () async {
      final t = buildClient((_) async => jsonResponse(200, validResult()));
      await t.client.classify(image);
      final data = t.adapter.lastRequest!.data as Map;
      expect(data['allowFollowUp'], true);
      expect(data.containsKey('clarification'), isFalse);
    });

    test('putaran kedua mengirim pertanyaan dan jawaban bersama gambar yang sama', () async {
      final t = buildClient((_) async => jsonResponse(200, validResult()));
      await t.client.classify(
        image,
        clarification: const Clarification(question: 'Botolnya masih ada isinya?', answer: 'Sudah kosong'),
      );
      final data = t.adapter.lastRequest!.data as Map;
      expect(data['imageBase64'], 'QUJD');
      expect(data['mimeType'], 'image/jpeg');
      expect(data['allowFollowUp'], true);
      expect(data['clarification'], {'question': 'Botolnya masih ada isinya?', 'answer': 'Sudah kosong'});
    });

    test('hasil dengan pertanyaan diurai dan diteruskan', () async {
      final withQuestion = validResult()
        ..['confidence'] = 'sedang'
        ..['follow_up'] = {
          'question': 'Botolnya masih ada isinya?',
          'options': ['Masih ada isi', 'Sudah kosong'],
        };
      final t = buildClient((_) async => jsonResponse(200, withQuestion));
      final result = await t.client.classify(image);
      expect(result.followUp, isNotNull);
      expect(result.followUp!.question, 'Botolnya masih ada isinya?');
      expect(result.followUp!.options, ['Masih ada isi', 'Sudah kosong']);
    });

    test('400 pada klarifikasi tetap dipetakan ke invalidFile dan tidak diulang', () async {
      final t = buildClient((_) async => jsonResponse(400, {'error': 'Klarifikasi tidak valid.'}));
      await expectLater(
        t.client.classify(image, clarification: const Clarification(question: 'q', answer: 'a')),
        failsWith(ErrorKind.invalidFile),
      );
      expect(t.adapter.calls, 1);
    });
  });

  group('ApiClient.classifyText', () {
    test('200 → ClassificationResult, memanggil /api/classify-text dengan body {text}', () async {
      final t = buildClient((_) async => jsonResponse(200, validResult()));
      final result = await t.client.classifyText('kardus pizza bekas');
      expect(result.itemName, 'Botol plastik PET');
      final request = t.adapter.lastRequest!;
      expect(request.method, 'POST');
      expect(request.path, '/api/classify-text');
      expect(request.data, {'text': 'kardus pizza bekas'});
      expect(request.contentType, contains('application/json'));
    });

    test('tidak mengirim field foto', () async {
      final t = buildClient((_) async => jsonResponse(200, validResult()));
      await t.client.classifyText('kaleng');
      final data = t.adapter.lastRequest!.data as Map;
      expect(data.containsKey('imageBase64'), isFalse);
      expect(data.containsKey('mimeType'), isFalse);
      expect(data.containsKey('allowFollowUp'), isFalse, reason: 'teks tidak memakai klarifikasi');
      expect(data.containsKey('clarification'), isFalse);
    });

    test('400 → invalidFile dengan judul "Teks tidak valid", tidak diulang', () async {
      final t = buildClient((_) async => jsonResponse(400, {'error': 'Teks terlalu pendek.'}));
      try {
        await t.client.classifyText('a');
        fail('seharusnya gagal');
      } on ClassifyException catch (e) {
        expect(e.kind, ErrorKind.invalidFile);
        expect(e.title, 'Teks tidak valid');
        expect(e.message, 'Teks terlalu pendek.');
      }
      expect(t.adapter.calls, 1);
    });

    test('429 → rateLimit dengan pesan yang tidak menyebut foto', () async {
      final t = buildClient((_) async => jsonResponse(429, {'error': 'x'}));
      try {
        await t.client.classifyText('kaleng');
        fail('seharusnya gagal');
      } on ClassifyException catch (e) {
        expect(e.kind, ErrorKind.rateLimit);
        expect(e.message.toLowerCase(), isNot(contains('foto')));
      }
      expect(t.adapter.calls, 1);
    });

    test('500 → serverError "Gagal menganalisis teks", diulang satu kali', () async {
      final t = buildClient((_) async => jsonResponse(500, <String, Object?>{}));
      try {
        await t.client.classifyText('kaleng');
        fail('seharusnya gagal');
      } on ClassifyException catch (e) {
        expect(e.kind, ErrorKind.serverError);
        expect(e.title, 'Gagal menganalisis teks');
      }
      expect(t.adapter.calls, 2);
    });

    test('offline → offline, server tidak dipanggil', () async {
      final t = buildClient((_) async => jsonResponse(200, validResult()), online: false);
      await expectLater(t.client.classifyText('kaleng'), failsWith(ErrorKind.offline));
      expect(t.adapter.calls, 0);
    });

    test('permintaan menggantung → timeout', () async {
      final never = Completer<ResponseBody>();
      final t = buildClient(
        (_) => never.future,
        maxRetries: 0,
        requestTimeout: const Duration(milliseconds: 50),
      );
      await expectLater(t.client.classifyText('kaleng'), failsWith(ErrorKind.timeout));
    });

    test('jalur foto tetap memakai /api/classify', () async {
      final t = buildClient((_) async => jsonResponse(200, validResult()));
      await t.client.classify(image);
      expect(t.adapter.lastRequest!.path, '/api/classify');
    });
  });

  group('mapStatusToException', () {
    test('413 â†’ invalidFile', () {
      expect(mapStatusToException(413, null).kind, ErrorKind.invalidFile);
    });

    test('status lain yang tak dikenal â†’ serverError dengan detail HTTP', () {
      final e = mapStatusToException(418, null);
      expect(e.kind, ErrorKind.serverError);
      expect(e.detail, 'HTTP 418');
    });

    test('isText mengganti kata foto menjadi teks', () {
      expect(mapStatusToException(400, null, isText: true).title, 'Teks tidak valid');
      expect(mapStatusToException(400, null).title, 'Foto tidak valid');
      expect(mapStatusToException(500, null, isText: true).title, 'Gagal menganalisis teks');
      expect(mapStatusToException(500, null).title, 'Gagal menganalisis foto');
    });

    test('body bukan Map tidak membuat crash', () {
      expect(() => mapStatusToException(500, 'teks biasa'), returnsNormally);
      expect(() => mapStatusToException(500, null), returnsNormally);
    });
  });
}
