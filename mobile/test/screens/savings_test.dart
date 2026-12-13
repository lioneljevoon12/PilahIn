import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/material_price.dart';
import 'package:pilahin/screens/history_screen.dart';
import 'package:pilahin/state/price_providers.dart';

import '../helpers/fakes.dart';

// Semua angka di berkas tes ini adalah FIXTURE uji, bukan data harga.

final now = DateTime.utc(2026, 12, 13, 3);

Widget host(ProviderContainer c) => UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: buildTheme(useGoogleFonts: false),
        home: const Scaffold(body: SingleChildScrollView(child: HistoryScreen())),
      ),
    );

Future<void> tallScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1500, 12000);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

// PET: tengah 3000 Rp/kg × 20 g = Rp 60 per benda. Kardus: harga ada, berat tidak ada.
PriceTable table({List<CityOption> cities = testCities, String city = 'surabaya'}) => testPriceTable(
      city: city,
      cities: cities,
      prices: {
        WasteMaterial.pet: testPrice(WasteMaterial.pet, min: 2000, max: 4000, weight: 20),
        WasteMaterial.kardus: testPrice(WasteMaterial.kardus, min: 500, max: 1500, weight: null),
      },
    );

InMemoryHistoryRepository history(List<WasteMaterial> materials) => InMemoryHistoryRepository([
      for (var i = 0; i < materials.length; i++)
        testEntry(
          id: 'e$i',
          name: 'Benda $i',
          ts: now.subtract(Duration(minutes: i)),
          material: materials[i],
          category: materials[i] == WasteMaterial.none ? WasteCategory.organik : WasteCategory.anorganik,
        ),
    ]);

Future<ProviderContainer> start(
  WidgetTester tester, {
  required InMemoryHistoryRepository repo,
  FakePriceService? prices,
}) async {
  await tallScreen(tester);
  final c = makeContainer(history: repo, now: now, prices: prices ?? FakePriceService(table: table()));
  addTearDown(c.dispose);
  await tester.pumpWidget(host(c));
  await tester.pumpAndSettle();
  return c;
}

