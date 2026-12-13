import 'package:dio/dio.dart';

import '../models/material_price.dart';

/// Kota yang diminta tidak dikenal server. [cities] adalah daftar yang tersedia.
class UnknownCityException implements Exception {
  const UnknownCityException(this.cities);

  final List<CityOption> cities;

  @override
  String toString() => 'UnknownCityException(${cities.map((c) => c.id).join(', ')})';
}

/// Mengambil tabel harga dari `GET /api/prices`.
class PriceService {
  PriceService(this._dio);

  final Dio _dio;

  /// Melempar [UnknownCityException] untuk 404 (kota tak dikenal) dan [DioException] atau
  /// [FormatException] untuk kegagalan lain. Pemanggil menganggap kegagalan sebagai "tidak ada harga".
  Future<PriceTable> fetch(String city) async {
    final response = await _dio.get<Object?>(
      '/api/prices',
      queryParameters: {'city': city},
      options: Options(responseType: ResponseType.json, validateStatus: (_) => true),
    );

    final status = response.statusCode ?? 0;
    final data = response.data;

    if (status == 404) {
      throw UnknownCityException(PriceTable.parse(data).cities);
    }
    if (status < 200 || status >= 300) {
      throw DioException(
        requestOptions: response.requestOptions,
        response: response,
        message: 'HTTP $status saat mengambil harga',
      );
    }
    if (data is! Map) {
      throw const FormatException('Respons harga bukan objek JSON.');
    }
    return PriceTable.parse(data);
  }
}
