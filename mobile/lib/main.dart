import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'services/auth_service.dart';
import 'state/providers.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Identitas anonim + App Check disiapkan di LATAR BELAKANG: app langsung terbuka dan tidak
  // pernah menunggu (atau gagal karena) Firebase. Tanpa jaringan atau tanpa konfigurasi,
  // riwayat dan layar lain tetap bisa dipakai.
  final authService = AuthService(FirebaseAuthBackend());
  unawaited(authService.init());

  runApp(
    ProviderScope(
      overrides: [authServiceProvider.overrideWithValue(authService)],
      child: const PilahInApp(),
    ),
  );
}
