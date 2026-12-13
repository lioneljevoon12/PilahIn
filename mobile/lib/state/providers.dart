import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import 'server_address_provider.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/image_service.dart';
import 'app_controller.dart';
import 'app_state.dart';

/// `true` jika perangkat punya jaringan. Dipisah agar bisa diganti di tes.
final connectivityCheckProvider = Provider<ConnectivityCheck>((ref) {
  return () async {
    final results = await Connectivity().checkConnectivity();
    return results.isNotEmpty && !results.every((r) => r == ConnectivityResult.none);
  };
});

final dioProvider = Provider<Dio>((ref) {
  return Dio(
    BaseOptions(
      baseUrl: ref.watch(effectiveApiBaseUrlProvider),
      connectTimeout: AppConfig.requestTimeout,
      sendTimeout: AppConfig.requestTimeout,
      receiveTimeout: AppConfig.requestTimeout,
    ),
  );
});

/// Identitas anonim + App Check. Bawaan nonaktif (tes, atau tanpa Firebase); `main()` menggantinya
/// dengan layanan Firebase sungguhan.
final authServiceProvider = Provider<AuthService>((ref) => AuthService.disabled());

final apiClientProvider = Provider<ApiClient>((ref) {
  final auth = ref.watch(authServiceProvider);
  return ApiClient(
    dio: ref.watch(dioProvider),
    isOnline: ref.watch(connectivityCheckProvider),
    authHeaders: ({required bool forceRefresh}) => auth.headers(forceRefresh: forceRefresh),
  );
});

final imageServiceProvider = Provider<ImageService>((ref) => ImageService());

final appControllerProvider = NotifierProvider<AppController, AppState>(
  AppController.new,
);
