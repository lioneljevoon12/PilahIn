import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/value_estimate.dart';
import 'package:pilahin/models/enums.dart';

import '../helpers/fakes.dart';

// Semua angka di berkas tes ini adalah FIXTURE uji, bukan data harga.

void main() {
  group('formatRupiah', () {
    test('pemisah ribuan titik dan awalan Rp', () {
      expect(formatRupiah(74), 'Rp 74');
      expect(formatRupiah(999), 'Rp 999');
      expect(formatRupiah(1000), 'Rp 1.000');
      expect(formatRupiah(12345), 'Rp 12.345');
      expect(formatRupiah(100000), 'Rp 100.000');
      expect(formatRupiah(1234567), 'Rp 1.234.567');
    });

    test('dibulatkan ke Rupiah terdekat', () {
      expect(formatRupiah(74.4), 'Rp 74');
      expect(formatRupiah(74.6), 'Rp 75');
      expect(formatRupiah(1999.6), 'Rp 2.000');
    });

    test('nilai positif yang sangat kecil tidak tampil sebagai Rp 0', () {
      expect(formatRupiah(0.4), '< Rp 1');
      expect(formatRupiah(0.01), '< Rp 1');
    });

    test('nol, negatif, NaN, dan tak hingga menjadi Rp 0', () {
      for (final v in [0.0, -5.0, double.nan, double.infinity, double.negativeInfinity]) {
        expect(formatRupiah(v), 'Rp 0', reason: '$v');
      }
    });
  });

  group('formatRupiahRange', () {
    test('rentang dengan pemisah ribuan', () {
      expect(formatRupiahRange(1500, 3700), 'Rp 1.500–3.700');
      expect(formatRupiahRange(900, 1200), 'Rp 900–1.200');
      expect(formatRupiahRange(10000, 15000), 'Rp 10.000–15.000');
    });

    test('min sama dengan max (setelah dibulatkan) tampil sebagai satu angka', () {
      expect(formatRupiahRange(2000, 2000), 'Rp 2.000');
      expect(formatRupiahRange(1999.6, 2000.4), 'Rp 2.000');
    });
  });

  group('rumus per bahan', () {
    test('harga tengah adalah rata-rata min dan max', () {
      expect(midPricePerKg(testPrice(WasteMaterial.pet, min: 2000, max: 4000)), 3000);
      expect(midPricePerKg(testPrice(WasteMaterial.pet, min: 3000, max: 3000)), 3000);
    });

    test('benda per kg = 1000 / berat, dibulatkan, minimal 1', () {
      expect(itemsPerKg(testPrice(WasteMaterial.pet, weight: 20)), 50);
      expect(itemsPerKg(testPrice(WasteMaterial.pet, weight: 600)), 2);
      expect(itemsPerKg(testPrice(WasteMaterial.pet, weight: 33)), 30);
      expect(itemsPerKg(testPrice(WasteMaterial.pet, weight: 3000)), 1, reason: 'tidak boleh 0');
    });

    test('tanpa berat tidak ada jumlah benda dan nilai per benda', () {
      final p = testPrice(WasteMaterial.pet, weight: null);
      expect(itemsPerKg(p), isNull);
      expect(valuePerItem(p), isNull);
    });

    test('nilai per benda = harga tengah × berat / 1000', () {
      expect(valuePerItem(testPrice(WasteMaterial.pet, min: 2000, max: 4000, weight: 20)), 60);
      expect(valuePerItem(testPrice(WasteMaterial.pet, min: 3000, max: 3000, weight: 500)), 1500);
    });
  });

  group('computeSavings', () {
    final prices = {
      WasteMaterial.pet: testPrice(WasteMaterial.pet, min: 2000, max: 4000, weight: 20), // 60 per benda
      WasteMaterial.kardus: testPrice(WasteMaterial.kardus, min: 500, max: 1500, weight: null), // tanpa berat
    };

    test('riwayat kosong → nol', () {
      final s = computeSavings(const [], prices);
      expect(s.totalRupiah, 0);
      expect(s.countedItems, 0);
      expect(s.skippedItems, 0);
    });

    test('menjumlahkan benda yang punya harga dan berat', () {
      final s = computeSavings([
        testEntry(id: 'a', material: WasteMaterial.pet),
        testEntry(id: 'b', material: WasteMaterial.pet),
      ], prices);
      expect(s.totalRupiah, 120);
      expect(s.countedItems, 2);
      expect(s.skippedItems, 0);
    });

    test('bahan tanpa berat atau tanpa harga dihitung "belum dihitung", bukan nol', () {
      final s = computeSavings([
        testEntry(id: 'a', material: WasteMaterial.pet),
        testEntry(id: 'b', material: WasteMaterial.kardus), // harga ada, berat tidak
        testEntry(id: 'c', material: WasteMaterial.kaca), // harga tidak ada
      ], prices);
      expect(s.totalRupiah, 60);
      expect(s.countedItems, 1);
      expect(s.skippedItems, 2);
    });

    test('benda tanpa bahan (organik, B3, residu) diabaikan sepenuhnya', () {
      final s = computeSavings([
        testEntry(id: 'a', material: WasteMaterial.none, category: WasteCategory.organik),
        testEntry(id: 'b', material: WasteMaterial.none, category: WasteCategory.b3),
        testEntry(id: 'c', material: WasteMaterial.pet),
      ], prices);
      expect(s.countedItems, 1);
      expect(s.skippedItems, 0, reason: 'organik/B3 memang tidak bernilai jual, bukan "belum dihitung"');
    });

    test('tabel harga kosong → semua benda bermaterial dilewati, total 0', () {
      final s = computeSavings([testEntry(id: 'a', material: WasteMaterial.pet)], const {});
      expect(s.totalRupiah, 0);
      expect(s.countedItems, 0);
      expect(s.skippedItems, 1);
    });

    test('total sama dengan jumlah nilai per benda, apa pun urutan dan banyaknya', () {
      final entries = [
        for (var i = 0; i < 25; i++) testEntry(id: 'p$i', material: WasteMaterial.pet),
      ];
      final s = computeSavings(entries, prices);
      expect(s.totalRupiah, 25 * valuePerItem(prices[WasteMaterial.pet]!)!);
      expect(s.countedItems, 25);
    });

    test('berubah mengikuti harga yang diberikan', () {
      final entries = [testEntry(material: WasteMaterial.pet)];
      final cheap = computeSavings(entries, {WasteMaterial.pet: testPrice(WasteMaterial.pet, min: 1000, max: 1000, weight: 20)});
      final pricey = computeSavings(entries, {WasteMaterial.pet: testPrice(WasteMaterial.pet, min: 3000, max: 3000, weight: 20)});
      expect(pricey.totalRupiah, greaterThan(cheap.totalRupiah));
      expect(cheap.totalRupiah, 20);
      expect(pricey.totalRupiah, 60);
    });
  });
}
