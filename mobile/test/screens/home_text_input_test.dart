import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/screens/home_screen.dart';
import 'package:pilahin/state/app_state.dart';
import 'package:pilahin/state/providers.dart';

import '../helpers/fakes.dart';

Widget host(ProviderContainer c) => UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: buildTheme(useGoogleFonts: false),
        home: const Scaffold(body: SingleChildScrollView(child: HomeScreen())),
      ),
    );

Future<void> tallScreen(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1500, 6000);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

VoidCallback? sendHandler(WidgetTester tester) =>
    tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.send_rounded)).onPressed;

void main() {
  testWidgets('menampilkan kolom teks dengan petunjuk dan tombol kirim nonaktif', (tester) async {
    await tallScreen(tester);
    final c = makeContainer();
    addTearDown(c.dispose);

    await tester.pumpWidget(host(c));
    await tester.pump();

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Contoh: kardus pizza bekas'), findsOneWidget);
    expect(find.text('atau'), findsOneWidget);
    expect(sendHandler(tester), isNull);
  });

  testWidgets('tombol kirim aktif mulai 2 karakter bermakna', (tester) async {
    await tallScreen(tester);
    final c = makeContainer();
    addTearDown(c.dispose);
    await tester.pumpWidget(host(c));

    await tester.enterText(find.byType(TextField), 'a');
    await tester.pump();
    expect(sendHandler(tester), isNull);

    await tester.enterText(find.byType(TextField), '   a   ');
    await tester.pump();
    expect(sendHandler(tester), isNull, reason: 'spasi tidak dihitung');

    await tester.enterText(find.byType(TextField), 'ab');
    await tester.pump();
    expect(sendHandler(tester), isNotNull);

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(sendHandler(tester), isNull);
  });

  testWidgets('mengetuk kirim mengirim teks, mengosongkan kolom, dan menutup keyboard', (tester) async {
    await tallScreen(tester);
    final api = FakeApiClient();
    final c = makeContainer(api: api);
    addTearDown(c.dispose);
    await tester.pumpWidget(host(c));

    await tester.enterText(find.byType(TextField), '  kardus pizza bekas  ');
    await tester.pump();
    await tester.tap(find.byTooltip('Kirim'));
    await tester.pumpAndSettle();

    expect(api.textCalls, ['kardus pizza bekas']);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    expect(sendHandler(tester), isNull);
    expect(c.read(appControllerProvider).view, isNot(AppView.home));
  });

  testWidgets('tombol "kirim" di keyboard juga mengirim', (tester) async {
    await tallScreen(tester);
    final api = FakeApiClient();
    final c = makeContainer(api: api);
    addTearDown(c.dispose);
    await tester.pumpWidget(host(c));

    await tester.enterText(find.byType(TextField), 'botol kaca');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    expect(api.textCalls, ['botol kaca']);
  });

  testWidgets('tombol "kirim" di keyboard tidak mengirim jika teks terlalu pendek', (tester) async {
    await tallScreen(tester);
    final api = FakeApiClient();
    final c = makeContainer(api: api);
    addTearDown(c.dispose);
    await tester.pumpWidget(host(c));

    await tester.enterText(find.byType(TextField), 'a');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();

    expect(api.textCalls, isEmpty);
  });

  testWidgets('teks dibatasi 200 karakter', (tester) async {
    await tallScreen(tester);
    final c = makeContainer();
    addTearDown(c.dispose);
    await tester.pumpWidget(host(c));

    await tester.enterText(find.byType(TextField), 'a' * 250);
    await tester.pump();

    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text.length, 200);
  });

  testWidgets('penghitung karakter bawaan TextField tidak ditampilkan', (tester) async {
    await tallScreen(tester);
    final c = makeContainer();
    addTearDown(c.dispose);
    await tester.pumpWidget(host(c));

    await tester.enterText(find.byType(TextField), 'abc');
    await tester.pump();

    expect(find.text('3/200'), findsNothing);
  });

  testWidgets('counter "sudah memilah" berasal dari riwayat hari ini', (tester) async {
    await tallScreen(tester);
    final now = DateTime.utc(2026, 12, 13, 3);
    final repo = InMemoryHistoryRepository([
      testEntry(id: 'a', ts: now),
      testEntry(id: 'b', ts: now.subtract(const Duration(hours: 1))),
      testEntry(id: 'c', ts: now.subtract(const Duration(days: 2))), // bukan hari ini
    ]);
    final c = makeContainer(history: repo, now: now);
    addTearDown(c.dispose);

    await tester.pumpWidget(host(c));
    await tester.pumpAndSettle();

    expect(find.text('Kamu sudah memilah 2 sampah hari ini'), findsOneWidget);
  });

  testWidgets('tanpa riwayat hari ini, counter tidak tampil', (tester) async {
    await tallScreen(tester);
    final now = DateTime.utc(2026, 12, 13, 3);
    final repo = InMemoryHistoryRepository([testEntry(id: 'lama', ts: now.subtract(const Duration(days: 3)))]);
    final c = makeContainer(history: repo, now: now);
    addTearDown(c.dispose);

    await tester.pumpWidget(host(c));
    await tester.pumpAndSettle();

    expect(find.textContaining('Kamu sudah memilah'), findsNothing);
  });

  testWidgets('counter bertambah setelah hasil dicatat', (tester) async {
    await tallScreen(tester);
    final c = makeContainer(api: FakeApiClient(onClassifyText: (_) async => testResult(WasteCategory.organik)));
    addTearDown(c.dispose);
    await tester.pumpWidget(host(c));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kamu sudah memilah'), findsNothing);

    await c.read(appControllerProvider.notifier).classifyText('kulit pisang');
    c.read(appControllerProvider.notifier).reset();
    await tester.pumpAndSettle();

    expect(find.text('Kamu sudah memilah 1 sampah hari ini'), findsOneWidget);
  });
}
