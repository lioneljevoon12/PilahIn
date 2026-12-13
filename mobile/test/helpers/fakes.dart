import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/history_entry.dart';
import 'package:pilahin/models/prepared_image.dart';
import 'package:pilahin/services/api_client.dart';
import 'package:pilahin/services/history_repository.dart';
import 'package:pilahin/services/image_service.dart';
import 'package:pilahin/state/history_provider.dart';
import 'package:pilahin/state/providers.dart';

final PreparedImage testImage = PreparedImage(
  base64: 'QUJD',
  mimeType: 'image/jpeg',
  previewBytes: Uint8List.fromList([1, 2, 3]),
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
  })  : onClassify = onClassify ?? (() async => testResult(WasteCategory.organik)),
        onClassifyText = onClassifyText ?? ((_) async => testResult(WasteCategory.organik)),
        super(dio: Dio(), isOnline: () async => true);

  final Future<ClassificationResult> Function() onClassify;
  final Future<ClassificationResult> Function(String text) onClassifyText;
  int classifyCalls = 0;
  final List<String> textCalls = [];

  @override
  Future<ClassificationResult> classify(PreparedImage image) {
    classifyCalls++;
    return onClassify();
  }

  @override
  Future<ClassificationResult> classifyText(String text) {
    textCalls.add(text);
    return onClassifyText(text);
  }
}

/// Override standar untuk tes: layanan palsu, penyimpanan di memori, dan jam tetap.
List<Override> makeOverrides({
  FakeImageService? images,
  FakeApiClient? api,
  InMemoryHistoryRepository? history,
  DateTime? now,
}) {
  final fixedNow = now ?? DateTime.utc(2026, 12, 13, 3);
  return [
    imageServiceProvider.overrideWithValue(images ?? FakeImageService(() async => testImage)),
    apiClientProvider.overrideWithValue(api ?? FakeApiClient()),
    historyRepositoryProvider.overrideWithValue(history ?? InMemoryHistoryRepository()),
    clockProvider.overrideWithValue(() => fixedNow),
  ];
}

/// Container dengan semua dependensi diganti dan jam tetap.
ProviderContainer makeContainer({
  FakeImageService? images,
  FakeApiClient? api,
  InMemoryHistoryRepository? history,
  DateTime? now,
}) {
  return ProviderContainer(
    overrides: makeOverrides(images: images, api: api, history: history, now: now),
  );
}
