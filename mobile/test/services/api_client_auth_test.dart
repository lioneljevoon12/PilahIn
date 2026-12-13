import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/services/api_client.dart';

import '../helpers/fake_http.dart';

Map<String, Object?> auditBody() => {
      'items': [
        {'item_name': 'Botol', 'category': 'anorganik', 'material': 'pet', 'note': ''},
      ],
      'summary': 's',
    };

/// Penyedia header palsu yang mencatat tiap pemanggilan. Token berganti setelah forceRefresh.
class HeaderLog {
  final List<bool> calls = [];
  Map<String, String> headers({required bool forceRefresh}) {
    calls.add(forceRefresh);
    return {
      'Authorization': forceRefresh ? 'Bearer NEW' : 'Bearer OLD',
      'X-Firebase-AppCheck': forceRefresh ? 'AC-NEW' : 'AC-OLD',
    };
  }
}

String? headerOf(RequestOptions r, String name) => r.headers[name] as String?;

void main() {
  group('header identitas', () {
    test('dikirim pada klasifikasi foto, teks, dan audit', () async {
      final log = HeaderLog();
      final t = buildClient(
        (o) async => jsonResponse(200, o.path == '/api/audit' ? auditBody() : validResult()),
        authHeaders: ({required forceRefresh}) async => log.headers(forceRefresh: forceRefresh),
      );

      await t.client.classify(image);
      expect(headerOf(t.adapter.lastRequest!, 'Authorization'), 'Bearer OLD');
      expect(headerOf(t.adapter.lastRequest!, 'X-Firebase-AppCheck'), 'AC-OLD');

      await t.client.classifyText('botol');
      expect(headerOf(t.adapter.lastRequest!, 'Authorization'), 'Bearer OLD');

      await t.client.audit(image);
      expect(t.adapter.lastRequest!.path, '/api/audit');
      expect(headerOf(t.adapter.lastRequest!, 'Authorization'), 'Bearer OLD');
      expect(log.calls, [false, false, false]);
    });

    test('tanpa penyedia: tidak ada header identitas, perilaku lama', () async {
      final t = buildClient((_) async => jsonResponse(200, validResult()));
      await t.client.classify(image);
      expect(t.adapter.lastRequest!.headers.containsKey('Authorization'), isFalse);
      expect(t.adapter.lastRequest!.headers.containsKey('X-Firebase-AppCheck'), isFalse);
    });

    test('penyedia mengembalikan kosong: permintaan tetap dikirim tanpa header', () async {
      final t = buildClient(
        (_) async => jsonResponse(200, validResult()),
        authHeaders: ({required forceRefresh}) async => const {},
      );
      final r = await t.client.classify(image);
      expect(r.itemName, 'Botol plastik PET');
      expect(t.adapter.lastRequest!.headers.containsKey('Authorization'), isFalse);
    });

    test('penyedia melempar: permintaan tetap berjalan (tidak memblokir app)', () async {
      final t = buildClient(
        (_) async => jsonResponse(200, validResult()),
        authHeaders: ({required forceRefresh}) async => throw StateError('firebase mati'),
      );
      final r = await t.client.classify(image);
      expect(r.itemName, 'Botol plastik PET');
      expect(t.adapter.calls, 1);
    });

    test('offline: penyedia tidak dipanggil dan tidak menunggu', () async {
      var called = 0;
      final t = buildClient(
        (_) async => jsonResponse(200, validResult()),
        online: false,
        authHeaders: ({required forceRefresh}) async {
          called++;
          return const {};
        },
      );
      await expectLater(t.client.classify(image), failsWith(ErrorKind.offline));
      expect(called, 0);
    });
  });

  group('401/403: segarkan token sekali lalu coba lagi', () {
    for (final status in [401, 403]) {
      test('$status lalu sukses: token disegarkan dan permintaan diulang tepat sekali', () async {
        final log = HeaderLog();
        final seen = <String?>[];
        final t = buildClient(
          (o) async {
            seen.add(headerOf(o, 'Authorization'));
            return seen.length == 1
                ? jsonResponse(status, {'error': 'x', 'code': 'unauthorized'})
                : jsonResponse(200, validResult());
          },
          authHeaders: ({required forceRefresh}) async => log.headers(forceRefresh: forceRefresh),
        );

        final r = await t.client.classify(image);

        expect(r.itemName, 'Botol plastik PET');
        expect(t.adapter.calls, 2);
        expect(log.calls, [false, true], reason: 'refresh hanya pada percobaan ulang');
        expect(seen, ['Bearer OLD', 'Bearer NEW']);
      });

      test('$status dua kali: unauthorized, hanya dua permintaan (tidak berputar)', () async {
        final log = HeaderLog();
        final t = buildClient(
          (_) async => jsonResponse(status, {'error': 'x'}),
          authHeaders: ({required forceRefresh}) async => log.headers(forceRefresh: forceRefresh),
        );

        await expectLater(t.client.classify(image), failsWith(ErrorKind.unauthorized));
        expect(t.adapter.calls, 2);
        expect(log.calls, [false, true]);
      });
    }

    test('pesan unauthorized sesuai PRD', () async {
      final t = buildClient(
        (_) async => jsonResponse(401, {'error': 'apa pun dari server'}),
        authHeaders: ({required forceRefresh}) async => {'Authorization': 'Bearer t'},
      );
      try {
        await t.client.classify(image);
        fail('seharusnya gagal');
      } on ClassifyException catch (e) {
        expect(e.kind, ErrorKind.unauthorized);
        expect(e.message, 'Tidak bisa memverifikasi aplikasi. Coba lagi nanti.');
      }
    });

    test('401 tanpa identitas (belum siap): tidak mengulang, langsung unauthorized', () async {
      final t = buildClient(
        (_) async => jsonResponse(401, {'error': 'x'}),
        authHeaders: ({required forceRefresh}) async => const {},
      );
      await expectLater(t.client.classify(image), failsWith(ErrorKind.unauthorized));
      expect(t.adapter.calls, 1);
    });

    test('401 tanpa penyedia sama sekali: tidak mengulang', () async {
      final t = buildClient((_) async => jsonResponse(401, {'error': 'x'}));
      await expectLater(t.client.classify(image), failsWith(ErrorKind.unauthorized));
      expect(t.adapter.calls, 1);
    });

    test('unauthorized tidak diulang otomatis oleh retry kegagalan sementara', () async {
      final t = buildClient(
        (_) async => jsonResponse(403, {'error': 'x'}),
        maxRetries: 3,
        authHeaders: ({required forceRefresh}) async => {'Authorization': 'Bearer t'},
      );
      await expectLater(t.client.audit(image), failsWith(ErrorKind.unauthorized));
      expect(t.adapter.calls, 2, reason: 'satu percobaan + satu setelah refresh, bukan 4');
    });

    test('401 pada audit juga disegarkan dan sukses', () async {
      var n = 0;
      final t = buildClient(
        (_) async => ++n == 1 ? jsonResponse(401, {'error': 'x'}) : jsonResponse(200, auditBody()),
        authHeaders: ({required forceRefresh}) async => {'Authorization': forceRefresh ? 'Bearer NEW' : 'Bearer OLD'},
      );
      final r = await t.client.audit(image);
      expect(r.items.length, 1);
      expect(n, 2);
    });
  });

  group('429', () {
    test('kuota harian: quotaExceeded dengan pesan server, tidak diulang', () async {
      final t = buildClient(
        (_) async => jsonResponse(429, {
          'error': 'Batas pemakaian harian (150 permintaan) sudah tercapai. Coba lagi besok.',
          'code': 'daily_quota',
        }),
        maxRetries: 3,
      );
      try {
        await t.client.classify(image);
        fail('seharusnya gagal');
      } on ClassifyException catch (e) {
        expect(e.kind, ErrorKind.quotaExceeded);
        expect(e.message, contains('Batas pemakaian harian (150 permintaan)'));
        expect(e.canRetry, isFalse);
      }
      expect(t.adapter.calls, 1);
    });

    test('batas laju per menit tetap rateLimit dengan pesan lama', () async {
      final t = buildClient((_) async => jsonResponse(429, {'error': 'Terlalu banyak', 'code': 'rate_limit'}));
      try {
        await t.client.classify(image);
        fail('seharusnya gagal');
      } on ClassifyException catch (e) {
        expect(e.kind, ErrorKind.rateLimit);
        expect(e.message, contains('satu menit'));
        expect(e.canRetry, isTrue);
      }
    });

    test('429 tanpa kode (server lama) tetap rateLimit', () async {
      final t = buildClient((_) async => jsonResponse(429, {'error': 'x'}));
      await expectLater(t.client.classify(image), failsWith(ErrorKind.rateLimit));
    });

    test('kuota harian tanpa pesan server memakai pesan bawaan yang jelas', () async {
      final t = buildClient((_) async => jsonResponse(429, {'code': 'daily_quota'}));
      try {
        await t.client.classify(image);
        fail('seharusnya gagal');
      } on ClassifyException catch (e) {
        expect(e.kind, ErrorKind.quotaExceeded);
        expect(e.message, contains('besok'));
      }
    });
  });

  group('pemetaan status', () {
    test('mapStatusToException: 401/403 unauthorized, kode tak dikenal diabaikan', () {
      expect(mapStatusToException(401, null).kind, ErrorKind.unauthorized);
      expect(mapStatusToException(403, {'code': 'apa-saja'}).kind, ErrorKind.unauthorized);
      expect(mapStatusToException(429, {'code': 'apa-saja'}).kind, ErrorKind.rateLimit);
      expect(mapStatusToException(429, 'bukan peta').kind, ErrorKind.rateLimit);
      expect(mapStatusToException(500, null).kind, ErrorKind.serverError);
    });

    test('canRetry: unauthorized boleh dicoba lagi, kuota harian tidak', () {
      expect(mapStatusToException(401, null).canRetry, isTrue);
      expect(mapStatusToException(429, {'code': 'daily_quota'}).canRetry, isFalse);
    });
  });
}
