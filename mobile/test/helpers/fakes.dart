import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pilahin/core/errors.dart';
import 'package:pilahin/models/audit_result.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/follow_up.dart';
import 'package:pilahin/models/material_price.dart';
import 'package:pilahin/models/history_entry.dart';
import 'package:pilahin/models/prepared_image.dart';
import 'package:pilahin/services/api_client.dart';
import 'package:pilahin/services/history_repository.dart';
import 'package:pilahin/services/image_service.dart';
import 'package:pilahin/services/price_service.dart';
import 'package:pilahin/state/history_provider.dart';
import 'package:pilahin/state/price_providers.dart';
import 'package:pilahin/state/providers.dart';

/// PNG 1x1 yang valid, supaya `Image.memory` tidak gagal mendekode di tes widget.
final Uint8List tinyPng = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44,
  0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F,
  0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8,
  0xFF, 0xFF, 0x3F, 0x00, 0x05, 0xFE, 0x02, 0xFE, 0xA7, 0x35, 0x81, 0x84, 0x00, 0x00, 0x00,
  0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

final PreparedImage testImage = PreparedImage(
  base64: 'QUJD',
  mimeType: 'image/jpeg',
  previewBytes: tinyPng,
);

ClassificationResult testResult(
  WasteCategory category, {
  String name = 'Benda',
  WasteMaterial material = WasteMaterial.none,
}) =>
    ClassificationResult(
      itemName: name,
      category: category,
      confidence: ConfidenceLevel.tinggi,
      disposalSteps: const ['Langkah'],
      recycleTips: const [],
      impactFact: 'Fakta',
      material: material,
    );

/// Hasil audit untuk tes: kulit pisang (organik), botol PET (anorganik), baterai (B3).
AuditResult testAudit({
  DeclaredBin? bin,
  List<AuditItem>? items,
  String summary = 'Sisa makanan, botol, dan baterai.',
}) =>
    AuditResult(
      declaredBin: bin,
      summary: summary,
      items: items ??
          const [
            AuditItem(itemName: 'Kulit pisang', category: WasteCategory.organik),
            AuditItem(
              itemName: 'Botol plastik',
              category: WasteCategory.anorganik,
              material: WasteMaterial.pet,
              note: 'Masih ada tutupnya.',
            ),
            AuditItem(
              itemName: 'Baterai bekas',
              category: WasteCategory.b3,
              note: 'Jangan dibuang ke tong biasa.',
            ),
          ],
    );

/// Fixture harga untuk tes. Angkanya HANYA untuk tes, bukan data harga.
MaterialPrice testPrice(
  WasteMaterial material, {
  double min = 2000,
  double max = 4000,
  double? weight = 20,
  DateTime? updatedAt,
  List<PriceSource> sources = const [],
  PriceOrigin origin = PriceOrigin.grounding,
}) =>
    MaterialPrice(
      material: material,
      minPerKg: min,
      maxPerKg: max,
      weightGPerItem: weight,
      updatedAt: updatedAt,
      sources: sources,
      origin: origin,
    );

const List<CityOption> testCities = [CityOption(id: 'surabaya', name: 'Surabaya')];

PriceTable testPriceTable({
  String city = 'surabaya',
  List<CityOption> cities = testCities,
  Map<WasteMaterial, MaterialPrice> prices = const {},
}) =>
    PriceTable(city: city, cities: cities, prices: prices);

/// Layanan harga palsu: mengembalikan [table] (atau melempar [error]) dan mencatat kota yang diminta.
class FakePriceService extends PriceService {
  FakePriceService({PriceTable? table, this.error, this.onFetch}) : table = table ?? testPriceTable(), super(Dio());

  PriceTable table;
  Object? error;
  Future<PriceTable> Function(String city)? onFetch;
  final List<String> requested = [];

  @override
  Future<PriceTable> fetch(String city) async {
    requested.add(city);
    if (onFetch != null) return onFetch!(city);
    if (error != null) throw error!;
    return table;
  }
}

/// Hasil sementara yang memuat pertanyaan lanjutan.
ClassificationResult testQuestionResult({
  WasteCategory category = WasteCategory.anorganik,
  ConfidenceLevel confidence = ConfidenceLevel.sedang,
  String name = 'Botol plastik',
  String question = 'Botolnya masih ada isinya?',
  List<String> options = const ['Masih ada isi', 'Sudah kosong'],
}) =>
    ClassificationResult(
      itemName: name,
      category: category,
      confidence: confidence,
      disposalSteps: const ['Langkah sementara'],
      recycleTips: const [],
      impactFact: 'Fakta',
      followUp: FollowUp(question: question, options: options),
    );

/// Entri riwayat untuk tes. [ts] dalam UTC.
HistoryEntry testEntry({
  String? id,
  DateTime? ts,
  String name = 'Botol plastik',
  WasteCategory category = WasteCategory.anorganik,
  WasteMaterial material = WasteMaterial.none,
  HistorySource source = HistorySource.photo,
}) =>
    HistoryEntry(
      id: id ?? 'id-${name.hashCode}-${ts?.millisecondsSinceEpoch ?? 0}',
      timestamp: (ts ?? DateTime.utc(2026, 12, 13, 3)).toUtc(),
      itemName: name,
      category: category,
      material: material,
      source: source,
    );

