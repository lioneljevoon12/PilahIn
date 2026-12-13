import 'dart:async';

import 'package:dio/dio.dart';

import '../core/config.dart';
import '../core/errors.dart';
import '../models/audit_result.dart';
import '../models/classification_result.dart';
import '../models/enums.dart';
import '../models/follow_up.dart';
import '../models/prepared_image.dart';

/// Mengembalikan `true` jika perangkat punya jaringan.
typedef ConnectivityCheck = Future<bool> Function();

/// Header identitas (`Authorization`, `X-Firebase-AppCheck`) untuk satu permintaan. Kosong bila
/// identitas belum siap. [forceRefresh] meminta token baru (setelah 401/403). Tidak boleh melempar.
typedef AuthHeaderProvider = Future<Map<String, String>> Function({required bool forceRefresh});

/// Pesan untuk pengguna saat server menolak identitas aplikasi.
const String unauthorizedMessage = 'Tidak bisa memverifikasi aplikasi. Coba lagi nanti.';

/// Memetakan respons non-2xx dari server ke [ClassifyException].
///
/// Dipisah sebagai fungsi tersendiri agar mudah dites. Tabelnya mengikuti PRD bagian 5.
/// [isText] mengubah judul dan pesan agar menyebut "teks" alih-alih "foto".
ClassifyException mapStatusToException(int status, Object? body, {bool isText = false}) {
  String? serverMessage;
  String? serverDetail;
  String? serverCode;
  if (body is Map) {
    final error = body['error'];
    final detail = body['detail'];
    final code = body['code'];
    if (code is String && code.isNotEmpty) serverCode = code;
    if (error is String && error.trim().isNotEmpty) serverMessage = error.trim();
    if (detail is String && detail.trim().isNotEmpty) serverDetail = detail.trim();
  }

  final input = isText ? 'teks' : 'foto';

  switch (status) {
    case 400:
      return ClassifyException(
        ErrorKind.invalidFile,
        isText ? 'Teks tidak valid' : 'Foto tidak valid',
        serverMessage ?? (isText ? 'Teks tidak dapat diproses oleh server.' : 'Foto tidak dapat diproses oleh server.'),
        detail: serverDetail,
      );
    case 413:
      return ClassifyException(
        ErrorKind.invalidFile,
        isText ? 'Teks tidak valid' : 'Foto tidak valid',
        serverMessage ?? 'Ukuran data melebihi batas yang diizinkan.',
        detail: serverDetail,
      );
    case 401:
    case 403:
      return ClassifyException(
        ErrorKind.unauthorized,
        'Verifikasi aplikasi gagal',
        unauthorizedMessage,
        detail: serverDetail ?? 'HTTP $status',
      );
    case 429:
      if (serverCode == 'daily_quota') {
        return ClassifyException(
          ErrorKind.quotaExceeded,
          'Batas harian tercapai',
          serverMessage ?? 'Batas pemakaian harianmu sudah tercapai. Coba lagi besok.',
        );
      }
      return ClassifyException(
        ErrorKind.rateLimit,
        'Terlalu banyak permintaan',
        isText
            ? 'Kamu mengirim terlalu banyak permintaan dalam satu menit. Tunggu sebentar lalu coba lagi.'
            : 'Kamu mengirim terlalu banyak foto dalam satu menit. Tunggu sebentar lalu coba lagi.',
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
        'Gagal menganalisis $input',
        serverMessage ?? 'Server mengalami kendala saat menganalisis $input.',
        detail: serverDetail ?? 'HTTP $status',
      );
  }
}

/// Klien untuk `POST /api/classify` (foto), `POST /api/classify-text` (teks), dan
/// `POST /api/audit` (isi tong sampah).
class ApiClient {
  ApiClient({
    required Dio dio,
    required ConnectivityCheck isOnline,
    Duration requestTimeout = AppConfig.requestTimeout,
    Duration retryDelay = AppConfig.retryDelay,
    int maxRetries = AppConfig.maxRetries,
    AuthHeaderProvider? authHeaders,
  })  : _dio = dio,
        _isOnline = isOnline,
        _authHeaders = authHeaders,
        _requestTimeout = requestTimeout,
        _retryDelay = retryDelay,
        _maxRetries = maxRetries;

  final Dio _dio;
  final ConnectivityCheck _isOnline;
  final Duration _requestTimeout;
  final Duration _retryDelay;
  final int _maxRetries;
  final AuthHeaderProvider? _authHeaders;

