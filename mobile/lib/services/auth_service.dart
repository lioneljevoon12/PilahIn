import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Sumber identitas di balik [AuthService]. Dipisah agar logika di [AuthService] bisa dites
/// tanpa Firebase.
abstract class AuthBackend {
  /// Menyiapkan identitas: inisialisasi Firebase, App Check, lalu masuk anonim (memakai sesi
  /// yang sudah ada bila ada). Boleh melempar; [AuthService] menanganinya.
  Future<void> initialize();

  /// ID token Firebase untuk header `Authorization`. `null` jika belum punya sesi.
  Future<String?> idToken({required bool forceRefresh});

  /// Token App Check untuk header `X-Firebase-AppCheck`. `null` jika tidak tersedia.
  Future<String?> appCheckToken({required bool forceRefresh});
}

/// Identitas anonim + App Check untuk memanggil backend, **tanpa pernah menghalangi app**.
///
/// - [init] berjalan di latar belakang dan tidak pernah melempar.
/// - [headers] tidak pernah melempar dan dibatasi waktu. Jika identitas belum siap (offline,
///   Firebase tidak dikonfigurasi, dsb.) hasilnya kosong, sehingga permintaan tetap dikirim
///   tanpa header; server yang memutuskan (401 jika `REQUIRE_AUTH=true`).
/// - Nilai token tidak pernah dicatat ke log.
class AuthService {
  AuthService(
    AuthBackend backend, {
    this.initTimeout = const Duration(seconds: 8),
    this.tokenTimeout = const Duration(seconds: 5),
  }) : _backend = backend;

  /// Layanan nonaktif: Firebase tidak dipakai (tes, atau tanpa konfigurasi).
  AuthService.disabled()
      : _backend = null,
        initTimeout = Duration.zero,
        tokenTimeout = Duration.zero;

  final AuthBackend? _backend;
  final Duration initTimeout;
  final Duration tokenTimeout;

  Future<void>? _init;
  bool _ready = false;

  bool get isEnabled => _backend != null;

  /// Identitas siap dipakai.
  bool get isReady => _ready;

  /// Memulai inisialisasi (sekali). Aman dipanggil berulang. Tidak pernah melempar.
  Future<void> init() {
    final backend = _backend;
    if (backend == null) return Future<void>.value();
    return _init ??= _initialize(backend);
  }

  Future<void> _initialize(AuthBackend backend) async {
    try {
      await backend.initialize().timeout(initTimeout);
      _ready = true;
    } catch (e) {
      _ready = false;
      // Jangan simpan kegagalan: panggilan [headers] berikutnya mencoba lagi (mis. setelah online).
      _init = null;
      debugPrint('[PilahIn] Identitas anonim belum siap (${e.runtimeType}).');
    }
  }

  /// Header autentikasi untuk satu permintaan. Kosong bila identitas belum siap.
  ///
  /// [forceRefresh] meminta token baru (dipakai setelah 401/403).
  Future<Map<String, String>> headers({bool forceRefresh = false}) async {
    final backend = _backend;
    if (backend == null) return const {};

    try {
      await init();
      if (!_ready) return const {};

      final result = <String, String>{};

      final id = await _tokenOrNull(() => backend.idToken(forceRefresh: forceRefresh));
      if (id != null && id.isNotEmpty) result['Authorization'] = 'Bearer $id';

      final appCheck = await _tokenOrNull(() => backend.appCheckToken(forceRefresh: forceRefresh));
      if (appCheck != null && appCheck.isNotEmpty) result['X-Firebase-AppCheck'] = appCheck;

      return result;
    } catch (_) {
      return const {};
    }
  }

  Future<String?> _tokenOrNull(Future<String?> Function() fetch) async {
    try {
      return await fetch().timeout(tokenTimeout);
    } catch (_) {
      return null;
    }
  }
}

/// Backend sungguhan: Firebase Auth (anonim) + App Check.
///
/// Debug memakai debug provider App Check; rilis memakai Play Integrity. Penegakan App Check
/// diatur di server/konsol, bukan di sini.
class FirebaseAuthBackend implements AuthBackend {
  FirebaseAuthBackend({bool? useDebugAppCheck}) : _useDebugAppCheck = useDebugAppCheck ?? kDebugMode;

  final bool _useDebugAppCheck;

  @override
  Future<void> initialize() async {
    if (Firebase.apps.isEmpty) {
      // Memakai google-services.json lewat plugin Gradle. Tanpa berkas itu, ini melempar dan
      // app berjalan tanpa identitas.
      await Firebase.initializeApp();
    }

    try {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: _useDebugAppCheck
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
      );
    } catch (e) {
      // App Check yang gagal tidak boleh menghalangi login anonim.
      debugPrint('[PilahIn] App Check gagal diaktifkan (${e.runtimeType}).');
    }

    await _ensureSignedIn();
  }

  Future<User?> _ensureSignedIn() async {
    final auth = FirebaseAuth.instance;
    return auth.currentUser ?? (await auth.signInAnonymously()).user;
  }

  @override
  Future<String?> idToken({required bool forceRefresh}) async {
    final user = await _ensureSignedIn();
    return user?.getIdToken(forceRefresh);
  }

  @override
  Future<String?> appCheckToken({required bool forceRefresh}) {
    return FirebaseAppCheck.instance.getToken(forceRefresh);
  }
}
