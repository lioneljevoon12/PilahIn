import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/server_address.dart';

void main() {
  group('normalizeServerAddress: valid', () {
    final cases = {
      'http://192.168.1.3:8082': 'http://192.168.1.3:8082',
      '192.168.1.3:8082': 'http://192.168.1.3:8082',
      '  192.168.1.3:8082  ': 'http://192.168.1.3:8082',
      'http://192.168.1.3:8082/': 'http://192.168.1.3:8082',
      'https://api.contoh.id': 'https://api.contoh.id',
      'https://api.contoh.id/': 'https://api.contoh.id',
      'api.contoh.id': 'http://api.contoh.id',
      'localhost:8080': 'http://localhost:8080',
      'http://10.0.2.2:8081': 'http://10.0.2.2:8081',
      'HTTP://Contoh.ID:81': 'http://contoh.id:81',
    };
    cases.forEach((input, expected) {
      test('"$input" menjadi "$expected"', () {
        expect(normalizeServerAddress(input), expected);
      });
    });
  });

  group('normalizeServerAddress: tidak valid', () {
    for (final input in [
      '',
      '   ',
      'http://',
      'ftp://192.168.1.3',
      'file:///etc/passwd',
      'javascript:alert(1)',
      'http://192.168.1.3:8082/api/health',
      'http://192.168.1.3:8082/api',
      'http://192.168.1.3?x=1',
      'http://192.168.1.3#frag',
      'http://user:pass@192.168.1.3',
      'http://192.168.1.3:0',
      'http://192.168.1.3:70000',
      'http://192.168 .1.3',
      'dua kata',
      '://host',
    ]) {
      test('"$input" ditolak', () {
        expect(normalizeServerAddress(input), isNull);
      });
    }
  });

  test('hasil selalu hanya skema, host, dan port opsional (tanpa path)', () {
    final out = normalizeServerAddress('192.168.1.3:8082/')!;
    final uri = Uri.parse(out);
    expect(uri.path, isEmpty);
    expect(uri.hasQuery, isFalse);
    expect(uri.userInfo, isEmpty);
  });

  test('idempoten: menormalkan hasil normalisasi tidak mengubahnya', () {
    for (final input in ['192.168.1.3:8082', 'https://a.id/', 'localhost:8080']) {
      final once = normalizeServerAddress(input)!;
      expect(normalizeServerAddress(once), once);
    }
  });
}
