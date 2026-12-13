import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config.dart';
import '../core/server_address.dart';

/// Alamat server yang tersimpan saat app dibuka. `main()` mengisinya sebelum `runApp`, sehingga
/// permintaan pertama sudah memakai alamat yang benar.
final initialServerAddressProvider = Provider<String?>((ref) => null);

/// Alamat server yang diatur pengguna, atau `null` untuk memakai bawaan build.
///
/// Dipakai saat mencoba APK di HP dengan server di jaringan lokal (alamat IP bisa berganti)
/// tanpa membangun ulang app. Hanya dapat diubah dari build non-rilis.
class ServerAddressNotifier extends Notifier<String?> {
  @override
  String? build() => ref.watch(initialServerAddressProvider);

  /// Menyimpan alamat. Kembali `false` (tanpa mengubah apa pun) bila tidak valid.
  Future<bool> save(String raw) async {
    final normalized = normalizeServerAddress(raw);
    if (normalized == null) return false;

    state = normalized == AppConfig.apiBaseUrl ? null : normalized;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (state == null) {
        await prefs.remove(serverAddressKey);
      } else {
        await prefs.setString(serverAddressKey, normalized);
      }
    } catch (e) {
      debugPrint('[PilahIn] Gagal menyimpan alamat server: ${e.runtimeType}');
    }
    return true;
  }

  /// Kembali ke alamat bawaan build.
  Future<void> reset() async {
    state = null;
    try {
      await (await SharedPreferences.getInstance()).remove(serverAddressKey);
    } catch (e) {
      debugPrint('[PilahIn] Gagal menghapus alamat server: ${e.runtimeType}');
    }
  }
}

final serverAddressProvider = NotifierProvider<ServerAddressNotifier, String?>(ServerAddressNotifier.new);

/// Alamat server yang dipakai sekarang: pilihan pengguna, atau bawaan build.
final effectiveApiBaseUrlProvider = Provider<String>((ref) {
  return ref.watch(serverAddressProvider) ?? AppConfig.apiBaseUrl;
});

/// Muat alamat tersimpan. Dipanggil sekali di `main()`; kegagalan = bawaan build.
Future<String?> loadSavedServerAddress() async {
  try {
    final raw = (await SharedPreferences.getInstance()).getString(serverAddressKey);
    return raw == null ? null : normalizeServerAddress(raw);
  } catch (_) {
    return null;
  }
}

/// Hasil uji koneksi ke satu alamat server.
class ServerCheck {
  const ServerCheck({required this.ok, required this.message});

  final bool ok;
  final String message;
}

/// Menguji `GET /api/health` pada [baseUrl]. Tidak melempar. Bisa diganti di tes.
typedef ServerChecker = Future<ServerCheck> Function(String baseUrl);

final serverCheckerProvider = Provider<ServerChecker>((ref) {
  return (baseUrl) async {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 6),
        sendTimeout: const Duration(seconds: 6),
        validateStatus: (_) => true,
      ),
    );
    try {
      final response = await dio.get<Object?>('/api/health');
      final status = response.statusCode ?? 0;
      final body = response.data;
      if (status == 200 && body is Map && body['status'] == 'ok') {
        return const ServerCheck(ok: true, message: 'Tersambung. Server menjawab dengan baik.');
      }
      return ServerCheck(ok: false, message: 'Server menjawab tetapi bukan server PilahIn (HTTP $status).');
    } on DioException catch (e) {
      final reason = switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.sendTimeout =>
          'waktu habis. Periksa alamat, Wi-Fi yang sama, dan firewall',
        DioExceptionType.connectionError => 'tidak bisa terhubung. Server mati, alamat salah, atau diblokir firewall',
        _ => 'gagal (${e.type.name})',
      };
      return ServerCheck(ok: false, message: 'Tidak tersambung: $reason.');
    } catch (e) {
      return ServerCheck(ok: false, message: 'Tidak tersambung (${e.runtimeType}).');
    } finally {
      dio.close(force: true);
    }
  };
});
