import 'dart:async';

import 'package:dio/dio.dart';

import '../core/config.dart';
import '../core/errors.dart';
import '../models/classification_result.dart';
import '../models/enums.dart';
import '../models/prepared_image.dart';

/// Mengembalikan `true` jika perangkat punya jaringan.
typedef ConnectivityCheck = Future<bool> Function();

/// Memetakan respons non-2xx dari server ke [ClassifyException].
///
/// Dipisah sebagai fungsi tersendiri agar mudah dites. Tabelnya mengikuti PRD bagian 5.
ClassifyException mapStatusToException(int status, Object? body) {
  String? serverMessage;
  String? serverDetail;
  if (body is Map) {
    final error = body['error'];
    final detail = body['detail'];
    if (error is String && error.trim().isNotEmpty) serverMessage = error.trim();
    if (detail is String && detail.trim().isNotEmpty) serverDetail = detail.trim();
  }

  switch (status) {
    case 400:
      return ClassifyException(
        ErrorKind.invalidFile,
        'Foto tidak valid',
        serverMessage ?? 'Foto tidak dapat diproses oleh server.',
        detail: serverDetail,
      );
    case 413:
      return ClassifyException(
        ErrorKind.invalidFile,
        'Foto tidak valid',
        serverMessage ?? 'Ukuran foto melebihi batas yang diizinkan.',
        detail: serverDetail,
      );
    case 429:
      return const ClassifyException(
        ErrorKind.rateLimit,
        'Terlalu banyak permintaan',
        'Kamu mengirim terlalu banyak foto dalam satu menit. Tunggu sebentar lalu coba lagi.',
      );
    case 504:
      return ClassifyException(
        ErrorKind.timeout,
        'Waktu analisis habis',
        'Analisis AI melebihi batas waktu 20 detik. Silakan coba lagi.',
        detail: serverDetail,
      );
    default:
      return ClassifyException(
        ErrorKind.serverError,
        'Gagal menganalisis foto',
        serverMessage ?? 'Server mengalami kendala saat menganalisis foto.',
        detail: serverDetail ?? 'HTTP $status',
      );
  }
}

/// Klien untuk `POST /api/classify`.
class ApiClient {
  ApiClient({
    required Dio dio,
    required ConnectivityCheck isOnline,
    Duration requestTimeout = AppConfig.requestTimeout,
    Duration retryDelay = AppConfig.retryDelay,
    int maxRetries = AppConfig.maxRetries,
  })  : _dio = dio,
        _isOnline = isOnline,
        _requestTimeout = requestTimeout,
        _retryDelay = retryDelay,
        _maxRetries = maxRetries;

  final Dio _dio;
  final ConnectivityCheck _isOnline;
  final Duration _requestTimeout;
  final Duration _retryDelay;
  final int _maxRetries;

  /// Mengklasifikasi foto. Kegagalan sementara (timeout, respons rusak, error server)
  /// dicoba ulang otomatis; offline, foto tidak valid, dan rate limit tidak.
  Future<ClassificationResult> classify(PreparedImage image) async {
    ClassifyException? lastError;
    for (var attempt = 0; attempt <= _maxRetries; attempt++) {
      try {
        return await _attempt(image);
      } on ClassifyException catch (e) {
        lastError = e;
        if (!e.isTransient) rethrow;
        if (attempt < _maxRetries) {
          await Future<void>.delayed(_retryDelay);
        }
      }
    }
    throw lastError!;
  }

  Future<ClassificationResult> _attempt(PreparedImage image) async {
    if (!await _isOnline()) {
      throw const ClassifyException(
        ErrorKind.offline,
        'Tidak ada koneksi internet',
        'Pastikan perangkatmu terhubung ke internet lalu coba lagi.',
      );
    }

    final cancelToken = CancelToken();
    var timedOut = false;
    final timer = Timer(_requestTimeout, () {
      timedOut = true;
      cancelToken.cancel('timeout');
    });

    try {
      final response = await _dio.post<Object?>(
        '/api/classify',
        data: {'imageBase64': image.base64, 'mimeType': image.mimeType},
        cancelToken: cancelToken,
        options: Options(
          contentType: Headers.jsonContentType,
          responseType: ResponseType.json,
          // Status dipetakan sendiri lewat mapStatusToException.
          validateStatus: (_) => true,
        ),
      );

      final status = response.statusCode ?? 0;
      if (status >= 200 && status < 300) {
        return ClassificationResult.fromJson(response.data);
      }
      throw mapStatusToException(status, response.data);
    } on DioException catch (e) {
      throw _mapDioException(e, timedOut: timedOut);
    } finally {
      timer.cancel();
    }
  }

  ClassifyException _mapDioException(DioException e, {required bool timedOut}) {
    final isTimeout = timedOut ||
        e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout;

    if (isTimeout) {
      return const ClassifyException(
        ErrorKind.timeout,
        'Waktu analisis habis',
        'Koneksi sedang lambat sehingga analisis melebihi 20 detik. Silakan coba lagi.',
      );
    }

    if (e.type == DioExceptionType.connectionError) {
      return ClassifyException(
        ErrorKind.serverError,
        'Server tidak dapat dihubungi',
        'Aplikasi tidak bisa terhubung ke server. Silakan coba lagi nanti.',
        detail: e.message ?? e.error?.toString(),
      );
    }

    return ClassifyException(
      ErrorKind.serverError,
      'Gagal menganalisis gambar',
      'Terjadi kendala saat menganalisis sampah. Silakan coba lagi.',
      detail: '${e.type.name}: ${e.message ?? e.error ?? ''}',
    );
  }
}
