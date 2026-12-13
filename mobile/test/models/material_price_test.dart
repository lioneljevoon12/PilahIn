import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/material_price.dart';

// Semua angka di berkas tes ini adalah FIXTURE uji, bukan data harga.

Map<String, Object?> entry({Object? min = 2000, Object? max = 4000, Object? weight = 20, Object? sources}) => {
      'min': min,
      'max': max,
      'unit': 'kg',
      'weight_g_per_item': weight,
      'updated_at': '2026-12-10T03:00:00.000Z',
      'sources': sources ?? [{'title': 'Berita', 'url': 'https://berita.test/a'}],
      'origin': 'grounding',
    };

void main() {
  group('PriceSource.tryParse', () {
    test('sumber valid', () {
      final s = PriceSource.tryParse({'title': ' Berita  Harga ', 'url': 'https://a.test/x'})!;
      expect(s.title, 'Berita Harga');
      expect(s.url, 'https://a.test/x');
    });

    test('hanya http dan https', () {
      for (final bad in ['javascript:alert(1)', 'ftp://a.test/x', 'file:///etc/passwd', 'intent://x', 'a.test/x', '', 'bukan url']) {
        expect(PriceSource.tryParse({'title': 'x', 'url': bad}), isNull, reason: bad);
      }
      expect(PriceSource.tryParse({'title': 'x', 'url': 'http://a.test/'}), isNotNull);
    });

    test('judul kosong memakai nama host', () {
      expect(PriceSource.tryParse({'title': '  ', 'url': 'https://detik.test/b'})!.title, 'detik.test');
      expect(PriceSource.tryParse({'url': 'https://detik.test/b'})!.title, 'detik.test');
    });

    test('bukan objek atau tanpa url menjadi null', () {
      for (final bad in <Object?>[null, 'x', 5, <Object?>[], {'title': 'x'}, {'url': 5}]) {
        expect(PriceSource.tryParse(bad), isNull);
      }
    });
  });

  group('MaterialPrice.tryParse', () {
    test('entri valid', () {
      final p = MaterialPrice.tryParse(WasteMaterial.pet, entry())!;
      expect(p.material, WasteMaterial.pet);
      expect(p.minPerKg, 2000);
      expect(p.maxPerKg, 4000);
      expect(p.weightGPerItem, 20);
      expect(p.updatedAt, DateTime.utc(2026, 12, 10, 3));
      expect(p.sources.single.url, 'https://berita.test/a');
      expect(p.origin, PriceOrigin.grounding);
    });

    test('angka bulat maupun desimal diterima', () {
      expect(MaterialPrice.tryParse(WasteMaterial.pet, entry(min: 2000, max: 4000.5))!.maxPerKg, 4000.5);
    });

    test('min/max bukan angka, nol, negatif, atau tak hingga ditolak', () {
      for (final bad in <Object?>[null, '2000', 0, -5, double.nan, double.infinity, <Object?>[], {}]) {
        expect(MaterialPrice.tryParse(WasteMaterial.pet, entry(min: bad)), isNull, reason: 'min=$bad');
        expect(MaterialPrice.tryParse(WasteMaterial.pet, entry(max: bad)), isNull, reason: 'max=$bad');
      }
    });

    test('min lebih besar dari max ditolak; min sama dengan max diterima', () {
      expect(MaterialPrice.tryParse(WasteMaterial.pet, entry(min: 5000, max: 4000)), isNull);
      expect(MaterialPrice.tryParse(WasteMaterial.pet, entry(min: 4000, max: 4000)), isNotNull);
    });

    test('berat opsional: null, nol, negatif, atau bukan angka menjadi null tanpa menggagalkan harga', () {
      for (final bad in <Object?>[null, 0, -1, '20', double.nan]) {
        final p = MaterialPrice.tryParse(WasteMaterial.pet, entry(weight: bad))!;
        expect(p.weightGPerItem, isNull, reason: '$bad');
        expect(p.minPerKg, 2000);
      }
    });

    test('bahan none tidak pernah punya harga', () {
      expect(MaterialPrice.tryParse(WasteMaterial.none, entry()), isNull);
    });

    test('bukan objek menjadi null', () {
      for (final bad in <Object?>[null, 'x', 5, <Object?>[]]) {
        expect(MaterialPrice.tryParse(WasteMaterial.pet, bad), isNull);
      }
    });

    test('sumber rusak dibuang, yang valid tetap ada', () {
      final p = MaterialPrice.tryParse(
        WasteMaterial.pet,
        entry(sources: [
          {'title': 'ok', 'url': 'https://a.test/'},
          {'title': 'bahaya', 'url': 'javascript:1'},
          'teks',
        ]),
      )!;
      expect(p.sources.map((s) => s.url), ['https://a.test/']);
    });

    test('tanggal rusak atau hilang menjadi null', () {
      final bad = entry()..['updated_at'] = 'kemarin';
      expect(MaterialPrice.tryParse(WasteMaterial.pet, bad)!.updatedAt, isNull);
      final missing = entry()..remove('updated_at');
      expect(MaterialPrice.tryParse(WasteMaterial.pet, missing)!.updatedAt, isNull);
    });

    test('asal tak dikenal diperlakukan sebagai manual (label lebih hati-hati)', () {
      final e = entry()..['origin'] = 'sesuatu';
      expect(MaterialPrice.tryParse(WasteMaterial.pet, e)!.origin, PriceOrigin.manual);
      final none = entry()..remove('origin');
      expect(MaterialPrice.tryParse(WasteMaterial.pet, none)!.origin, PriceOrigin.manual);
    });
  });

  group('PriceTable.parse', () {
    test('respons lengkap', () {
      final t = PriceTable.parse({
        'city': 'surabaya',
        'cities': [{'id': 'surabaya', 'name': 'Surabaya'}],
        'prices': {'pet': entry(), 'kardus': entry(min: 500, max: 900)},
      });
      expect(t.city, 'surabaya');
      expect(t.cityName, 'Surabaya');
      expect(t.cities.single.id, 'surabaya');
      expect(t.prices.keys.toSet(), {WasteMaterial.pet, WasteMaterial.kardus});
      expect(t.hasPrices, isTrue);
      expect(t.priceFor(WasteMaterial.pet)!.minPerKg, 2000);
    });

    test('prices kosong → tidak ada harga', () {
      final t = PriceTable.parse({'city': 'surabaya', 'cities': [], 'prices': {}});
      expect(t.hasPrices, isFalse);
      expect(t.priceFor(WasteMaterial.pet), isNull);
    });

    test('entri rusak dan bahan tak dikenal dibuang, yang baik tetap ada', () {
      final t = PriceTable.parse({
        'prices': {
          'pet': entry(),
          'kardus': entry(min: 9000, max: 100), // min > max
          'titanium': entry(), // bahan tak dikenal
          'none': entry(), // bahan tanpa harga
          'kaca': 'bukan objek',
        },
      });
      expect(t.prices.keys.toList(), [WasteMaterial.pet]);
    });

    test('bukan objek atau bentuk rusak tidak melempar', () {
      for (final bad in <Object?>[null, 'x', 5, <Object?>[], {'prices': 'x'}, {'prices': []}, {'cities': 'x'}, {'prices': {5: entry()}}]) {
        expect(() => PriceTable.parse(bad), returnsNormally);
        expect(PriceTable.parse(bad).hasPrices, isFalse);
      }
    });

    test('kota rusak dibuang', () {
      final t = PriceTable.parse({
        'cities': [{'id': 'a', 'name': 'A'}, {'id': '', 'name': 'x'}, {'id': 'b'}, 'teks', null],
      });
      expect(t.cities.map((c) => c.id), ['a']);
    });

    test('cityName memakai id jika daftar kota tidak memuatnya', () {
      expect(PriceTable.parse({'city': 'x', 'cities': []}).cityName, 'x');
    });

    test('priceFor(none) selalu null, bahkan jika tabel dibangun langsung dengan kunci none', () {
      final t = PriceTable(
        city: 'surabaya',
        cities: const [],
        prices: {
          WasteMaterial.none: MaterialPrice(material: WasteMaterial.none, minPerKg: 1, maxPerKg: 2),
          WasteMaterial.pet: MaterialPrice(material: WasteMaterial.pet, minPerKg: 1, maxPerKg: 2),
        },
      );
      expect(t.priceFor(WasteMaterial.none), isNull);
      expect(t.priceFor(WasteMaterial.pet), isNotNull);
    });

    test('priceFor(none) selalu null', () {
      final t = PriceTable.parse({'prices': {'pet': entry()}});
      expect(t.priceFor(WasteMaterial.none), isNull);
    });

    test('tabel kosong bawaan', () {
      const t = PriceTable.empty();
      expect(t.hasPrices, isFalse);
      expect(t.cities, isEmpty);
    });
  });
}
