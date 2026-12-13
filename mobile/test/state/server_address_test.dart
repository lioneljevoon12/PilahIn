import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilahin/core/config.dart';
import 'package:pilahin/core/server_address.dart';
import 'package:pilahin/state/providers.dart';
import 'package:pilahin/state/server_address_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProviderContainer make({String? initial}) {
  final c = ProviderContainer(
    overrides: [initialServerAddressProvider.overrideWithValue(initial)],
  );
  addTearDown(c.dispose);
  return c;
}

Future<String?> stored() async => (await SharedPreferences.getInstance()).getString(serverAddressKey);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('bawaan: tanpa pilihan, memakai alamat bawaan build', () {
    final c = make();
    expect(c.read(serverAddressProvider), isNull);
    expect(c.read(effectiveApiBaseUrlProvider), AppConfig.apiBaseUrl);
    expect(c.read(dioProvider).options.baseUrl, AppConfig.apiBaseUrl);
  });

  test('alamat tersimpan saat dibuka dipakai sejak permintaan pertama', () {
    final c = make(initial: 'http://192.168.1.3:8082');
    expect(c.read(effectiveApiBaseUrlProvider), 'http://192.168.1.3:8082');
    expect(c.read(dioProvider).options.baseUrl, 'http://192.168.1.3:8082');
  });

  test('menyimpan: dinormalkan, disimpan, dan Dio berpindah tujuan', () async {
    final c = make();
    final before = c.read(dioProvider);
    expect(await c.read(serverAddressProvider.notifier).save(' 192.168.1.3:8082/ '), isTrue);

    expect(c.read(serverAddressProvider), 'http://192.168.1.3:8082');
    expect(await stored(), 'http://192.168.1.3:8082');
    final after = c.read(dioProvider);
    expect(after.options.baseUrl, 'http://192.168.1.3:8082');
    expect(identical(before, after), isFalse, reason: 'klien API dibangun ulang dengan alamat baru');
  });

  test('klien API dan layanan harga ikut berpindah alamat', () async {
    final c = make();
    c.read(apiClientProvider);
    await c.read(serverAddressProvider.notifier).save('10.0.0.5:9000');
    expect(c.read(dioProvider).options.baseUrl, 'http://10.0.0.5:9000');
  });

  test('alamat tidak valid ditolak tanpa mengubah apa pun', () async {
    final c = make(initial: 'http://192.168.1.3:8082');
    for (final bad in ['', 'ftp://x', 'http://x/api', 'dua kata', 'http://x:99999']) {
      expect(await c.read(serverAddressProvider.notifier).save(bad), isFalse, reason: bad);
    }
    expect(c.read(serverAddressProvider), 'http://192.168.1.3:8082');
    expect(await stored(), isNull, reason: 'tidak ada yang tertulis');
  });

  test('menyimpan alamat yang sama dengan bawaan build menghapus pilihan', () async {
    final c = make(initial: 'http://192.168.1.3:8082');
    await c.read(serverAddressProvider.notifier).save(AppConfig.apiBaseUrl);
    expect(c.read(serverAddressProvider), isNull);
    expect(await stored(), isNull);
  });

  test('reset kembali ke bawaan dan menghapus penyimpanan', () async {
    final c = make();
    await c.read(serverAddressProvider.notifier).save('192.168.1.3:8082');
    expect(await stored(), isNotNull);

    await c.read(serverAddressProvider.notifier).reset();

    expect(c.read(serverAddressProvider), isNull);
    expect(await stored(), isNull);
    expect(c.read(dioProvider).options.baseUrl, AppConfig.apiBaseUrl);
  });

  group('loadSavedServerAddress', () {
    test('tidak ada: null', () async {
      expect(await loadSavedServerAddress(), isNull);
    });

    test('ada dan valid: dikembalikan', () async {
      SharedPreferences.setMockInitialValues({serverAddressKey: 'http://192.168.1.3:8082'});
      expect(await loadSavedServerAddress(), 'http://192.168.1.3:8082');
    });

    test('rusak: diabaikan (memakai bawaan), tidak melempar', () async {
      SharedPreferences.setMockInitialValues({serverAddressKey: 'http://x/api/../../etc'});
      expect(await loadSavedServerAddress(), isNull);
      SharedPreferences.setMockInitialValues({serverAddressKey: 'ftp://aneh'});
      expect(await loadSavedServerAddress(), isNull);
    });
  });
}
