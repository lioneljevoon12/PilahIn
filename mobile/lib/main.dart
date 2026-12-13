import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'services/account_service.dart';
import 'services/auth_service.dart';
import 'services/cloud_history_store.dart';
import 'state/account_controller.dart';
import 'state/providers.dart';
import 'state/server_address_provider.dart';
import 'state/sync_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Alamat server yang diatur pengguna (hanya build non-rilis). Dimuat sebelum runApp supaya
  // permintaan pertama sudah memakai alamat yang benar.
  final savedServer = kReleaseMode ? null : await loadSavedServerAddress();

  // Identitas anonim + App Check disiapkan di LATAR BELAKANG: app langsung terbuka dan tidak
  // pernah menunggu (atau gagal karena) Firebase. Tanpa jaringan atau tanpa konfigurasi,
  // riwayat dan layar lain tetap bisa dipakai.
  final authService = AuthService(FirebaseAuthBackend());
  unawaited(authService.init());

  runApp(
    ProviderScope(
      overrides: [
        initialServerAddressProvider.overrideWithValue(savedServer),
        authServiceProvider.overrideWithValue(authService),
        // Login Google dan sinkron riwayat (opsional). Tanpa konfigurasi Firebase, UI akun tidak tampil.
        accountBackendProvider.overrideWithValue(FirebaseAccountBackend()),
        cloudHistoryStoreProvider.overrideWithValue(FirestoreHistoryStore()),
      ],
      child: const PilahInApp(),
    ),
  );
}
