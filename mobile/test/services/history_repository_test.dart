import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/services/history_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

const repo = LocalHistoryRepository();

Future<String?> storedRaw() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString(LocalHistoryRepository.storageKey);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('kunci penyimpanan sesuai PRD', () {
    expect(LocalHistoryRepository.storageKey, 'pilahin.history.v1');
  });

  test('belum ada data → daftar kosong', () async {
    expect(await repo.load(), isEmpty);
  });

  test('simpan lalu muat menghasilkan entri yang sama', () async {
    final entries = [
      testEntry(id: 'b', ts: DateTime.utc(2026, 12, 13, 5), name: 'Kulit pisang', category: WasteCategory.organik),
      testEntry(id: 'a', ts: DateTime.utc(2026, 12, 12, 5), name: 'Botol PET', material: WasteMaterial.pet),
    ];
    await repo.save(entries);
    final loaded = await repo.load();
    expect(loaded.map((e) => e.id), ['b', 'a']);
    expect(loaded.first.itemName, 'Kulit pisang');
    expect(loaded.first.category, WasteCategory.organik);
    expect(loaded.last.material, WasteMaterial.pet);
  });

  test('muat selalu mengurutkan terbaru dulu, walau tersimpan acak', () async {
    await repo.save([
      testEntry(id: 'lama', ts: DateTime.utc(2026, 1, 1)),
      testEntry(id: 'baru', ts: DateTime.utc(2026, 12, 1)),
      testEntry(id: 'tengah', ts: DateTime.utc(2026, 6, 1)),
    ]);
    expect((await repo.load()).map((e) => e.id), ['baru', 'tengah', 'lama']);
  });

  test('yang tersimpan hanya teks: tanpa foto atau base64', () async {
    await repo.save([testEntry(id: 'a')]);
    final raw = (await storedRaw())!;
    expect(raw.toLowerCase(), isNot(contains('base64')));
    expect(raw.toLowerCase(), isNot(contains('image')));
    expect(raw.toLowerCase(), isNot(contains('preview')));
    final decoded = jsonDecode(raw) as List;
    expect((decoded.single as Map).keys.toSet(), {'id', 'ts', 'item_name', 'category', 'material', 'source'});
  });

  test('JSON rusak → daftar kosong, tidak melempar', () async {
    SharedPreferences.setMockInitialValues({LocalHistoryRepository.storageKey: '{bukan json ['});
    expect(await repo.load(), isEmpty);
  });

  test('JSON valid tetapi bukan list → daftar kosong', () async {
    SharedPreferences.setMockInitialValues({LocalHistoryRepository.storageKey: '{"a":1}'});
    expect(await repo.load(), isEmpty);
  });

  test('string kosong → daftar kosong', () async {
    SharedPreferences.setMockInitialValues({LocalHistoryRepository.storageKey: ''});
    expect(await repo.load(), isEmpty);
  });

  test('entri rusak dibuang, yang baik tetap dimuat', () async {
    final good = testEntry(id: 'baik').toJson();
    SharedPreferences.setMockInitialValues({
      LocalHistoryRepository.storageKey: jsonEncode([
        good,
        {'id': 'rusak'},
        'bukan objek',
        null,
        {...good, 'id': 'tidak-yakin', 'category': 'tidak_yakin'},
      ]),
    });
    final loaded = await repo.load();
    expect(loaded.map((e) => e.id), ['baik']);
  });

  test('hapus mengosongkan penyimpanan dan menghapus kuncinya', () async {
    await repo.save([testEntry(id: 'a'), testEntry(id: 'b')]);
    expect(await storedRaw(), isNotNull);
    await repo.clear();
    expect(await storedRaw(), isNull);
    expect(await repo.load(), isEmpty);
  });

  test('menyimpan daftar kosong menghasilkan load kosong', () async {
    await repo.save(const []);
    expect(await repo.load(), isEmpty);
  });

  test('data tersimpan antar instance (simulasi app ditutup lalu dibuka)', () async {
    await const LocalHistoryRepository().save([testEntry(id: 'tahan-lama')]);
    final fresh = await const LocalHistoryRepository().load();
    expect(fresh.single.id, 'tahan-lama');
  });
}
