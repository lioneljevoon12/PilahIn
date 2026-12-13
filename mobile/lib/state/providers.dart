import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../services/api_client.dart';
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
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: AppConfig.requestTimeout,
      sendTimeout: AppConfig.requestTimeout,
      receiveTimeout: AppConfig.requestTimeout,
    ),
  );
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    dio: ref.watch(dioProvider),
    isOnline: ref.watch(connectivityCheckProvider),
  );
});

final imageServiceProvider = Provider<ImageService>((ref) => ImageService());

final appControllerProvider = NotifierProvider<AppController, AppState>(
  AppController.new,
);
