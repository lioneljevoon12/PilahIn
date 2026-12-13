import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/screens/clarify_screen.dart';
import 'package:pilahin/screens/error_screen.dart';

import '../helpers/fakes.dart';

// PNG 1x1 valid.
final Uint8List png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44,
  0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F,
  0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8,
  0xFF, 0xFF, 0x3F, 0x00, 0x05, 0xFE, 0x02, 0xFE, 0xA7, 0x35, 0x81, 0x84, 0x00, 0x00, 0x00,
  0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

Widget host(Widget child, {double textScale = 1}) => MaterialApp(
      theme: buildTheme(useGoogleFonts: false),
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: Scaffold(
        body: SingleChildScrollView(child: Padding(padding: const EdgeInsets.all(16), child: child)),
      ),
    );

Future<void> narrowScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 4000); // 360 x ~1333 dp
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

ClarifyScreen screen({
  ClassificationResult? result,
  Uint8List? bytes,
  ValueChanged<String>? onAnswer,
  VoidCallback? onSkip,
}) =>
    ClarifyScreen(
      provisional: result ?? testQuestionResult(),
      previewBytes: bytes,
      onAnswer: onAnswer ?? (_) {},
      onSkip: onSkip ?? () {},
    );

void main() {
  group('ClarifyScreen', () {
    testWidgets('menampilkan tebakan sementara, pertanyaan, pilihan, dan Lewati', (tester) async {
      await narrowScreen(tester);
      await tester.pumpWidget(host(screen()));

      expect(find.text('Terlihat seperti'), findsOneWidget);
      expect(find.text('Botol plastik'), findsOneWidget);
      expect(find.text('Satu pertanyaan lagi'), findsOneWidget);
      expect(find.text('Botolnya masih ada isinya?'), findsOneWidget);
      expect(find.text('Masih ada isi'), findsOneWidget);
      expect(find.text('Sudah kosong'), findsOneWidget);
      expect(find.text('Lewati, tampilkan hasil sementara'), findsOneWidget);
    });

    testWidgets('mengetuk pilihan memanggil onAnswer dengan teks pilihan yang persis', (tester) async {
      await narrowScreen(tester);
      final answers = <String>[];
      await tester.pumpWidget(host(screen(onAnswer: answers.add)));

      await tester.tap(find.text('Sudah kosong'));
      await tester.tap(find.text('Masih ada isi'));

      expect(answers, ['Sudah kosong', 'Masih ada isi']);
    });

    testWidgets('mengetuk Lewati memanggil onSkip dan bukan onAnswer', (tester) async {
      await narrowScreen(tester);
      var skipped = 0;
      final answers = <String>[];
      await tester.pumpWidget(host(screen(onAnswer: answers.add, onSkip: () => skipped++)));

      await tester.tap(find.text('Lewati, tampilkan hasil sementara'));

      expect(skipped, 1);
      expect(answers, isEmpty);
    });

    testWidgets('tombol pilihan dan Lewati cukup besar (tinggi minimal 48, pilihan 56)', (tester) async {
      await narrowScreen(tester);
      await tester.pumpWidget(host(screen()));

      for (final option in ['Masih ada isi', 'Sudah kosong']) {
        final button = find.ancestor(of: find.text(option), matching: find.byType(OutlinedButton));
        expect(tester.getSize(button).height, greaterThanOrEqualTo(56), reason: option);
      }
      final skip = find.ancestor(
        of: find.text('Lewati, tampilkan hasil sementara'),
        matching: find.byType(TextButton),
      );
      expect(tester.getSize(skip).height, greaterThanOrEqualTo(48));
    });

    testWidgets('empat pilihan semuanya tampil sebagai tombol', (tester) async {
      await narrowScreen(tester);
      await tester.pumpWidget(
        host(screen(result: testQuestionResult(options: const ['A', 'B', 'C', 'D']))),
      );

      expect(find.byType(OutlinedButton), findsNWidgets(4));
    });

    testWidgets('tanpa foto tetap tampil; dengan foto menampilkan gambar', (tester) async {
      await narrowScreen(tester);
      await tester.pumpWidget(host(screen()));
      expect(find.byType(Image), findsNothing);

      await tester.pumpWidget(host(screen(bytes: png)));
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('label panjang membungkus tanpa overflow pada font sistem 2x', (tester) async {
      await narrowScreen(tester);
      final long = testQuestionResult(
        name: 'Botol minuman plastik bening berukuran besar dengan label',
        question: 'Apakah botol ini masih berisi cairan atau sudah benar-benar kosong sekarang?',
        options: const [
          'Masih ada sisa cairan di dalamnya sekarang',
          'Sudah kosong dan tutupnya sudah dilepas',
          'Berisi cairan kimia atau obat-obatan',
          'Tidak yakin sama sekali dengan isinya',
        ],
      );
      await tester.pumpWidget(host(screen(result: long), textScale: 2));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('tanpa pertanyaan tidak menampilkan apa pun', (tester) async {
      await narrowScreen(tester);
      final noQuestion = testResult(WasteCategory.anorganik);
      await tester.pumpWidget(host(screen(result: noQuestion)));

      expect(find.byType(OutlinedButton), findsNothing);
      expect(find.text('Satu pertanyaan lagi'), findsNothing);
    });

    testWidgets('pertanyaan ditandai sebagai heading untuk pembaca layar', (tester) async {
      await narrowScreen(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(screen()));

      expect(
        tester.getSemantics(find.text('Botolnya masih ada isinya?')),
        matchesSemantics(label: 'Botolnya masih ada isinya?', isHeader: true),
      );
      handle.dispose();
    });
  });

  group('ErrorScreen: jalan keluar "Lihat hasil sementara"', () {
    const error = ClassifyException(ErrorKind.serverError, 'Gagal', 'Server rusak.');

    testWidgets('tampil dan berfungsi bila ada hasil sementara', (tester) async {
      await narrowScreen(tester);
      var shown = 0;
      await tester.pumpWidget(
        host(ErrorScreen(error: error, onRetry: () {}, onGoHome: () {}, onShowProvisional: () => shown++)),
      );

      expect(find.text('Lihat hasil sementara'), findsOneWidget);
      await tester.tap(find.text('Lihat hasil sementara'));
      expect(shown, 1);
    });

    testWidgets('tidak tampil bila tidak ada hasil sementara', (tester) async {
      await narrowScreen(tester);
      await tester.pumpWidget(host(ErrorScreen(error: error, onRetry: () {}, onGoHome: () {})));

      expect(find.text('Lihat hasil sementara'), findsNothing);
    });
  });
}
