import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pilahin/models/enums.dart';
import 'package:pilahin/models/material_price.dart';
import 'package:pilahin/services/price_service.dart';
import 'package:pilahin/state/price_providers.dart';
import 'package:pilahin/state/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fakes.dart';

// Semua angka di berkas tes ini adalah FIXTURE uji, bukan data harga.

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('cityProvider', () {
    test('bawaan Surabaya', () {
      final c = makeContainer();
      addTearDown(c.dispose);
      expect(c.read(cityProvider), defaultCityId);
      expect(defaultCityId, 'surabaya');
    });

    test('kunci penyimpanan sesuai PRD', () {
      expect(cityStorageKey, 'pilahin.city.v1');
    });

    test('memuat pilihan yang tersimpan', () async {
      SharedPreferences.setMockInitialValues({cityStorageKey: 'bandung'});
      final c = makeContainer();
      addTearDown(c.dispose);

      expect(c.read(cityProvider), defaultCityId, reason: 'nilai awal sebelum penyimpanan terbaca');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.read(cityProvider), 'bandung');
    });

    test('select menyimpan dan memperbarui', () async {
      final c = makeContainer();
      addTearDown(c.dispose);
      await c.read(cityProvider.notifier).select('bandung');

      expect(c.read(cityProvider), 'bandung');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(cityStorageKey), 'bandung');
    });

    test('select kota yang sama atau kosong tidak melakukan apa pun', () async {
      final c = makeContainer();
      addTearDown(c.dispose);
      await c.read(cityProvider.notifier).select(defaultCityId);
      await c.read(cityProvider.notifier).select('');

      expect(c.read(cityProvider), defaultCityId);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(cityStorageKey), isNull);
    });
  });

  group('pricesProvider', () {
    test('mengambil harga untuk kota terpilih', () async {
      final service = FakePriceService(
        table: testPriceTable(prices: {WasteMaterial.pet: testPrice(WasteMaterial.pet)}),
      );
      final c = makeContainer(prices: service);
      addTearDown(c.dispose);

      final table = await c.read(pricesProvider.future);

      expect(service.requested, ['surabaya']);
      expect(table.priceFor(WasteMaterial.pet), isNotNull);
    });

    test('di-cache: pembacaan berikutnya tidak mengambil ulang', () async {
      final service = FakePriceService();
      final c = makeContainer(prices: service);
      addTearDown(c.dispose);
      c.listen(pricesProvider, (_, _) {});

      await c.read(pricesProvider.future);
      await c.read(pricesProvider.future);
      await c.read(pricesProvider.future);

      expect(service.requested, hasLength(1));
    });

    test('mengganti kota mengambil ulang untuk kota baru', () async {
      final service = FakePriceService(
        onFetch: (city) async => testPriceTable(
          city: city,
          cities: const [CityOption(id: 'surabaya', name: 'Surabaya'), CityOption(id: 'bandung', name: 'Bandung')],
        ),
      );
      final c = makeContainer(prices: service);
      addTearDown(c.dispose);
      c.listen(pricesProvider, (_, _) {});
      await c.read(pricesProvider.future);

      await c.read(cityProvider.notifier).select('bandung');
      final table = await c.read(pricesProvider.future);

      expect(service.requested, ['surabaya', 'bandung']);
      expect(table.city, 'bandung');
    });

    test('kegagalan menjadi error, dan valueOrNull null (kartu disembunyikan)', () async {
      final service = FakePriceService(error: Exception('offline'));
      final c = makeContainer(prices: service);
      addTearDown(c.dispose);
      c.listen(pricesProvider, (_, _) {});

      await expectLater(c.read(pricesProvider.future), throwsA(isA<Exception>()));
      expect(c.read(pricesProvider).valueOrNull, isNull);
      expect(c.read(pricesProvider), isA<AsyncError<PriceTable>>());
    });

    test('kota tersimpan tidak dikenal server → memakai kota yang tersedia dan memperbarui pilihan', () async {
      final service = FakePriceService(
        onFetch: (city) async {
          if (city == 'atlantis') throw const UnknownCityException([CityOption(id: 'surabaya', name: 'Surabaya')]);
          return testPriceTable(city: city);
        },
      );
      final c = makeContainer(prices: service);
      addTearDown(c.dispose);
      c.listen(pricesProvider, (_, _) {});
      await c.read(cityProvider.notifier).select('atlantis');

      final table = await c.read(pricesProvider.future);
      await settle();
      await settle();

      expect(table.city, 'surabaya');
      expect(c.read(cityProvider), 'surabaya');
      expect(service.requested, containsAllInOrder(['atlantis', 'surabaya']));
    });

    test('kota tidak dikenal tanpa kota pengganti yang berbeda → error, tidak berputar tanpa henti', () async {
      final service = FakePriceService(onFetch: (_) async => throw const UnknownCityException([]));
      final c = makeContainer(prices: service);
      addTearDown(c.dispose);
      c.listen(pricesProvider, (_, _) {});

      await expectLater(c.read(pricesProvider.future), throwsA(isA<UnknownCityException>()));
      await settle();
      expect(service.requested.length, lessThanOrEqualTo(2));
    });
  });

  group('memuat ulang harga yang gagal', () {
    test('klasifikasi berikutnya memuat ulang harga yang sebelumnya gagal', () async {
      final service = FakePriceService(error: Exception('offline'));
      final c = makeContainer(prices: service);
      addTearDown(c.dispose);
      c.listen(pricesProvider, (_, _) {});
      await expectLater(c.read(pricesProvider.future), throwsA(isA<Exception>()));
      expect(service.requested, hasLength(1));

      // Jaringan pulih; klasifikasi berikutnya memicu pemuatan ulang.
      service.error = null;
      service.table = testPriceTable(prices: {WasteMaterial.pet: testPrice(WasteMaterial.pet)});
      await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);

      final table = await c.read(pricesProvider.future);
      expect(table.priceFor(WasteMaterial.pet), isNotNull);
      expect(service.requested, hasLength(2));
    });

    test('harga yang sudah berhasil tidak dimuat ulang saat klasifikasi', () async {
      final service = FakePriceService();
      final c = makeContainer(prices: service);
      addTearDown(c.dispose);
      c.listen(pricesProvider, (_, _) {});
      await c.read(pricesProvider.future);

      await c.read(appControllerProvider.notifier).pickImage(ImageSource.gallery);
      await c.read(pricesProvider.future);

      expect(service.requested, hasLength(1));
    });
  });
}