  /// Mengklasifikasi foto. Kegagalan sementara (timeout, respons rusak, error server)
  /// dicoba ulang otomatis; offline, input tidak valid, dan rate limit tidak.
  ///
  /// App ini selalu mengizinkan pertanyaan lanjutan (`allowFollowUp`). Pada putaran kedua,
  /// [clarification] menyertakan pertanyaan dan jawaban pengguna; server lalu wajib
  /// memberi hasil final tanpa bertanya lagi.
  Future<ClassificationResult> classify(PreparedImage image, {Clarification? clarification}) {
    return _withRetry(
      path: '/api/classify',
      body: {
        'imageBase64': image.base64,
        'mimeType': image.mimeType,
        'allowFollowUp': true,
        if (clarification != null) 'clarification': clarification.toJson(),
      },
      isText: false,
      parse: ClassificationResult.fromJson,
    );
  }

  /// Mengaudit isi satu kantong/tong dari foto: daftar benda (maks 8) dengan kategorinya.
  ///
  /// [declaredBin] opsional. Bila ada, benda yang tidak cocok ditandai salah tempat.
  /// Tidak ada pertanyaan lanjutan pada mode ini.
  Future<AuditResult> audit(PreparedImage image, {DeclaredBin? declaredBin}) {
    return _withRetry<AuditResult>(
      path: '/api/audit',
      body: {
        'imageBase64': image.base64,
        'mimeType': image.mimeType,
        if (declaredBin != null) 'declaredBin': declaredBin.value,
      },
      isText: false,
      parse: (data) => AuditResult.fromJson(data, declaredBin: declaredBin),
    );
  }

  /// Mengklasifikasi benda dari deskripsi teks (tanpa foto).
  Future<ClassificationResult> classifyText(String text) {
    return _withRetry(
      path: '/api/classify-text',
      body: {'text': text},
      isText: true,
      parse: ClassificationResult.fromJson,
    );
  }

  Future<T> _withRetry<T>({
    required String path,
    required Map<String, Object?> body,
    required bool isText,
    required T Function(Object? data) parse,
  }) async {
    ClassifyException? lastError;
    for (var attempt = 0; attempt <= _maxRetries; attempt++) {
      try {
        return await _attempt<T>(path, body, isText: isText, parse: parse);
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

  Future<T> _attempt<T>(
    String path,
    Map<String, Object?> body, {
    required bool isText,
    required T Function(Object? data) parse,
  }) async {
    if (!await _isOnline()) {
      throw const ClassifyException(
        ErrorKind.offline,
        'Tidak ada koneksi internet',
        'Pastikan perangkatmu terhubung ke internet lalu coba lagi.',
      );
    }

    var forceRefresh = false;
    for (var round = 0;; round++) {
      final headers = await _identityHeaders(forceRefresh);

      final cancelToken = CancelToken();
      var timedOut = false;
      final timer = Timer(_requestTimeout, () {
        timedOut = true;
        cancelToken.cancel('timeout');
      });

      try {
        final response = await _dio.post<Object?>(
          path,
          data: body,
          cancelToken: cancelToken,
          options: Options(
            headers: headers.isEmpty ? null : headers,
            contentType: Headers.jsonContentType,
            responseType: ResponseType.json,
            // Status dipetakan sendiri lewat mapStatusToException.
            validateStatus: (_) => true,
          ),
        );

        final status = response.statusCode ?? 0;
        if (status >= 200 && status < 300) {
          return parse(response.data);
        }

        // Identitas ditolak padahal kita mengirimnya: segarkan token SEKALI lalu coba lagi.
        // Tanpa identitas (belum siap), mengulang tidak ada gunanya.
        if (round == 0 && (status == 401 || status == 403) && headers.isNotEmpty) {
          forceRefresh = true;
          continue;
        }
        throw mapStatusToException(status, response.data, isText: isText);
      } on DioException catch (e) {
        throw _mapDioException(e, timedOut: timedOut, isText: isText);
      } finally {
        timer.cancel();
      }
    }
  }

  /// Header identitas untuk satu permintaan. Tidak pernah melempar; kosong jika tidak tersedia.
  Future<Map<String, String>> _identityHeaders(bool forceRefresh) async {
    final provider = _authHeaders;
    if (provider == null) return const {};
    try {
      return await provider(forceRefresh: forceRefresh);
    } catch (_) {
      return const {};
    }
  }

  ClassifyException _mapDioException(
    DioException e, {
    required bool timedOut,
    required bool isText,
  }) {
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
      isText ? 'Gagal menganalisis teks' : 'Gagal menganalisis gambar',
      'Terjadi kendala saat menganalisis sampah. Silakan coba lagi.',
      detail: '${e.type.name}: ${e.message ?? e.error ?? ''}',
    );
  }
}
