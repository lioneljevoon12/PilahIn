import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/history_stats.dart';
import 'package:pilahin/core/sharing.dart';
import 'package:pilahin/core/value_estimate.dart';
import 'package:pilahin/models/classification_result.dart';
import 'package:pilahin/models/enums.dart';

ClassificationResult result({
  WasteCategory category = WasteCategory.anorganik,
  String name = 'Botol plastik PET',
  List<String> steps = const ['Kosongkan isi botol.', 'Bilas dan pipihkan.'],
}) =>
    ClassificationResult(
      itemName: name,
      category: category,
      confidence: ConfidenceLevel.tinggi,
      disposalSteps: steps,
      recycleTips: const [],
      impactFact: 'Fakta.',
    );

HistoryStats stats({int total = 12, int today = 3, int streak = 4, int longest = 9}) => HistoryStats(
      total: total,
      today: today,
      byCategory: const {},
      currentStreak: streak,
      longestStreak: longest,
    );

void main() {
  group('nearbySearchFor', () {
    test('anorganik: bank sampah', () {
      final n = nearbySearchFor(WasteCategory.anorganik)!;
      expect(n.label, 'Cari bank sampah terdekat');
      expect(n.query, 'bank sampah');
    });

    test('B3: titik pengumpulan limbah B3 dan e-waste', () {
      final n = nearbySearchFor(WasteCategory.b3)!;
      expect(n.label, 'Cari titik pengumpulan B3 terdekat');
      expect(n.query, 'dropbox e-waste pengumpulan limbah B3');
    });

    test('organik, residu, dan tidak_yakin tidak punya tujuan', () {
      expect(nearbySearchFor(WasteCategory.organik), isNull);
      expect(nearbySearchFor(WasteCategory.residu), isNull);
      expect(nearbySearchFor(WasteCategory.tidakYakin), isNull);
    });

    test('URL: pencarian Google Maps https, kata kunci ter-encode, tanpa parameter lokasi', () {
      final uri = nearbySearchFor(WasteCategory.b3)!.uri;
      expect(uri.scheme, 'https');
      expect(uri.host, 'www.google.com');
      expect(uri.path, '/maps/search/');
      expect(uri.queryParameters, {'api': '1', 'query': 'dropbox e-waste pengumpulan limbah B3'});
      expect(uri.toString().contains(' '), isFalse, reason: 'spasi harus ter-encode');
      expect(uri.toString(), startsWith('https://www.google.com/maps/search/?api=1&query='));
    });

    test('URL tidak memuat koordinat atau data pengguna', () {
      for (final c in [WasteCategory.anorganik, WasteCategory.b3]) {
        final uri = nearbySearchFor(c)!.uri;
        expect(uri.queryParameters.keys.toSet(), {'api', 'query'});
        expect(uri.toString().toLowerCase(), isNot(contains('lat')));
        expect(uri.toString().toLowerCase(), isNot(contains('@')));
      }
    });
  });

  group('resultShareText', () {
    test('memuat nama benda, kategori, langkah pertama, dan penanda app', () {
      final t = resultShareText(result());
      expect(t, contains('Aku baru memilah: Botol plastik PET'));
      expect(t, contains('Kategori: Anorganik'));
      expect(t, contains('Cara membuang: Kosongkan isi botol.'));
      expect(t, endsWith('Dipilah dengan PilahIn'));
    });

    test('hanya langkah pertama (ringkas), bukan semua', () {
      expect(resultShareText(result()), isNot(contains('Bilas dan pipihkan.')));
    });

    test('tanpa langkah: baris cara membuang dilewati', () {
      final t = resultShareText(result(steps: const []));
      expect(t, isNot(contains('Cara membuang')));
      expect(t, contains('Kategori: Anorganik'));
    });

    test('memakai label kategori yang benar untuk B3', () {
      expect(resultShareText(result(category: WasteCategory.b3, name: 'Baterai')), contains('Kategori: Sampah B3'));
    });

    test('tanpa foto atau data biner', () {
      final t = resultShareText(result());
      expect(t.toLowerCase(), isNot(contains('base64')));
      expect(t.toLowerCase(), isNot(contains('http')));
    });
  });

  group('historyShareText', () {
    test('memuat total, hari ini, dan streak', () {
      final t = historyShareText(stats());
      expect(t, contains('Total 12 sampah dipilah, 3 hari ini.'));
      expect(t, contains('Streak 4 hari (terpanjang 9 hari).'));
      expect(t, endsWith('Dipilah dengan PilahIn'));
    });

    test('tabungan hanya disertakan bila ada benda yang bisa dihitung', () {
      expect(historyShareText(stats()), isNot(contains('tabungan')));
      expect(historyShareText(stats(), savings: Savings.empty), isNot(contains('tabungan')));

      const savings = Savings(totalRupiah: 12500, countedItems: 3, skippedItems: 0);
      final t = historyShareText(stats(), savings: savings);
      expect(t, contains('Perkiraan nilai tabungan sampah: ≈ ${formatRupiah(12500)}.'));
      expect(t, contains('Rp 12.500'));
    });

    test('tabungan selalu diberi kata "perkiraan"', () {
      const savings = Savings(totalRupiah: 100, countedItems: 1, skippedItems: 0);
      expect(historyShareText(stats(), savings: savings), contains('Perkiraan'));
    });
  });
}