/// Penyimpanan di memori dengan kegagalan yang bisa diatur.
class InMemoryHistoryRepository implements HistoryRepository {
  InMemoryHistoryRepository([List<HistoryEntry> initial = const []]) : stored = [...initial];

  List<HistoryEntry> stored;
  int saveCalls = 0;
  int clearCalls = 0;
  bool failLoad = false;
  bool failSave = false;
  bool failClear = false;

  @override
  Future<List<HistoryEntry>> load() async {
    if (failLoad) throw StateError('load gagal');
    return List.of(stored);
  }

  @override
  Future<void> save(List<HistoryEntry> entries) async {
    saveCalls++;
    if (failSave) throw StateError('save gagal');
    stored = List.of(entries);
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    if (failClear) throw StateError('clear gagal');
    stored = [];
  }
}

class FakeImageService extends ImageService {
  FakeImageService(this.onPick);

  final Future<PreparedImage?> Function() onPick;
  int pickCalls = 0;

  @override
  Future<PreparedImage?> pickAndPrepare(
    ImageSource source, {
    void Function()? onPicked,
  }) async {
    pickCalls++;
    final result = await onPick();
    if (result != null) onPicked?.call();
    return result;
  }
}

class FakeApiClient extends ApiClient {
  FakeApiClient({
    Future<ClassificationResult> Function()? onClassify,
    Future<ClassificationResult> Function(String text)? onClassifyText,
    Future<AuditResult> Function(DeclaredBin? bin)? onAudit,
  })  : onClassify = onClassify ?? (() async => testResult(WasteCategory.organik)),
        onClassifyText = onClassifyText ?? ((_) async => testResult(WasteCategory.organik)),
        onAudit = onAudit ?? ((bin) async => testAudit(bin: bin)),
        super(dio: Dio(), isOnline: () async => true);

  final Future<ClassificationResult> Function() onClassify;
  final Future<ClassificationResult> Function(String text) onClassifyText;
  final Future<AuditResult> Function(DeclaredBin? bin) onAudit;
  int classifyCalls = 0;

  /// Jenis kantong yang dikirim pada tiap panggilan audit.
  final List<DeclaredBin?> auditBins = [];
  final List<String> textCalls = [];

  /// Klarifikasi yang dikirim pada tiap panggilan foto (null untuk putaran pertama).
  final List<Clarification?> clarifications = [];

  @override
  Future<ClassificationResult> classify(PreparedImage image, {Clarification? clarification}) {
    classifyCalls++;
    clarifications.add(clarification);
    return onClassify();
  }

  @override
  Future<AuditResult> audit(PreparedImage image, {DeclaredBin? declaredBin}) {
    auditBins.add(declaredBin);
    return onAudit(declaredBin);
  }

  @override
  Future<ClassificationResult> classifyText(String text) {
    textCalls.add(text);
    return onClassifyText(text);
  }
}

/// API palsu yang menjawab berurutan sesuai [steps]; panggilan berlebih dianggap kesalahan tes.
FakeApiClient sequenced(List<Future<ClassificationResult> Function()> steps) {
  var i = 0;
  return FakeApiClient(onClassify: () {
    if (i >= steps.length) throw StateError('Panggilan API ke-${i + 1} tidak diharapkan');
    return steps[i++]();
  });
}

Future<ClassificationResult> Function() returns(ClassificationResult r) => () async => r;
Future<ClassificationResult> Function() fails(ErrorKind kind) =>
    () async => throw ClassifyException(kind, 'Gagal', 'Pesan');

/// Hasil final tanpa pertanyaan (anorganik, PET).
ClassificationResult finalResult({String name = 'Botol plastik PET'}) =>
    testResult(WasteCategory.anorganik, name: name, material: WasteMaterial.pet);

/// Override standar untuk tes: layanan palsu, penyimpanan di memori, dan jam tetap.
List<Override> makeOverrides({
  FakeImageService? images,
  FakeApiClient? api,
  InMemoryHistoryRepository? history,
  DateTime? now,
  FakePriceService? prices,
}) {
  final fixedNow = now ?? DateTime.utc(2026, 12, 13, 3);
  return [
    imageServiceProvider.overrideWithValue(images ?? FakeImageService(() async => testImage)),
    apiClientProvider.overrideWithValue(api ?? FakeApiClient()),
    historyRepositoryProvider.overrideWithValue(history ?? InMemoryHistoryRepository()),
    clockProvider.overrideWithValue(() => fixedNow),
    priceServiceProvider.overrideWithValue(prices ?? FakePriceService()),
  ];
}

/// Container dengan semua dependensi diganti dan jam tetap.
ProviderContainer makeContainer({
  FakeImageService? images,
  FakeApiClient? api,
  InMemoryHistoryRepository? history,
  DateTime? now,
  FakePriceService? prices,
}) {
  return ProviderContainer(
    overrides: makeOverrides(images: images, api: api, history: history, now: now, prices: prices),
  );
}
