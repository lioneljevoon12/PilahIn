import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/services/price_service.dart';

import '../helpers/fake_http.dart';

// Semua angka di berkas tes ini adalah FIXTURE uji, bukan data harga.

({PriceService service, FakeAdapter adapter}) build(FakeHandler handler) {
  final adapter = FakeAdapter(handler);
  final dio = Dio(BaseOptions(baseUrl: 'http://test.local'))..httpClientAdapter = adapter;
  return (service: PriceService(dio), adapter: adapter);
}

Map<String, Object?> body() => {
      'city': 'surabaya',
      'cities': [{'id': 'surabaya', 'name': 'Surabaya'}],
      'prices': {
        'pet': {'min': 2000, 'max': 4000, 'weight_g_per_item': 20, 'sources': [], 'updated_at': null},
      },
    };

void main() {
  test('200 → PriceTable; memanggil GET /api/prices dengan query city', () async {
    final t = build((_) async => jsonResponse(200, body()));
    final table = await t.service.fetch('surabaya');

    expect(table.city, 'surabaya');
    expect(table.prices.keys.single, WasteMaterial.pet);
    final request = t.adapter.lastRequest!;
    expect(request.method, 'GET');
    expect(request.path, '/api/prices');
    expect(request.queryParameters, {'city': 'surabaya'});
  });

  test('200 dengan prices kosong → tabel tanpa harga, bukan error', () async {
    final t = build((_) async => jsonResponse(200, {'city': 'surabaya', 'cities': [], 'prices': {}}));
    final table = await t.service.fetch('surabaya');
    expect(table.hasPrices, isFalse);
  });

  test('404 → UnknownCityException membawa daftar kota yang tersedia', () async {
    final t = build((_) async => jsonResponse(404, {
          'error': 'Kota tidak tersedia.',
          'cities': [{'id': 'surabaya', 'name': 'Surabaya'}],
        }));
    await expectLater(
      t.service.fetch('atlantis'),
      throwsA(isA<UnknownCityException>().having((e) => e.cities.map((c) => c.id), 'cities', ['surabaya'])),
    );
  });

  test('500 → DioException', () async {
    final t = build((_) async => jsonResponse(500, {'error': 'rusak'}));
    await expectLater(t.service.fetch('surabaya'), throwsA(isA<DioException>()));
  });

  test('respons 200 yang bukan objek JSON → FormatException', () async {
    final t = build((_) async => jsonResponse(200, ['bukan', 'objek']));
    await expectLater(t.service.fetch('surabaya'), throwsA(isA<FormatException>()));
  });

  test('server tidak terjangkau → DioException', () async {
    final t = build((options) async {
      throw DioException(requestOptions: options, type: DioExceptionType.connectionError, message: 'ditolak');
    });
    await expectLater(t.service.fetch('surabaya'), throwsA(isA<DioException>()));
  });

  test('entri harga rusak di respons dibuang, bukan menggagalkan seluruh tabel', () async {
    final data = body();
    (data['prices'] as Map)['kardus'] = {'min': 900, 'max': 100}; // min > max
    final t = build((_) async => jsonResponse(200, data));
    final table = await t.service.fetch('surabaya');
    expect(table.prices.keys.toList(), [WasteMaterial.pet]);
  });
}
