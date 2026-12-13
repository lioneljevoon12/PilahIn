import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/prepared_image.dart';
import 'package:pilahin/services/api_client.dart';

typedef FakeHandler = Future<ResponseBody> Function(RequestOptions options);

/// Adapter HTTP palsu: mencatat jumlah panggilan dan menjawab sesuai [handler].
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  final FakeHandler handler;
  int calls = 0;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    calls++;
    lastRequest = options;
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(int status, Object? body) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

Map<String, Object?> validResult() => {
      'item_name': 'Botol plastik PET',
      'category': 'anorganik',
      'confidence': 'tinggi',
      'disposal_steps': ['Bilas.', 'Pipihkan.'],
      'recycle_tips': ['Jadikan pot.'],
      'impact_fact': 'Fakta.',
    };

final image = PreparedImage(
  base64: 'QUJD',
  mimeType: 'image/jpeg',
  previewBytes: Uint8List.fromList([1, 2, 3]),
);

({ApiClient client, FakeAdapter adapter}) buildClient(
  FakeHandler handler, {
  bool online = true,
  int maxRetries = 1,
  Duration requestTimeout = const Duration(seconds: 5),
}) {
  final adapter = FakeAdapter(handler);
  final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))..httpClientAdapter = adapter;
  final client = ApiClient(
    dio: dio,
    isOnline: () async => online,
    retryDelay: Duration.zero,
    maxRetries: maxRetries,
    requestTimeout: requestTimeout,
  );
  return (client: client, adapter: adapter);
}

Matcher failsWith(ErrorKind kind) =>
    throwsA(isA<ClassifyException>().having((e) => e.kind, 'kind', kind));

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
      expect(request.data, {'imageBase64': 'QUJD', 'mimeType': 'image/jpeg'});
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

  group('mapStatusToException', () {
    test('413 â†’ invalidFile', () {
      expect(mapStatusToException(413, null).kind, ErrorKind.invalidFile);
    });

    test('status lain yang tak dikenal â†’ serverError dengan detail HTTP', () {
      final e = mapStatusToException(418, null);
      expect(e.kind, ErrorKind.serverError);
      expect(e.detail, 'HTTP 418');
    });

    test('body bukan Map tidak membuat crash', () {
      expect(() => mapStatusToException(500, 'teks biasa'), returnsNormally);
      expect(() => mapStatusToException(500, null), returnsNormally);
    });
  });
}
