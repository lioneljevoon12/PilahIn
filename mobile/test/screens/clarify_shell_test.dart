import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pilahin/core/theme.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/screens/app_shell.dart';
import 'package:pilahin/state/app_state.dart';
import 'package:pilahin/state/providers.dart';
import 'package:pilahin/state/tab_state.dart';

import '../helpers/fakes.dart';

Widget app(ProviderContainer c) => UncontrolledProviderScope(
      container: c,
      child: MaterialApp(theme: buildTheme(useGoogleFonts: false), home: const AppShell()),
    );

Future<void> screenSize(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1500, 6000); // 500 x 2000 dp
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
}

Future<ProviderContainer> start(
  WidgetTester tester,
  FakeApiClient api, {
  InMemoryHistoryRepository? history,
}) async {
  await screenSize(tester);
  final c = makeContainer(api: api, history: history);
  addTearDown(c.dispose);
  await tester.pumpWidget(app(c));
  await tester.pumpAndSettle();
  return c;
}

/// Memotret foto lalu menunggu sampai layar berikutnya tampil.
Future<void> takePhoto(WidgetTester tester, ProviderContainer c) async {
  await c.read(appControllerProvider.notifier).pickImage(ImageSource.camera);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hasil dengan pertanyaan menampilkan layar klarifikasi, bukan hasil', (tester) async {
    final c = await start(tester, sequenced([returns(testQuestionResult())]));
    await takePhoto(tester, c);

    expect(find.text('Botolnya masih ada isinya?'), findsOneWidget);
    expect(find.text('Masih ada isi'), findsOneWidget);
    expect(find.text('Cara Membuang'), findsNothing, reason: 'hasil final belum tampil');
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('menjawab → memuat → hasil final tanpa pertanyaan', (tester) async {
    final api = sequenced([returns(testQuestionResult()), returns(finalResult())]);
    final c = await start(tester, api);
    await takePhoto(tester, c);

    await tester.tap(find.text('Sudah kosong'));
    await tester.pumpAndSettle();

    expect(find.text('Cara Membuang'), findsOneWidget);
    expect(find.text('Botol plastik PET'), findsOneWidget);
    expect(find.text('Botolnya masih ada isinya?'), findsNothing);
    expect(api.clarifications.last?.answer, 'Sudah kosong');
  });

  testWidgets('Lewati → hasil sementara tampil sebagai hasil tanpa error', (tester) async {
    final api = sequenced([returns(testQuestionResult(name: 'Botol sementara'))]);
    final c = await start(tester, api);
    await takePhoto(tester, c);

    await tester.tap(find.text('Lewati, tampilkan hasil sementara'));
    await tester.pumpAndSettle();

    expect(find.text('Botol sementara'), findsOneWidget);
    expect(find.text('Cara Membuang'), findsOneWidget);
    expect(find.text('Gagal'), findsNothing);
    expect(api.classifyCalls, 1);
  });

  testWidgets('hasil baru masuk Riwayat setelah final, bukan saat pertanyaan', (tester) async {
    final repo = InMemoryHistoryRepository();
    final api = sequenced([returns(testQuestionResult()), returns(finalResult(name: 'Botol final'))]);
    final c = await start(tester, api, history: repo);
    await takePhoto(tester, c);

    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada riwayat'), findsOneWidget, reason: 'belum ada yang dicatat');

    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    expect(find.text('Botolnya masih ada isinya?'), findsOneWidget, reason: 'pertanyaan tetap menunggu');

    await tester.tap(find.text('Masih ada isi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();

    expect(find.text('Botol final'), findsOneWidget);
    expect(repo.stored, hasLength(1));
  });

  testWidgets('tombol kembali sistem dari layar klarifikasi → beranda', (tester) async {
    final c = await start(tester, sequenced([returns(testQuestionResult())]));
    await takePhoto(tester, c);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Bingung buang sampah ke mana?'), findsOneWidget);
    expect(find.text('Botolnya masih ada isinya?'), findsNothing);
    expect(c.read(tabProvider), AppTab.beranda);
  });

  testWidgets('jawaban gagal → error dengan jalan keluar "Lihat hasil sementara"', (tester) async {
    final api = sequenced([returns(testQuestionResult(name: 'Botol sementara')), fails(ErrorKind.serverError)]);
    final c = await start(tester, api);
    await takePhoto(tester, c);

    await tester.tap(find.text('Sudah kosong'));
    await tester.pumpAndSettle();

    expect(find.text('Gagal'), findsOneWidget);
    expect(find.text('Lihat hasil sementara'), findsOneWidget);

    await tester.tap(find.text('Lihat hasil sementara'));
    await tester.pumpAndSettle();

    expect(find.text('Botol sementara'), findsOneWidget);
    expect(find.text('Cara Membuang'), findsOneWidget);
  });

  testWidgets('kegagalan putaran pertama tidak menampilkan "Lihat hasil sementara"', (tester) async {
    final c = await start(tester, sequenced([fails(ErrorKind.serverError)]));
    await takePhoto(tester, c);

    expect(find.text('Gagal'), findsOneWidget);
    expect(find.text('Lihat hasil sementara'), findsNothing);
  });

  testWidgets('selama memuat jawaban, ketukan pada pilihan tidak mengirim ganda', (tester) async {
    final gate = Completer<ClassificationResult>();
    final api = sequenced([returns(testQuestionResult()), () => gate.future]);
    final c = await start(tester, api);
    await takePhoto(tester, c);

    await tester.tap(find.text('Masih ada isi'));
    await tester.pump();
    expect(c.read(appControllerProvider).view, AppView.loading);

    // Selama transisi, layar lama masih sempat terlihat. Mengetuk pilihan yang tersisa
    // (ketukan ganda) dan memanggil controller langsung harus sama-sama diabaikan.
    await tester.tap(find.text('Sudah kosong'), warnIfMissed: false);
    await tester.pump();
    await c.read(appControllerProvider.notifier).answerClarification('Sudah kosong');

    gate.complete(finalResult());
    await tester.pumpAndSettle();

    expect(api.classifyCalls, 2);
    expect(api.clarifications.last?.answer, 'Masih ada isi');
    expect(c.read(appControllerProvider).view, AppView.result);
  });

  testWidgets('foto berikutnya setelah klarifikasi selesai berjalan normal', (tester) async {
    final api = sequenced([
      returns(testQuestionResult()),
      returns(finalResult()),
      returns(finalResult(name: 'Kaleng')),
    ]);
    final c = await start(tester, api);
    await takePhoto(tester, c);
    await tester.tap(find.text('Sudah kosong'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilah Sampah Lain'));
    await tester.pumpAndSettle();

    await takePhoto(tester, c);

    expect(find.text('Kaleng'), findsOneWidget);
    expect(api.clarifications, hasLength(3));
    expect(api.clarifications.last, isNull, reason: 'foto baru mulai dari putaran pertama');
  });
}
