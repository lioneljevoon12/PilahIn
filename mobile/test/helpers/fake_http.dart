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
  AuthHeaderProvider? authHeaders,
}) {
  final adapter = FakeAdapter(handler);
  final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))..httpClientAdapter = adapter;
  final client = ApiClient(
    dio: dio,
    isOnline: () async => online,
    retryDelay: Duration.zero,
    maxRetries: maxRetries,
    requestTimeout: requestTimeout,
    authHeaders: authHeaders,
  );
  return (client: client, adapter: adapter);
}

Matcher failsWith(ErrorKind kind) =>
    throwsA(isA<ClassifyException>().having((e) => e.kind, 'kind', kind));

