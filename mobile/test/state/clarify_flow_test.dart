import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/follow_up.dart';
import 'package:pilahin/models/history_entry.dart';
import 'package:pilahin/state/app_state.dart';
import 'package:pilahin/state/history_provider.dart';
import 'package:pilahin/state/providers.dart';

import '../helpers/fakes.dart';

void main() {
  group('putaran pertama', () {
    test('hasil dengan pertanyaan → layar klarifikasi, belum dicatat ke riwayat', () async {
      final repo = InMemoryHistoryRepository();
      final api = sequenced([returns(testQuestionResult())]);
      final c = makeContainer(api: api, history: repo);
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.clarify);
      expect(s.image, isNotNull, reason: 'foto dipertahankan untuk dikirim ulang');
      expect(s.provisional?.followUp?.question, 'Botolnya masih ada isinya?');
      expect(s.result, isNull, reason: 'belum ada hasil final');
      expect(repo.stored, isEmpty, reason: 'hasil sementara tidak dicatat');
      expect(api.classifyCalls, 1);
      expect(api.clarifications, [null]);
    });

    test('hasil tanpa pertanyaan langsung final dan dicatat', () async {
      final repo = InMemoryHistoryRepository();
      final c = makeContainer(api: sequenced([returns(finalResult())]), history: repo);
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.result);
      expect(s.provisional, isNull);
      expect(repo.stored, hasLength(1));
    });
  });

  group('menjawab', () {
    test('jawaban dikirim bersama pertanyaan dan gambar yang sama → hasil final dicatat sekali', () async {
      final repo = InMemoryHistoryRepository();
      final api = sequenced([returns(testQuestionResult()), returns(finalResult())]);
      final c = makeContainer(api: api, history: repo);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      await controller.pickImage(ImageSource.gallery);
      await controller.answerClarification('Sudah kosong');

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.result);
      expect(s.result?.itemName, 'Botol plastik PET', reason: 'hasil final, bukan sementara');
      expect(s.result?.followUp, isNull);
      expect(api.classifyCalls, 2);
      expect(api.clarifications[0], isNull);
      expect(api.clarifications[1]?.question, 'Botolnya masih ada isinya?');
      expect(api.clarifications[1]?.answer, 'Sudah kosong');

      expect(repo.stored, hasLength(1), reason: 'hanya hasil final yang dicatat');
      expect(repo.stored.single.itemName, 'Botol plastik PET');
      expect(repo.stored.single.source, HistorySource.photo);
    });

    test('selama menunggu jawaban: memuat dengan foto dan hasil sementara tetap ada', () async {
      final gate = Completer<ClassificationResult>();
      final api = sequenced([returns(testQuestionResult()), () => gate.future]);
      final c = makeContainer(api: api);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);
      await controller.pickImage(ImageSource.gallery);

      final pending = controller.answerClarification('Masih ada isi');
      await Future<void>.delayed(Duration.zero);

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.loading);
      expect(s.image, isNotNull);
      expect(s.hasProvisional, isTrue);

      gate.complete(finalResult());
      await pending;
      expect(c.read(appControllerProvider).view, AppView.result);
    });

    test('maksimal satu putaran: hasil kedua yang masih berisi pertanyaan tetap final', () async {
      final api = sequenced([
        returns(testQuestionResult()),
        returns(testQuestionResult(name: 'Botol lagi')), // server/model melanggar aturan
      ]);
      final repo = InMemoryHistoryRepository();
      final c = makeContainer(api: api, history: repo);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      await controller.pickImage(ImageSource.gallery);
      await controller.answerClarification('Sudah kosong');

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.result, reason: 'tidak boleh kembali ke layar klarifikasi');
      expect(s.result?.followUp, isNull);
      expect(s.result?.itemName, 'Botol lagi');
      expect(api.classifyCalls, 2);
      expect(repo.stored, hasLength(1));
    });

    test('jawaban dirapikan dan jawaban kosong diabaikan', () async {
      final api = sequenced([returns(testQuestionResult()), returns(finalResult())]);
      final c = makeContainer(api: api);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);
      await controller.pickImage(ImageSource.gallery);

      await controller.answerClarification('   ');
      expect(c.read(appControllerProvider).view, AppView.clarify, reason: 'jawaban kosong diabaikan');
      expect(api.classifyCalls, 1);

      await controller.answerClarification('  Sudah\n  kosong ');
      expect(api.clarifications.last?.answer, 'Sudah kosong');
    });

    test('ketukan ganda: hanya satu jawaban yang dikirim', () async {
      final gate = Completer<ClassificationResult>();
      final api = sequenced([returns(testQuestionResult()), () => gate.future]);
      final c = makeContainer(api: api);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);
      await controller.pickImage(ImageSource.gallery);

      final first = controller.answerClarification('Masih ada isi');
      await Future<void>.delayed(Duration.zero);
      await controller.answerClarification('Sudah kosong'); // ketukan kedua saat memuat
      await controller.answerClarification('Sudah kosong');

      gate.complete(finalResult());
      await first;
      expect(api.classifyCalls, 2);
      expect(api.clarifications.last?.answer, 'Masih ada isi');
    });

    test('menjawab di luar layar klarifikasi diabaikan', () async {
      final api = sequenced([returns(finalResult())]);
      final c = makeContainer(api: api);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      await controller.answerClarification('Ya'); // beranda
      expect(api.classifyCalls, 0);

      await controller.pickImage(ImageSource.gallery); // hasil final
      await controller.answerClarification('Ya');
      expect(api.classifyCalls, 1);
      expect(c.read(appControllerProvider).view, AppView.result);
    });
  });

  group('melewati', () {
    test('hasil sementara menjadi final, tanpa pertanyaan, dan dicatat sekali', () async {
      final repo = InMemoryHistoryRepository();
      final api = sequenced([returns(testQuestionResult(name: 'Botol sementara'))]);
      final c = makeContainer(api: api, history: repo);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      await controller.pickImage(ImageSource.gallery);
      await controller.showProvisional();

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.result);
      expect(s.result?.itemName, 'Botol sementara');
      expect(s.result?.followUp, isNull);
      expect(s.image, isNotNull);
      expect(api.classifyCalls, 1, reason: 'tidak ada panggilan tambahan');
      expect(repo.stored, hasLength(1));
      expect(repo.stored.single.itemName, 'Botol sementara');
    });

    test('tidak ada error dan tidak ada jalan buntu', () async {
      final c = makeContainer(api: sequenced([returns(testQuestionResult())]));
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);
      await controller.pickImage(ImageSource.gallery);
      await controller.showProvisional();

      expect(c.read(appControllerProvider).error, isNull);
      controller.reset();
      expect(c.read(appControllerProvider).view, AppView.home);
    });

    test('showProvisional tanpa hasil sementara atau di layar lain diabaikan', () async {
      final c = makeContainer(api: sequenced([returns(finalResult())]));
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      await controller.showProvisional();
      expect(c.read(appControllerProvider).view, AppView.home);

      await controller.pickImage(ImageSource.gallery);
      final before = c.read(appControllerProvider).result;
      await controller.showProvisional();
      expect(c.read(appControllerProvider).result, same(before));
    });
  });

  group('kegagalan setelah menjawab', () {
    test('jawaban gagal → error, tetapi hasil sementara dan jawaban dipertahankan', () async {
      final repo = InMemoryHistoryRepository();
      final api = sequenced([returns(testQuestionResult()), fails(ErrorKind.serverError)]);
      final c = makeContainer(api: api, history: repo);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      await controller.pickImage(ImageSource.gallery);
      await controller.answerClarification('Sudah kosong');

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.error);
      expect(s.error?.canRetry, isTrue);
      expect(s.hasProvisional, isTrue, reason: 'agar "Lihat hasil sementara" tersedia');
      expect(s.clarification?.answer, 'Sudah kosong');
      expect(s.image, isNotNull);
      expect(repo.stored, isEmpty);
    });

    test('Coba Lagi mengirim ulang jawaban yang sama dan berhasil', () async {
      final repo = InMemoryHistoryRepository();
      final api = sequenced([
        returns(testQuestionResult()),
        fails(ErrorKind.timeout),
        returns(finalResult()),
      ]);
      final c = makeContainer(api: api, history: repo);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);

      await controller.pickImage(ImageSource.gallery);
      await controller.answerClarification('Sudah kosong');
      await controller.retry();

      expect(c.read(appControllerProvider).view, AppView.result);
      expect(api.clarifications.map((x) => x?.answer), [null, 'Sudah kosong', 'Sudah kosong']);
      expect(repo.stored, hasLength(1));
    });

    test('dari layar error, "Lihat hasil sementara" menampilkan hasil sebagai final', () async {
      final repo = InMemoryHistoryRepository();
      final api = sequenced([returns(testQuestionResult(name: 'Botol sementara')), fails(ErrorKind.serverError)]);
      final c = makeContainer(api: api, history: repo);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);
      await controller.pickImage(ImageSource.gallery);
      await controller.answerClarification('Sudah kosong');
      expect(c.read(appControllerProvider).view, AppView.error);

      await controller.showProvisional();

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.result);
      expect(s.result?.itemName, 'Botol sementara');
      expect(repo.stored, hasLength(1));
    });

    test('kegagalan putaran pertama tidak punya hasil sementara', () async {
      final c = makeContainer(api: sequenced([fails(ErrorKind.serverError)]));
      addTearDown(c.dispose);
      await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.error);
      expect(s.hasProvisional, isFalse);
    });

    test('Coba Lagi setelah kegagalan putaran pertama tidak mengirim klarifikasi', () async {
      final api = sequenced([fails(ErrorKind.serverError), returns(finalResult())]);
      final c = makeContainer(api: api);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);
      await controller.pickImage(ImageSource.gallery);

      await controller.retry();

      expect(api.clarifications, [null, null]);
      expect(c.read(appControllerProvider).view, AppView.result);
    });
  });

  group('membatalkan', () {
    test('reset dari layar klarifikasi → beranda, tanpa riwayat, hasil sementara dibuang', () async {
      final repo = InMemoryHistoryRepository();
      final c = makeContainer(api: sequenced([returns(testQuestionResult())]), history: repo);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);
      await controller.pickImage(ImageSource.gallery);

      controller.reset();

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.home);
      expect(s.provisional, isNull);
      expect(s.image, isNull);
      expect(repo.stored, isEmpty);
    });

    test('setelah dibatalkan, foto berikutnya berjalan normal', () async {
      final api = sequenced([returns(testQuestionResult()), returns(finalResult())]);
      final c = makeContainer(api: api);
      addTearDown(c.dispose);
      final controller = c.read(appControllerProvider.notifier);
      await controller.pickImage(ImageSource.gallery);
      controller.reset();

      await controller.pickImage(ImageSource.gallery);

      expect(c.read(appControllerProvider).view, AppView.result);
    });
  });

  group('jalur teks tidak memakai klarifikasi', () {
    test('walau API mengembalikan pertanyaan, hasil teks langsung final', () async {
      final repo = InMemoryHistoryRepository();
      final api = FakeApiClient(onClassifyText: (_) async => testQuestionResult(name: 'Kardus'));
      final c = makeContainer(api: api, history: repo);
      addTearDown(c.dispose);

      await c.read(appControllerProvider.notifier).classifyText('kardus');

      final s = c.read(appControllerProvider);
      expect(s.view, AppView.result);
      expect(s.result?.followUp, isNull);
      expect(s.provisional, isNull);
      expect(repo.stored.single.source, HistorySource.text);
    });
  });

  test('riwayat dan statistik hanya bertambah satu setelah alur klarifikasi lengkap', () async {
    final c = makeContainer(api: sequenced([returns(testQuestionResult()), returns(finalResult())]));
    addTearDown(c.dispose);
    final controller = c.read(appControllerProvider.notifier);

    await controller.pickImage(ImageSource.gallery);
    expect(c.read(statsProvider).total, 0);
    await controller.answerClarification('Sudah kosong');
    expect(c.read(statsProvider).total, 1);
    expect(c.read(statsProvider).today, 1);
  });

  test('pertanyaan tanpa objek FollowUp lengkap tidak memicu layar klarifikasi', () async {
    // Hasil dibuat langsung tanpa followUp: tidak ada layar klarifikasi.
    final result = ClassificationResult(
      itemName: 'Botol',
      category: WasteCategory.anorganik,
      confidence: ConfidenceLevel.sedang,
      disposalSteps: const ['Bilas'],
      recycleTips: const [],
      impactFact: 'Fakta',
      followUp: null,
    );
    final c = makeContainer(api: sequenced([returns(result)]));
    addTearDown(c.dispose);
    await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);
    expect(c.read(appControllerProvider).view, AppView.result);
    expect(const FollowUp(question: 'q', options: ['a', 'b']).options, hasLength(2));
  });
}
