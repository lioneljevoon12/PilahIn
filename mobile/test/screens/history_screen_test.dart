import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/history_entry.dart';
import 'package:pilahin/screens/history_screen.dart';
import 'package:pilahin/state/tab_state.dart';

import '../helpers/fakes.dart';

// Patokan waktu: 13 Des 2026 10.00 WIB.
final now = DateTime.utc(2026, 12, 13, 3);

Widget host(ProviderContainer c) => UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: buildTheme(useGoogleFonts: false),
        home: const Scaffold(body: SingleChildScrollView(child: HistoryScreen())),
      ),
    );

Future<void> useTallScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1500, 9000);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('riwayat kosong menampilkan keadaan kosong dan ajakan memulai', (tester) async {
    await useTallScreen(tester);
    final c = makeContainer(now: now);
    addTearDown(c.dispose);

    await tester.pumpWidget(host(c));
    await tester.pumpAndSettle();

    expect(find.text('Belum ada riwayat'), findsOneWidget);
    expect(find.text('Mulai Memilah'), findsOneWidget);
    expect(find.text('Hapus riwayat'), findsNothing);
    expect(find.text('Streak'), findsNothing);
  });

  testWidgets('"Mulai Memilah" pindah ke tab Beranda', (tester) async {
    await useTallScreen(tester);
    final c = makeContainer(now: now);
    addTearDown(c.dispose);
    c.read(tabProvider.notifier).select(AppTab.riwayat);

    await tester.pumpWidget(host(c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mulai Memilah'));

    expect(c.read(tabProvider), AppTab.beranda);
  });

  group('dengan riwayat', () {
    InMemoryHistoryRepository seeded() => InMemoryHistoryRepository([
          testEntry(id: 'a', name: 'Kulit pisang', category: WasteCategory.organik, ts: now, source: HistorySource.text),
          testEntry(id: 'b', name: 'Botol plastik PET', category: WasteCategory.anorganik, ts: now.subtract(const Duration(hours: 1))),
          testEntry(id: 'c', name: 'Baterai bekas', category: WasteCategory.b3, ts: now.subtract(const Duration(days: 1))),
          testEntry(id: 'd', name: 'Puntung rokok', category: WasteCategory.residu, ts: DateTime.utc(2026, 12, 10, 3)),
        ]);

    testWidgets('menampilkan kartu statistik', (tester) async {
      await useTallScreen(tester);
      final c = makeContainer(history: seeded(), now: now);
      addTearDown(c.dispose);

      await tester.pumpWidget(host(c));
      await tester.pumpAndSettle();

      expect(find.text('Riwayat'), findsOneWidget);
      expect(find.text('Hari ini'), findsOneWidget);
      expect(find.text('Streak'), findsOneWidget);
      expect(find.text('Total'), findsOneWidget);
      expect(find.text('Streak terpanjang'), findsOneWidget);

      // Hari ini 2 entri, streak 2 hari (hari ini + kemarin), total 4, terpanjang 2.
      Finder valueIn(String label) => find.descendant(
            of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first,
            matching: find.byType(Text),
          );
      expect(valueIn('Hari ini'), findsWidgets);
      expect(find.text('4 entri'), findsOneWidget);
    });

    testWidgets('angka statistik benar (diperiksa lewat semantik)', (tester) async {
      await useTallScreen(tester);
      final handle = tester.ensureSemantics();
      final c = makeContainer(history: seeded(), now: now);
      addTearDown(c.dispose);

      await tester.pumpWidget(host(c));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Hari ini: 2 sampah'), findsOneWidget);
      expect(find.bySemanticsLabel('Streak: 2 hari'), findsOneWidget);
      expect(find.bySemanticsLabel('Total: 4 sampah'), findsOneWidget);
      expect(find.bySemanticsLabel('Streak terpanjang: 2 hari'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('rincian per kategori', (tester) async {
      await useTallScreen(tester);
      final handle = tester.ensureSemantics();
      final c = makeContainer(history: seeded(), now: now);
      addTearDown(c.dispose);

      await tester.pumpWidget(host(c));
      await tester.pumpAndSettle();

      expect(find.text('Per kategori'), findsOneWidget);
      expect(find.bySemanticsLabel('Organik: 1'), findsOneWidget);
      expect(find.bySemanticsLabel('Anorganik: 1'), findsOneWidget);
      expect(find.bySemanticsLabel('Sampah B3: 1'), findsOneWidget);
      expect(find.bySemanticsLabel('Residu: 1'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('daftar entri memuat nama, sumber, dan waktu WIB', (tester) async {
      await useTallScreen(tester);
      final c = makeContainer(history: seeded(), now: now);
      addTearDown(c.dispose);

      await tester.pumpWidget(host(c));
      await tester.pumpAndSettle();

      expect(find.text('Kulit pisang'), findsOneWidget);
      expect(find.text('Teks • Hari ini, 10.00'), findsOneWidget);
      expect(find.text('Botol plastik PET'), findsOneWidget);
      expect(find.text('Foto • Hari ini, 09.00'), findsOneWidget);
      expect(find.text('Foto • Kemarin, 10.00'), findsOneWidget);
      expect(find.text('Foto • 10 Des 2026, 10.00'), findsOneWidget);
    });

    testWidgets('daftar terurut terbaru di atas', (tester) async {
      await useTallScreen(tester);
      final c = makeContainer(history: seeded(), now: now);
      addTearDown(c.dispose);

      await tester.pumpWidget(host(c));
      await tester.pumpAndSettle();

      double top(String t) => tester.getTopLeft(find.text(t)).dy;
      expect(top('Kulit pisang'), lessThan(top('Botol plastik PET')));
      expect(top('Botol plastik PET'), lessThan(top('Baterai bekas')));
      expect(top('Baterai bekas'), lessThan(top('Puntung rokok')));
    });

    testWidgets('catatan privasi ditampilkan', (tester) async {
      await useTallScreen(tester);
      final c = makeContainer(history: seeded(), now: now);
      addTearDown(c.dispose);

      await tester.pumpWidget(host(c));
      await tester.pumpAndSettle();

      expect(find.textContaining('hanya disimpan di perangkat ini'), findsOneWidget);
      expect(find.textContaining('Foto tidak pernah disimpan'), findsOneWidget);
    });

    testWidgets('hapus riwayat: dialog konfirmasi, "Batal" tidak menghapus', (tester) async {
      await useTallScreen(tester);
      final repo = seeded();
      final c = makeContainer(history: repo, now: now);
      addTearDown(c.dispose);

      await tester.pumpWidget(host(c));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus riwayat'));
      await tester.pumpAndSettle();

      expect(find.text('Hapus semua riwayat?'), findsOneWidget);
      expect(find.textContaining('tidak bisa dibatalkan'), findsOneWidget);

      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(find.text('Hapus semua riwayat?'), findsNothing);
      expect(repo.stored, hasLength(4));
      expect(repo.clearCalls, 0);
      expect(find.text('Kulit pisang'), findsOneWidget);
    });

    testWidgets('hapus riwayat: "Hapus" mengosongkan penyimpanan dan menampilkan keadaan kosong', (tester) async {
      await useTallScreen(tester);
      final repo = seeded();
      final c = makeContainer(history: repo, now: now);
      addTearDown(c.dispose);

      await tester.pumpWidget(host(c));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus riwayat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();

      expect(repo.stored, isEmpty);
      expect(repo.clearCalls, 1);
      expect(find.text('Belum ada riwayat'), findsOneWidget);
      expect(find.text('Kulit pisang'), findsNothing);
    });

    testWidgets('tidak ada overflow pada font sistem 2x di layar sempit', (tester) async {
      tester.view.physicalSize = const Size(1080, 9000); // 360 dp
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final c = makeContainer(history: seeded(), now: now);
      addTearDown(c.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MediaQuery(
            data: const MediaQueryData(size: Size(360, 3000), textScaler: TextScaler.linear(2)),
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
}
