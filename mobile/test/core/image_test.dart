import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/config.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/core/image_math.dart';
import 'package:pilahin/core/image_validation.dart';
import 'package:pilahin/models/enums.dart';

void main() {
  group('computeTargetSize', () {
    test('foto landscape dikecilkan ke sisi terpanjang 1024', () {
      expect(computeTargetSize(4000, 3000, 1024), const PixelSize(1024, 768));
    });

    test('foto portrait dikecilkan ke sisi terpanjang 1024', () {
      expect(computeTargetSize(3000, 4000, 1024), const PixelSize(768, 1024));
    });

    test('foto persegi', () {
      expect(computeTargetSize(2000, 2000, 1024), const PixelSize(1024, 1024));
    });

    test('foto yang sudah kecil tidak diperbesar', () {
      expect(computeTargetSize(800, 600, 1024), const PixelSize(800, 600));
      expect(computeTargetSize(1024, 1024, 1024), const PixelSize(1024, 1024));
    });

    test('rasio tetap terjaga mendekati aslinya', () {
      final size = computeTargetSize(4032, 3024, 1024);
      expect(size.longestSide, 1024);
      expect(size.width / size.height, closeTo(4032 / 3024, 0.01));
    });

    test('sisi yang sangat tipis tidak menjadi nol', () {
      final size = computeTargetSize(10000, 2, 1024);
      expect(size.width, 1024);
      expect(size.height, 1);
    });

    test('masukan tidak valid melempar ArgumentError', () {
      expect(() => computeTargetSize(0, 100, 1024), throwsArgumentError);
      expect(() => computeTargetSize(100, -1, 1024), throwsArgumentError);
      expect(() => computeTargetSize(100, 100, 0), throwsArgumentError);
    });
  });

  group('validateImageFile', () {
    ClassifyException? errorOf(void Function() body) {
      try {
        body();
      } on ClassifyException catch (e) {
        return e;
      }
      return null;
    }

    test('JPG, JPEG, PNG, dan WebP diterima lewat ekstensi', () {
      for (final name in ['a.jpg', 'a.JPEG', 'foto.png', 'x.webp']) {
        expect(errorOf(() => validateImageFile(name: name, sizeBytes: 1000)), isNull, reason: name);
      }
    });

    test('diterima jika MIME dikenal walau ekstensi aneh', () {
      expect(
        errorOf(() => validateImageFile(name: 'foto', sizeBytes: 1000, mimeType: 'image/jpeg')),
        isNull,
      );
    });

    test('format tidak didukung ditolak sebagai invalidFile', () {
      final e = errorOf(
        () => validateImageFile(name: 'dokumen.pdf', sizeBytes: 1000, mimeType: 'application/pdf'),
      );
      expect(e, isNotNull);
      expect(e!.kind, ErrorKind.invalidFile);
      expect(e.message, contains('JPG, PNG, atau WebP'));
    });

    test('GIF dan HEIC ditolak', () {
      expect(errorOf(() => validateImageFile(name: 'a.gif', sizeBytes: 1000)), isNotNull);
      expect(errorOf(() => validateImageFile(name: 'a.heic', sizeBytes: 1000)), isNotNull);
    });

    test('berkas kosong ditolak', () {
      final e = errorOf(() => validateImageFile(name: 'a.jpg', sizeBytes: 0));
      expect(e, isNotNull);
      expect(e!.message, contains('kosong'));
    });

    test('lebih dari 10 MB ditolak, tepat 10 MB diterima', () {
      final tooBig = errorOf(
        () => validateImageFile(name: 'a.jpg', sizeBytes: AppConfig.maxFileBytes + 1),
      );
      expect(tooBig, isNotNull);
      expect(tooBig!.message, contains('10 MB'));
      expect(
        errorOf(() => validateImageFile(name: 'a.jpg', sizeBytes: AppConfig.maxFileBytes)),
        isNull,
      );
    });
  });

  group('mayHaveTransparency', () {
    test('PNG dan WebP bisa transparan, JPEG tidak', () {
      expect(mayHaveTransparency(name: 'a.png'), isTrue);
      expect(mayHaveTransparency(name: 'a.webp'), isTrue);
      expect(mayHaveTransparency(name: 'a', mimeType: 'image/png'), isTrue);
      expect(mayHaveTransparency(name: 'a.jpg'), isFalse);
      expect(mayHaveTransparency(name: 'a.jpeg', mimeType: 'image/jpeg'), isFalse);
    });
  });
}
