import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/material_price.dart';
import 'package:pilahin/screens/result_screen.dart';

import '../helpers/fakes.dart';

// Semua angka di berkas tes ini adalah FIXTURE uji, bukan data harga.

Widget host(Widget child, {double scale = 1}) => MaterialApp(
      theme: buildTheme(useGoogleFonts: false),
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
        child: w!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

Future<void> tallScreen(WidgetTester tester, {double width = 500}) async {
  tester.view.physicalSize = Size(width * 3, 9000);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

ClassificationResult result({WasteMaterial material = WasteMaterial.pet}) =>
    testResult(WasteCategory.anorganik, name: 'Botol plastik PET', material: material);

ResultScreen screen({
  MaterialPrice? price,
  String? cityName = 'Surabaya',
  ValueChanged<String>? onOpenUrl,
}) =>
    ResultScreen(
      result: result(),
      previewBytes: null,
      onSortAnother: () {},
      price: price,
      cityName: cityName,
      onOpenUrl: onOpenUrl,
    );

final updated = DateTime.utc(2026, 12, 10, 3);

void main() {
  testWidgets('tanpa harga: kartu Perkiraan Nilai tidak tampil', (tester) async {
    await tallScreen(tester);
    await tester.pumpWidget(host(screen()));
    expect(find.text('Perkiraan Nilai'), findsNothing);
    expect(find.textContaining('Rp'), findsNothing);
  });

  testWidgets('menampilkan rentang harga per kg dan lokasinya', (tester) async {
    await tallScreen(tester);
    await tester.pumpWidget(host(screen(price: testPrice(WasteMaterial.pet, min: 1500, max: 3700))));

    expect(find.text('Perkiraan Nilai'), findsOneWidget);
    expect(find.text('Rp 1.500–3.700'), findsOneWidget);
    expect(find.text('per kg'), findsOneWidget);
    expect(find.text('Harga beli bank sampah atau pengepul di Surabaya'), findsOneWidget);
  });

  testWidgets('tanpa nama kota, keterangan tidak menyebut kota', (tester) async {
    await tallScreen(tester);
    await tester.pumpWidget(host(screen(price: testPrice(WasteMaterial.pet), cityName: null)));
    expect(find.text('Harga beli bank sampah atau pengepul'), findsOneWidget);
  });

  testWidgets('berat diketahui: menampilkan jumlah benda per kg dan nilai satu benda', (tester) async {
    await tallScreen(tester);
    // tengah 3000 Rp/kg × 20 g = Rp 60 per benda; 1000/20 = 50 benda per kg
    await tester.pumpWidget(host(screen(price: testPrice(WasteMaterial.pet, min: 2000, max: 4000, weight: 20))));

    expect(
      find.text('Sekitar 50 benda seperti ini = 1 kg. Satu benda ini bernilai sekitar Rp 60.'),
      findsOneWidget,
    );
  });

  testWidgets('berat tidak diketahui: baris benda per kg dihilangkan, harga per kg tetap tampil', (tester) async {
    await tallScreen(tester);
    await tester.pumpWidget(host(screen(price: testPrice(WasteMaterial.pet, weight: null))));

    expect(find.textContaining('Sekitar'), findsNothing);
    expect(find.text('Perkiraan Nilai'), findsOneWidget);
    expect(find.textContaining('Rp 2.000–4.000'), findsOneWidget);
  });

  testWidgets('selalu diberi label "perkiraan" dan peringatan harga bisa berbeda', (tester) async {
    await tallScreen(tester);
    await tester.pumpWidget(host(screen(price: testPrice(WasteMaterial.pet))));

    expect(find.text('Perkiraan Nilai'), findsOneWidget);
    expect(find.text('Perkiraan kasar. Harga bisa berbeda di tempatmu.'), findsOneWidget);
  });

  testWidgets('menampilkan tanggal pembaruan menurut WIB', (tester) async {
    await tallScreen(tester);
    await tester.pumpWidget(host(screen(price: testPrice(WasteMaterial.pet, updatedAt: updated))));
    expect(find.text('Diperbarui 10 Des 2026'), findsOneWidget);
  });

  testWidgets('tanpa tanggal: data manual diberi label "Perkiraan manual"', (tester) async {
    await tallScreen(tester);
    await tester.pumpWidget(host(screen(price: testPrice(WasteMaterial.pet, origin: PriceOrigin.manual))));
    expect(find.text('Perkiraan manual'), findsOneWidget);
  });

  testWidgets('tanpa tanggal dan bukan manual: tidak berpura-pura punya tanggal', (tester) async {
    await tallScreen(tester);
    await tester.pumpWidget(host(screen(price: testPrice(WasteMaterial.pet, origin: PriceOrigin.grounding))));
    expect(find.text('Tanggal pembaruan tidak diketahui'), findsOneWidget);
    expect(find.textContaining('Diperbarui'), findsNothing);
  });

  testWidgets('sumber ditampilkan sebagai tautan dan diteruskan ke onOpenUrl saat diketuk', (tester) async {
    await tallScreen(tester);
    final opened = <String>[];
    final price = testPrice(
      WasteMaterial.pet,
      sources: const [
        PriceSource(title: 'Berita Harga Sampah', url: 'https://berita.test/a'),
        PriceSource(title: 'Bank Sampah Kota', url: 'https://bank.test/b'),
      ],
    );
    await tester.pumpWidget(host(screen(price: price, onOpenUrl: opened.add)));

    expect(find.text('Berita Harga Sampah'), findsOneWidget);
    expect(find.text('Bank Sampah Kota'), findsOneWidget);
    await tester.tap(find.text('Bank Sampah Kota'));
    await tester.tap(find.text('Berita Harga Sampah'));

    expect(opened, ['https://bank.test/b', 'https://berita.test/a']);
  });

  testWidgets('paling banyak 3 sumber ditampilkan', (tester) async {
    await tallScreen(tester);
    final price = testPrice(
      WasteMaterial.pet,
      sources: [for (var i = 0; i < 5; i++) PriceSource(title: 'Sumber $i', url: 'https://s.test/$i')],
    );
    await tester.pumpWidget(host(screen(price: price, onOpenUrl: (_) {})));

    expect(find.textContaining('Sumber '), findsNWidgets(3));
  });

  testWidgets('tanpa sumber: tidak ada tautan', (tester) async {
    await tallScreen(tester);
    await tester.pumpWidget(host(screen(price: testPrice(WasteMaterial.pet))));
    expect(find.byIcon(Icons.open_in_new_rounded), findsNothing);
  });

  testWidgets('nilai satu benda yang sangat kecil tidak tampil sebagai Rp 0', (tester) async {
    await tallScreen(tester);
    // 3000 Rp/kg × 0,1 g → Rp 0,3 per benda
    await tester.pumpWidget(host(screen(price: testPrice(WasteMaterial.pet, min: 3000, max: 3000, weight: 0.1))));
    expect(find.textContaining('< Rp 1'), findsOneWidget);
    expect(find.textContaining('Rp 0.'), findsNothing);
  });

  testWidgets('kartu berada setelah Cara Membuang dan sebelum Tahukah Kamu', (tester) async {
    await tallScreen(tester);
    await tester.pumpWidget(host(screen(price: testPrice(WasteMaterial.pet))));

    double top(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(top('Cara Membuang'), lessThan(top('Perkiraan Nilai')));
    expect(top('Perkiraan Nilai'), lessThan(top('Tahukah Kamu?')));
  });

  testWidgets('pembaca layar mendapat label harga yang jelas', (tester) async {
    await tallScreen(tester);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(screen(price: testPrice(WasteMaterial.pet, min: 1500, max: 3700))));

    expect(find.bySemanticsLabel('Perkiraan harga Rp 1.500–3.700 per kilogram'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('tidak overflow pada layar sempit dengan font sistem 2x dan judul sumber panjang', (tester) async {
    await tallScreen(tester, width: 360);
    final price = testPrice(
      WasteMaterial.pet,
      min: 10000,
      max: 15000,
      updatedAt: updated,
      sources: [
        PriceSource(title: 'Judul sumber yang sangat panjang sekali ${'x' * 80}', url: 'https://s.test/1'),
        PriceSource(title: 'Sumber kedua dengan nama yang juga cukup panjang', url: 'https://s.test/2'),
      ],
    );
    await tester.pumpWidget(host(screen(price: price, cityName: 'Kota Dengan Nama Sangat Panjang Sekali'), scale: 2));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