void main() {
  group('Tabungan Sampah', () {
    testWidgets('menampilkan perkiraan total dari benda yang punya harga dan berat', (tester) async {
      await start(tester, repo: history([WasteMaterial.pet, WasteMaterial.pet, WasteMaterial.pet]));

      expect(find.text('Tabungan Sampah'), findsOneWidget);
      expect(find.text('≈ Rp 180'), findsOneWidget); // 3 × Rp 60
    });

    testWidgets('menjelaskan cara menghitung, jumlah benda, dan kota', (tester) async {
      await start(tester, repo: history([WasteMaterial.pet, WasteMaterial.pet]));

      expect(
        find.textContaining('Perkiraan kasar dari 2 benda yang punya data harga di Surabaya'),
        findsOneWidget,
      );
      expect(find.textContaining('berat tipikal satu benda × harga tengah per kg'), findsOneWidget);
    });

    testWidgets('benda tanpa berat/harga dilaporkan "belum dihitung", bukan dianggap nol', (tester) async {
      await start(
        tester,
        repo: history([WasteMaterial.pet, WasteMaterial.kardus, WasteMaterial.kaca]),
      );

      expect(find.text('≈ Rp 60'), findsOneWidget);
      expect(find.textContaining('2 benda lain belum dihitung'), findsOneWidget);
    });

    testWidgets('tanpa benda yang belum dihitung, catatan itu tidak muncul', (tester) async {
      await start(tester, repo: history([WasteMaterial.pet]));
      expect(find.textContaining('belum dihitung'), findsNothing);
    });

    testWidgets('benda organik/B3 (tanpa bahan) tidak dihitung dan tidak dianggap "belum dihitung"', (tester) async {
      await start(tester, repo: history([WasteMaterial.pet, WasteMaterial.none, WasteMaterial.none]));

      expect(find.text('≈ Rp 60'), findsOneWidget);
      expect(find.textContaining('belum dihitung'), findsNothing);
      expect(find.textContaining('dari 1 benda'), findsOneWidget);
    });

    testWidgets('tersembunyi jika tabel harga kosong (belum ada data)', (tester) async {
      await start(
        tester,
        repo: history([WasteMaterial.pet]),
        prices: FakePriceService(table: testPriceTable()),
      );
      expect(find.text('Tabungan Sampah'), findsNothing);
      expect(find.textContaining('≈ Rp'), findsNothing);
    });

    testWidgets('tersembunyi jika harga gagal dimuat (offline)', (tester) async {
      await start(
        tester,
        repo: history([WasteMaterial.pet]),
        prices: FakePriceService(error: Exception('offline')),
      );
      expect(find.text('Tabungan Sampah'), findsNothing);
      expect(find.text('Per kategori'), findsOneWidget, reason: 'sisa layar Riwayat tetap normal');
    });

    testWidgets('tersembunyi jika tidak ada satu pun benda yang bisa dihitung', (tester) async {
      await start(tester, repo: history([WasteMaterial.none, WasteMaterial.kardus]));
      expect(find.text('Tabungan Sampah'), findsNothing);
    });

    testWidgets('berubah mengikuti harga terbaru', (tester) async {
      final service = FakePriceService(table: table());
      final c = await start(tester, repo: history([WasteMaterial.pet]), prices: service);
      expect(find.text('≈ Rp 60'), findsOneWidget);

      // Harga naik: tengah 6000 Rp/kg × 20 g = Rp 120.
      service.table = testPriceTable(
        prices: {WasteMaterial.pet: testPrice(WasteMaterial.pet, min: 5000, max: 7000, weight: 20)},
      );
      c.invalidate(pricesProvider);
      await tester.pumpAndSettle();

      expect(find.text('≈ Rp 120'), findsOneWidget);
    });

    testWidgets('pembaca layar mendapat label total yang jelas', (tester) async {
      final handle = tester.ensureSemantics();
      await start(tester, repo: history([WasteMaterial.pet, WasteMaterial.pet]));
      expect(find.bySemanticsLabel('Perkiraan tabungan sampah Rp 120'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('tidak overflow pada font sistem 2x di layar sempit', (tester) async {
      tester.view.physicalSize = const Size(1080, 12000);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      final c = makeContainer(history: history([WasteMaterial.pet, WasteMaterial.kaca]), now: now, prices: FakePriceService(table: table()));
      addTearDown(c.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(360, 4000), textScaler: TextScaler.linear(2)),
            child: MaterialApp(
              theme: buildTheme(useGoogleFonts: false),
              home: const Scaffold(body: SingleChildScrollView(child: HistoryScreen())),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });

  group('pemilih kota', () {
    const two = [CityOption(id: 'surabaya', name: 'Surabaya'), CityOption(id: 'bandung', name: 'Bandung')];

    testWidgets('tidak tampil jika hanya ada satu kota', (tester) async {
      await start(tester, repo: history([WasteMaterial.pet]));
      expect(find.textContaining('Harga untuk'), findsNothing);
    });

    testWidgets('tampil jika ada lebih dari satu kota, menampilkan kota aktif', (tester) async {
      await start(
        tester,
        repo: history([WasteMaterial.pet]),
        prices: FakePriceService(table: table(cities: two)),
      );
      expect(find.text('Harga untuk Surabaya'), findsOneWidget);
    });

    testWidgets('memilih kota lain memuat harga kota itu dan menyimpan pilihan', (tester) async {
      final service = FakePriceService(onFetch: (city) async => table(cities: two, city: city));
      final c = await start(tester, repo: history([WasteMaterial.pet]), prices: service);

      await tester.tap(find.text('Harga untuk Surabaya'));
      await tester.pumpAndSettle();
      expect(find.text('Bandung'), findsOneWidget);
      await tester.tap(find.text('Bandung'));
      await tester.pumpAndSettle();

      expect(c.read(cityProvider), 'bandung');
      expect(service.requested, ['surabaya', 'bandung']);
      expect(find.text('Harga untuk Bandung'), findsOneWidget);
    });
  });
}
