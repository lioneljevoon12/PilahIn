import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/audit_guidance.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/audit_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/screens/audit_screen.dart';

import '../helpers/fakes.dart';

Widget host(Widget child, {double scale = 1}) => MaterialApp(
      theme: buildTheme(useGoogleFonts: false),
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: w!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

Future<void> tallScreen(WidgetTester tester, {double width = 500}) async {
  tester.view.physicalSize = Size(width * 3, 12000);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

AuditScreen screen(
  AuditResult result, {
  VoidCallback? onAuditAnother,
  VoidCallback? onGoHome,
  bool withPreview = false,
}) =>
    AuditScreen(
      result: result,
      previewBytes: withPreview ? tinyPng : null,
      onAuditAnother: onAuditAnother ?? () {},
      onGoHome: onGoHome ?? () {},
    );

const organik = AuditItem(itemName: 'Kulit pisang', category: WasteCategory.organik);
const botol = AuditItem(
  itemName: 'Botol plastik',
  category: WasteCategory.anorganik,
  material: WasteMaterial.pet,
  note: 'Masih ada tutupnya.',
);
const baterai = AuditItem(
  itemName: 'Baterai bekas',
  category: WasteCategory.b3,
  note: 'Jangan dibuang ke tong biasa.',
);
const sachet = AuditItem(itemName: 'Sachet kopi', category: WasteCategory.residu);

void main() {
  group('ringkasan dan daftar', () {
    testWidgets('menampilkan ringkasan, jumlah benda, dan satu kartu per benda', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit())));

      expect(find.text('Isi kantong'), findsOneWidget);
      expect(find.text('Sisa makanan, botol, dan baterai.'), findsOneWidget);
      expect(find.text('3 benda'), findsOneWidget);
      expect(find.text('Kulit pisang'), findsOneWidget);
      expect(find.text('Botol plastik'), findsOneWidget);
      // Baterai (B3) tampil di peringatan dan di kartunya.
      expect(find.text('Baterai bekas'), findsNWidgets(2));
    });

    testWidgets('tiap kartu menampilkan kategori, dan bahan bila ada', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit())));

      expect(find.text('Organik'), findsOneWidget);
      expect(find.text('Anorganik • Plastik PET'), findsOneWidget);
      expect(find.text('Sampah B3'), findsOneWidget);
    });

    testWidgets('urutan kartu mengikuti urutan dari hasil', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit())));
      double top(String t) => tester.getTopLeft(find.text(t).last).dy;
      expect(top('Kulit pisang'), lessThan(top('Botol plastik')));
      expect(top('Botol plastik'), lessThan(top('Baterai bekas')));
    });

    testWidgets('pratinjau foto tampil bila ada', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit(), withPreview: true)));
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('delapan benda tampil semua', (tester) async {
      await tallScreen(tester);
      final items = [for (var i = 0; i < 8; i++) AuditItem(itemName: 'Benda $i', category: WasteCategory.residu)];
      await tester.pumpWidget(host(screen(testAudit(items: items))));
      expect(find.byWidgetPredicate((w) => w is Text && RegExp(r'^Benda \d$').hasMatch(w.data ?? '')), findsNWidgets(8));
      expect(find.text('8 benda'), findsOneWidget);
    });

    testWidgets('tanpa benda: pesan jelas, tanpa penilaian', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit(bin: DeclaredBin.organik, items: const []))));
      expect(find.text('Tidak ada benda yang terlihat jelas'), findsOneWidget);
      expect(find.text('Semua sesuai'), findsNothing);
      expect(find.text('Benda yang terlihat'), findsNothing);
      expect(find.text('0 benda'), findsOneWidget);
    });
  });

  group('salah tempat', () {
    testWidgets('kantong organik: botol dan baterai ditandai, kulit pisang tidak', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit(bin: DeclaredBin.organik))));

      expect(find.text('2 salah tempat'), findsOneWidget);
      expect(find.text('Kantong organik'), findsOneWidget);
      expect(find.text('Salah tempat. Pindahkan ke sampah anorganik'), findsOneWidget);
      expect(find.text('Salah tempat. Pindahkan ke titik pengumpulan B3'), findsOneWidget);
      expect(find.textContaining('Pindahkan ke sampah organik'), findsNothing);
    });

    testWidgets('semua cocok: "Semua sesuai", tanpa penanda', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(
        host(screen(testAudit(bin: DeclaredBin.organik, items: const [organik, organik]))),
      );
      expect(find.text('Semua sesuai'), findsOneWidget);
      expect(find.textContaining('Salah tempat'), findsNothing);
    });

    testWidgets('kantong anorganik: sachet (residu) ditandai pindah ke residu', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit(bin: DeclaredBin.anorganik, items: const [botol, sachet]))));
      expect(find.text('Salah tempat. Pindahkan ke sampah residu'), findsOneWidget);
      expect(find.text('1 salah tempat'), findsOneWidget);
    });

    testWidgets('tanpa jenis kantong: tidak ada penilaian sama sekali', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit())));
      expect(find.textContaining('Salah tempat'), findsNothing);
      expect(find.textContaining('salah tempat'), findsNothing);
      expect(find.text('Semua sesuai'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && RegExp(r'^Kantong (organik|anorganik|residu|campuran)').hasMatch(w.data ?? ''),
        ),
        findsNothing,
      );
    });

    testWidgets('"lainnya": label kantong tampil tetapi tidak ada penilaian', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit(bin: DeclaredBin.lainnya))));
      expect(find.text('Kantong campuran / tidak tahu'), findsOneWidget);
      expect(find.textContaining('salah tempat'), findsNothing);
      expect(find.text('Semua sesuai'), findsNothing);
    });
  });

  group('peringatan B3', () {
    for (final bin in <DeclaredBin?>[null, ...DeclaredBin.values]) {
      testWidgets('selalu tampil bila ada B3, jenis kantong: ${bin?.value ?? 'tidak dipilih'}', (tester) async {
        await tallScreen(tester);
        await tester.pumpWidget(host(screen(testAudit(bin: bin))));
        expect(find.text('Ada limbah B3 di dalam kantong'), findsOneWidget);
        expect(find.text(b3SafetyText), findsOneWidget);
      });
    }

    testWidgets('menyebut nama benda B3 saja', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit())));
      // Satu di peringatan, satu di kartu.
      expect(find.text('Baterai bekas'), findsNWidgets(2));
      expect(find.text('Kulit pisang'), findsOneWidget);
    });

    testWidgets('tidak tampil tanpa benda B3', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit(bin: DeclaredBin.organik, items: const [organik, botol]))));
      expect(find.text('Ada limbah B3 di dalam kantong'), findsNothing);
    });

    testWidgets('peringatan berada di atas ringkasan', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit())));
      double top(String t) => tester.getTopLeft(find.text(t)).dy;
      expect(top('Ada limbah B3 di dalam kantong'), lessThan(top('Isi kantong')));
    });
  });

  group('lembar detail', () {
    testWidgets('mengetuk kartu membuka detail: bahan, catatan, dan cara menangani', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit())));

      await tester.tap(find.text('Botol plastik'));
      await tester.pumpAndSettle();

      expect(find.text('Bahan: Plastik PET'), findsOneWidget);
      expect(find.text('Masih ada tutupnya.'), findsOneWidget);
      expect(find.text('Cara menangani'), findsOneWidget);
      for (final line in categoryHandling(WasteCategory.anorganik)) {
        expect(find.text(line), findsOneWidget);
      }
    });

    testWidgets('detail benda salah tempat memuat tujuan yang benar', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit(bin: DeclaredBin.organik))));

      await tester.tap(find.text('Botol plastik'));
      await tester.pumpAndSettle();

      expect(find.text('Salah tempat'), findsOneWidget);
      expect(find.text('Pindahkan ke sampah anorganik.'), findsOneWidget);
    });

    testWidgets('detail benda yang cocok tidak memuat blok salah tempat', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit(bin: DeclaredBin.organik))));

      await tester.tap(find.text('Kulit pisang'));
      await tester.pumpAndSettle();

      expect(find.text('Salah tempat'), findsNothing);
      expect(find.text('Cara menangani'), findsOneWidget);
    });

    testWidgets('detail B3 memuat peringatan keselamatan, tanpa kantong dipilih sekalipun', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit())));

      await tester.tap(find.text('Baterai bekas').last);
      await tester.pumpAndSettle();

      expect(find.text('Peringatan keselamatan B3'), findsOneWidget);
      expect(find.text('Jangan dibuang ke tong biasa.'), findsOneWidget);
    });

    testWidgets('detail non-B3 tidak memuat peringatan B3', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit())));
      await tester.tap(find.text('Kulit pisang'));
      await tester.pumpAndSettle();
      expect(find.text('Peringatan keselamatan B3'), findsNothing);
    });

    testWidgets('tombol Tutup menutup lembar', (tester) async {
      await tallScreen(tester);
      await tester.pumpWidget(host(screen(testAudit())));
      await tester.tap(find.text('Kulit pisang'));
      await tester.pumpAndSettle();
      expect(find.text('Cara menangani'), findsOneWidget);

      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();
      expect(find.text('Cara menangani'), findsNothing);
    });
  });

  group('tombol dan aksesibilitas', () {
    testWidgets('tombol bawah memanggil callback masing-masing', (tester) async {
      await tallScreen(tester);
      var another = 0;
      var home = 0;
      await tester.pumpWidget(host(screen(testAudit(), onAuditAnother: () => another++, onGoHome: () => home++)));

      await tester.tap(find.text('Audit Kantong Lain'));
      await tester.tap(find.text('Kembali ke Beranda'));
      expect((another, home), (1, 1));
    });

    testWidgets('kartu salah tempat diumumkan lengkap oleh pembaca layar', (tester) async {
      await tallScreen(tester);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(screen(testAudit(bin: DeclaredBin.organik))));

      expect(
        find.bySemanticsLabel('Botol plastik, Anorganik, Plastik PET, salah tempat, pindahkan ke sampah anorganik. Ketuk untuk detail.'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Kulit pisang, Organik. Ketuk untuk detail.'), findsOneWidget);
      handle.dispose();
    });
  });

  group('tata letak', () {
    testWidgets('lebar 360 dp dengan nama dan catatan panjang: tidak overflow', (tester) async {
      await tallScreen(tester, width: 360);
      final long = AuditItem(
        itemName: 'Wadah makanan plastik berminyak berukuran besar ${'x' * 60}',
        category: WasteCategory.anorganik,
        material: WasteMaterial.ldpeFilm,
        note: 'Catatan sangat panjang ${'y' * 100}',
      );
      await tester.pumpWidget(
        host(screen(testAudit(bin: DeclaredBin.organik, items: [long, baterai, organik, sachet]), withPreview: true)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('font sistem 2x di 360 dp: tidak overflow, termasuk lembar detail', (tester) async {
      await tallScreen(tester, width: 360);
      await tester.pumpWidget(host(screen(testAudit(bin: DeclaredBin.organik), withPreview: true), scale: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Botol plastik'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
