import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/models/audit_result.dart';
import 'package:pilahin/models/enums.dart';

import '../helpers/fake_http.dart';

Map<String, Object?> validAudit() => {
      'declared_bin': null,
      'items': [
        {'item_name': 'Kulit pisang', 'category': 'organik', 'material': 'none', 'note': ''},
        {'item_name': 'Baterai bekas', 'category': 'b3', 'material': 'none', 'note': 'Bahaya.'},
      ],
      'misplaced': [],
      'summary': 'Sisa makanan dan baterai.',
    };

void main() {
  group('ApiClient.audit', () {
    test('200 dengan hasil valid menghasilkan AuditResult', () async {
      final t = buildClient((_) async => jsonResponse(200, validAudit()));
      final r = await t.client.audit(image);
      expect(r.items.length, 2);
      expect(r.items[1].category, WasteCategory.b3);
      expect(t.adapter.calls, 1);
    });

    test('mengirim ke /api/audit dengan foto dan tanpa allowFollowUp', () async {
      final t = buildClient((_) async => jsonResponse(200, validAudit()));
      await t.client.audit(image);
      final request = t.adapter.lastRequest!;
      expect(request.method, 'POST');
      expect(request.path, '/api/audit');
      expect(request.data, {'imageBase64': 'QUJD', 'mimeType': 'image/jpeg'});
    });

    test('jenis kantong dikirim bila dipilih, dan hasilnya memakai pilihan itu', () async {
      final t = buildClient((_) async => jsonResponse(200, validAudit()));
      final r = await t.client.audit(image, declaredBin: DeclaredBin.organik);
      expect(t.adapter.lastRequest!.data, {
        'imageBase64': 'QUJD',
        'mimeType': 'image/jpeg',
        'declaredBin': 'organik',
      });
      expect(r.declaredBin, DeclaredBin.organik);
      expect(r.misplaced, [1], reason: 'baterai (B3) salah tempat di kantong organik');
    });

    test('tanpa jenis kantong, kunci declaredBin tidak dikirim sama sekali', () async {
      final t = buildClient((_) async => jsonResponse(200, validAudit()));
      await t.client.audit(image);
      expect((t.adapter.lastRequest!.data as Map).containsKey('declaredBin'), isFalse);
    });

    test('respons salah bentuk menjadi invalidResponse dan diulang satu kali', () async {
      final t = buildClient((_) async => jsonResponse(200, {'hasil': 'ngawur'}));
      await expectLater(t.client.audit(image), failsWith(ErrorKind.invalidResponse));
      expect(t.adapter.calls, 2);
    });

    test('400 invalidFile tidak diulang', () async {
      final t = buildClient((_) async => jsonResponse(400, {'error': 'Jenis kantong tidak valid.'}));
      await expectLater(t.client.audit(image), failsWith(ErrorKind.invalidFile));
      expect(t.adapter.calls, 1);
    });

    test('429 rateLimit tidak diulang', () async {
      final t = buildClient((_) async => jsonResponse(429, {'error': 'x'}));
      await expectLater(t.client.audit(image), failsWith(ErrorKind.rateLimit));
      expect(t.adapter.calls, 1);
    });

    test('offline tidak memanggil jaringan', () async {
      final t = buildClient((_) async => jsonResponse(200, validAudit()), online: false);
      await expectLater(t.client.audit(image), failsWith(ErrorKind.offline));
      expect(t.adapter.calls, 0);
    });

    test('klasifikasi biasa tidak terpengaruh oleh perubahan generik', () async {
      final t = buildClient((_) async => jsonResponse(200, validResult()));
      final r = await t.client.classify(image);
      expect(r.itemName, 'Botol plastik PET');
      final text = await t.client.classifyText('botol');
      expect(text.itemName, 'Botol plastik PET');
    });
  });
}
