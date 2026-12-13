import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/screens/error_screen.dart';
import 'package:pilahin/screens/home_screen.dart';
import 'package:pilahin/screens/result_screen.dart';

Widget _host(Widget child) => ProviderScope(
      child: MaterialApp(
        theme: buildTheme(useGoogleFonts: false),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

ClassificationResult _result({
  WasteCategory category = WasteCategory.anorganik,
  List<String> tips = const ['Jadikan pot tanaman.'],
}) =>
    ClassificationResult(
      itemName: 'Botol plastik PET',
      category: category,
      confidence: ConfidenceLevel.tinggi,
      disposalSteps: const ['Kosongkan isi botol.', 'Bilas dan pipihkan.'],
      recycleTips: tips,
      impactFact: 'Plastik butuh ratusan tahun untuk terurai.',
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('HomeScreen', () {
    testWidgets('menampilkan judul, kedua tombol, dan panduan 4 kategori', (tester) async {
      await tester.pumpWidget(_host(const HomeScreen()));
      expect(find.text('Bingung buang sampah ke mana?'), findsOneWidget);
      expect(find.text('Ambil Foto'), findsOneWidget);
      expect(find.text('Unggah dari Galeri'), findsOneWidget);
      expect(find.text('Kenali jenis sampah'), findsOneWidget);
      expect(find.text('Organik'), findsOneWidget);
      expect(find.text('Anorganik'), findsOneWidget);
      expect(find.text('Sampah B3'), findsOneWidget);
      expect(find.text('Residu'), findsOneWidget);
      expect(find.textContaining('Kamu sudah memilah'), findsNothing);
    });
  });

  group('ResultScreen', () {
    testWidgets('menampilkan hasil, langkah, tips, dan fakta', (tester) async {
      await tester.pumpWidget(
        _host(ResultScreen(result: _result(), previewBytes: null, onSortAnother: () {})),
      );
      expect(find.text('Botol plastik PET'), findsOneWidget);
      expect(find.text('Anorganik'), findsOneWidget);
      expect(find.text('Keyakinan Tinggi'), findsOneWidget);
      expect(find.text('Cara Membuang'), findsOneWidget);
      expect(find.text('Kosongkan isi botol.'), findsOneWidget);
      expect(find.text('Tips Daur Ulang'), findsOneWidget);
      expect(find.text('Tahukah Kamu?'), findsOneWidget);
      expect(find.textContaining('Peringatan Limbah B3'), findsNothing);
    });

    testWidgets('kategori B3 menampilkan banner peringatan', (tester) async {
      await tester.pumpWidget(
        _host(
          ResultScreen(
            result: _result(category: WasteCategory.b3, tips: const []),
            previewBytes: null,
            onSortAnother: () {},
          ),
        ),
      );
      expect(find.textContaining('Peringatan Limbah B3'), findsOneWidget);
    });

    testWidgets('tips daur ulang kosong → kartu disembunyikan', (tester) async {
      await tester.pumpWidget(
        _host(
          ResultScreen(
            result: _result(tips: const []),
            previewBytes: null,
            onSortAnother: () {},
          ),
        ),
      );
      expect(find.text('Tips Daur Ulang'), findsNothing);
    });

    testWidgets('tombol "Pilah Sampah Lain" memanggil callback', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        _host(ResultScreen(result: _result(), previewBytes: null, onSortAnother: () => tapped++)),
      );
      await tester.ensureVisible(find.text('Pilah Sampah Lain'));
      await tester.tap(find.text('Pilah Sampah Lain'));
      expect(tapped, 1);
    });

    testWidgets('foto pratinjau ditampilkan bila ada', (tester) async {
      // PNG 1x1 valid.
      final png = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44,
        0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F,
        0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8,
        0xFF, 0xFF, 0x3F, 0x00, 0x05, 0xFE, 0x02, 0xFE, 0xA7, 0x35, 0x81, 0x84, 0x00, 0x00, 0x00,
        0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
      ]);
      await tester.pumpWidget(
        _host(ResultScreen(result: _result(), previewBytes: png, onSortAnother: () {})),
      );
      expect(find.byType(Image), findsOneWidget);
    });
  });

  group('ErrorScreen', () {
    testWidgets('error yang bisa diulang menampilkan dua tombol', (tester) async {
      var retried = 0;
      var home = 0;
      await tester.pumpWidget(
        _host(
          ErrorScreen(
            error: const ClassifyException(
              ErrorKind.serverError,
              'Gagal menganalisis foto',
              'Server mengalami kendala.',
              detail: 'HTTP 500',
            ),
            onRetry: () => retried++,
            onGoHome: () => home++,
          ),
        ),
      );
      expect(find.text('Gagal menganalisis foto'), findsOneWidget);
      expect(find.text('HTTP 500'), findsOneWidget);
      await tester.tap(find.text('Coba Lagi'));
      await tester.tap(find.text('Pilih Foto Lain'));
      expect(retried, 1);
      expect(home, 1);
    });

    testWidgets('foto tidak valid: hanya satu tombol dan "Coba Lagi" kembali ke beranda', (tester) async {
      var retried = 0;
      var home = 0;
      await tester.pumpWidget(
        _host(
          ErrorScreen(
            error: const ClassifyException(
              ErrorKind.invalidFile,
              'File foto tidak sesuai',
              'Format file tidak didukung.',
            ),
            onRetry: () => retried++,
            onGoHome: () => home++,
          ),
        ),
      );
      expect(find.text('Pilih Foto Lain'), findsNothing);
      await tester.tap(find.text('Coba Lagi'));
      expect(retried, 0);
      expect(home, 1);
    });

    testWidgets('offline menampilkan ikon tanpa-wifi', (tester) async {
      await tester.pumpWidget(
        _host(
          ErrorScreen(
            error: const ClassifyException(
              ErrorKind.offline,
              'Tidak ada koneksi internet',
              'Pastikan perangkatmu terhubung.',
            ),
            onRetry: () {},
            onGoHome: () {},
          ),
        ),
      );
      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
    });
  });
}
