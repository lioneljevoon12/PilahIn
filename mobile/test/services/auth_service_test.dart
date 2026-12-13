import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/services/auth_service.dart';

class FakeBackend implements AuthBackend {
  FakeBackend({
    this.onInitialize,
    this.id = 'ID-TOKEN',
    this.appCheck = 'APPCHECK-TOKEN',
    this.idError,
    this.appCheckError,
    this.idDelay,
  });

  Future<void> Function(int call)? onInitialize;
  String? id;
  String? appCheck;
  Object? idError;
  Object? appCheckError;
  Duration? idDelay;

  int initCalls = 0;
  final List<bool> idRefresh = [];
  final List<bool> appCheckRefresh = [];

  @override
  Future<void> initialize() async {
    initCalls++;
    if (onInitialize != null) await onInitialize!(initCalls);
  }

  @override
  Future<String?> idToken({required bool forceRefresh}) async {
    idRefresh.add(forceRefresh);
    if (idDelay != null) await Future<void>.delayed(idDelay!);
    if (idError != null) throw idError!;
    return id;
  }

  @override
  Future<String?> appCheckToken({required bool forceRefresh}) async {
    appCheckRefresh.add(forceRefresh);
    if (appCheckError != null) throw appCheckError!;
    return appCheck;
  }
}

AuthService svc(FakeBackend b, {Duration init = const Duration(milliseconds: 200), Duration token = const Duration(milliseconds: 200)}) =>
    AuthService(b, initTimeout: init, tokenTimeout: token);

void main() {
  group('nonaktif', () {
    test('AuthService.disabled: tanpa header, tidak aktif, init selesai', () async {
      final s = AuthService.disabled();
      expect(s.isEnabled, isFalse);
      await s.init();
      expect(await s.headers(), isEmpty);
      expect(await s.headers(forceRefresh: true), isEmpty);
      expect(s.isReady, isFalse);
    });
  });

  group('berhasil', () {
    test('header berisi Authorization Bearer dan App Check', () async {
      final s = svc(FakeBackend());
      expect(await s.headers(), {
        'Authorization': 'Bearer ID-TOKEN',
        'X-Firebase-AppCheck': 'APPCHECK-TOKEN',
      });
      expect(s.isReady, isTrue);
      expect(s.isEnabled, isTrue);
    });

    test('inisialisasi hanya sekali walau headers dipanggil berkali-kali', () async {
      final b = FakeBackend();
      final s = svc(b);
      await s.headers();
      await s.headers();
      await s.headers();
      expect(b.initCalls, 1);
    });

    test('panggilan serentak berbagi satu inisialisasi', () async {
      final b = FakeBackend(onInitialize: (_) => Future<void>.delayed(const Duration(milliseconds: 30)));
      final s = svc(b);
      final results = await Future.wait([s.headers(), s.headers(), s.headers()]);
      expect(b.initCalls, 1);
      expect(results.every((r) => r.containsKey('Authorization')), isTrue);
    });

    test('forceRefresh diteruskan ke kedua token', () async {
      final b = FakeBackend();
      final s = svc(b);
      await s.headers();
      await s.headers(forceRefresh: true);
      expect(b.idRefresh, [false, true]);
      expect(b.appCheckRefresh, [false, true]);
    });

    test('init() dapat dipanggil berulang dan selalu selesai', () async {
      final b = FakeBackend();
      final s = svc(b);
      await Future.wait([s.init(), s.init()]);
      await s.init();
      expect(b.initCalls, 1);
    });
  });

  group('kegagalan tidak pernah memblokir atau melempar', () {
    test('inisialisasi gagal: header kosong, tidak melempar, init() tetap selesai', () async {
      final b = FakeBackend(onInitialize: (_) async => throw StateError('offline'));
      final s = svc(b);
      await s.init();
      expect(s.isReady, isFalse);
      expect(await s.headers(), isEmpty);
    });

    test('inisialisasi gagal lalu pulih: panggilan berikutnya mencoba lagi', () async {
      final b = FakeBackend(onInitialize: (call) async {
        if (call == 1) throw StateError('offline');
      });
      final s = svc(b);
      expect(await s.headers(), isEmpty);
      expect(s.isReady, isFalse);

      final second = await s.headers();
      expect(b.initCalls, 2);
      expect(second['Authorization'], 'Bearer ID-TOKEN');
      expect(s.isReady, isTrue);
    });

    test('inisialisasi menggantung: dibatasi waktu, header kosong', () async {
      final b = FakeBackend(onInitialize: (_) => Completer<void>().future);
      final s = svc(b, init: const Duration(milliseconds: 50));
      final watch = Stopwatch()..start();
      final result = await s.headers();
      expect(result, isEmpty);
      expect(watch.elapsedMilliseconds, lessThan(1500));
    });

    test('ID token gagal: App Check tetap dikirim', () async {
      final s = svc(FakeBackend(idError: StateError('x')));
      expect(await s.headers(), {'X-Firebase-AppCheck': 'APPCHECK-TOKEN'});
    });

    test('App Check gagal: Authorization tetap dikirim', () async {
      final s = svc(FakeBackend(appCheckError: StateError('x')));
      expect(await s.headers(), {'Authorization': 'Bearer ID-TOKEN'});
    });

    test('keduanya gagal: kosong, tanpa melempar', () async {
      final s = svc(FakeBackend(idError: StateError('a'), appCheckError: StateError('b')));
      expect(await s.headers(), isEmpty);
    });

    test('token menggantung: dibatasi waktu dan dihilangkan', () async {
      final s = svc(FakeBackend(idDelay: const Duration(seconds: 5)), token: const Duration(milliseconds: 50));
      final watch = Stopwatch()..start();
      final result = await s.headers();
      expect(result.containsKey('Authorization'), isFalse);
      expect(result['X-Firebase-AppCheck'], 'APPCHECK-TOKEN');
      expect(watch.elapsedMilliseconds, lessThan(1500));
    });

    test('token null atau kosong tidak menghasilkan header', () async {
      expect(await svc(FakeBackend(id: null, appCheck: null)).headers(), isEmpty);
      expect(await svc(FakeBackend(id: '', appCheck: '')).headers(), isEmpty);
    });
  });
}
