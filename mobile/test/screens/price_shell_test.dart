import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/material_price.dart';
import 'package:pilahin/screens/app_shell.dart';
import 'package:pilahin/state/providers.dart';

import '../helpers/fakes.dart';

// Semua angka di berkas tes ini adalah FIXTURE uji, bukan data harga.

Widget app(ProviderContainer c) => UncontrolledProviderScope(
      container: c,
      child: MaterialApp(theme: buildTheme(useGoogleFonts: false), home: const AppShell()),
    );

Future<ProviderContainer> start(
  WidgetTester tester, {
  required FakeApiClient api,
  required FakePriceService prices,
}) async {
  tester.view.physicalSize = const Size(1500, 6000);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  final c = makeContainer(api: api, prices: prices);
  addTearDown(c.dispose);
  await tester.pumpWidget(app(c));
  await tester.pumpAndSettle();
  return c;
}

FakeApiClient apiReturning(WasteMaterial material, {WasteCategory category = WasteCategory.anorganik}) =>
    FakeApiClient(onClassify: () async => testResult(category, name: 'Benda uji', material: material));

PriceTable petTable() => testPriceTable(
      prices: {
        WasteMaterial.pet: testPrice(
          WasteMaterial.pet,
          min: 1500,
          max: 3700,
          weight: 20,
          updatedAt: DateTime.utc(2026, 12, 10, 3),
          sources: const [PriceSource(title: 'Berita Harga', url: 'https://berita.test/a')],
        ),
      },
    );

Future<void> takePhoto(WidgetTester tester, ProviderContainer c) async {
  await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hasil PET dengan data harga menampilkan kartu Perkiraan Nilai lengkap', (tester) async {
    final c = await start(tester, api: apiReturning(WasteMaterial.pet), prices: FakePriceService(table: petTable()));
    await takePhoto(tester, c);

    expect(find.text('Perkiraan Nilai'), findsOneWidget);
    expect(find.text('Rp 1.500–3.700'), findsOneWidget);
    expect(find.text('Harga beli bank sampah atau pengepul di Surabaya'), findsOneWidget);
    expect(find.text('Diperbarui 10 Des 2026'), findsOneWidget);
    expect(find.text('Berita Harga'), findsOneWidget);
    expect(find.text('Perkiraan kasar. Harga bisa berbeda di tempatmu.'), findsOneWidget);
  });

  testWidgets('tanpa data harga sama sekali: hasil tampil normal tanpa kartu nilai', (tester) async {
    final c = await start(tester, api: apiReturning(WasteMaterial.pet), prices: FakePriceService());
    await takePhoto(tester, c);

    expect(find.text('Cara Membuang'), findsOneWidget);
    expect(find.text('Perkiraan Nilai'), findsNothing);
  });

  testWidgets('benda tanpa bahan (organik) tidak punya kartu walau harga lain tersedia', (tester) async {
    final c = await start(
      tester,
      api: apiReturning(WasteMaterial.none, category: WasteCategory.organik),
      prices: FakePriceService(table: petTable()),
    );
    await takePhoto(tester, c);

    expect(find.text('Cara Membuang'), findsOneWidget);
    expect(find.text('Perkiraan Nilai'), findsNothing);
  });

  testWidgets('bahan yang tidak ada di tabel harga tidak punya kartu', (tester) async {
    final c = await start(tester, api: apiReturning(WasteMaterial.kaca), prices: FakePriceService(table: petTable()));
    await takePhoto(tester, c);

    expect(find.text('Perkiraan Nilai'), findsNothing);
  });

  testWidgets('harga gagal dimuat: hasil tetap tampil tanpa kartu dan tanpa error', (tester) async {
    final c = await start(
      tester,
      api: apiReturning(WasteMaterial.pet),
      prices: FakePriceService(error: Exception('offline')),
    );
    await takePhoto(tester, c);

    expect(find.text('Cara Membuang'), findsOneWidget);
    expect(find.text('Perkiraan Nilai'), findsNothing);
    expect(find.text('Gagal'), findsNothing);
  });

  testWidgets('harga yang sempat gagal dimuat tersedia lagi pada klasifikasi berikutnya', (tester) async {
    final prices = FakePriceService(error: Exception('offline'));
    final c = await start(tester, api: apiReturning(WasteMaterial.pet), prices: prices);

    // Jaringan pulih sebelum foto berikutnya.
    prices.error = null;
    prices.table = petTable();
    await takePhoto(tester, c);

    expect(find.text('Perkiraan Nilai'), findsOneWidget);
    expect(find.text('Rp 1.500–3.700'), findsOneWidget);
  });

  testWidgets('mengetuk sumber tidak membuat crash walau peluncur tautan tidak tersedia', (tester) async {
    final c = await start(tester, api: apiReturning(WasteMaterial.pet), prices: FakePriceService(table: petTable()));
    await takePhoto(tester, c);

    await tester.ensureVisible(find.text('Berita Harga'));
    await tester.tap(find.text('Berita Harga'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Perkiraan Nilai'), findsOneWidget);
  });
}
