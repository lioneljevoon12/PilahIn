import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/material_price.dart';
import '../services/price_service.dart';
import 'providers.dart';
import 'sync_controller.dart';

/// Kota bawaan jika belum ada pilihan tersimpan.
const String defaultCityId = 'surabaya';

/// Kunci penyimpanan pilihan kota.
const String cityStorageKey = 'pilahin.city.v1';

final priceServiceProvider = Provider<PriceService>((ref) => PriceService(ref.watch(dioProvider)));

/// Kota yang dipilih pengguna. Dimuat dari penyimpanan lokal setelah app berjalan.
class CityNotifier extends Notifier<String> {
  @override
  String build() {
    _load();
    return defaultCityId;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(cityStorageKey);
      if (saved != null && saved.isNotEmpty && saved != state) state = saved;
    } catch (e) {
      debugPrint('[PilahIn] Gagal membaca pilihan kota: $e');
    }
  }

  /// Memilih kota dan menyimpannya. Bila masuk dengan Google, pilihan ikut dikirim ke cloud.
  Future<void> select(String cityId) async {
    if (cityId.isEmpty || cityId == state) return;
    await _store(cityId);
    try {
      unawaited(ref.read(syncControllerProvider.notifier).onCityChanged(cityId));
    } catch (e) {
      debugPrint('[PilahIn] Sinkron kota dilewati: ${e.runtimeType}');
    }
  }

  /// Memakai kota dari cloud. Hanya lokal: tidak dikirim balik.
  Future<void> adoptRemote(String cityId) async {
    if (cityId.isEmpty || cityId == state) return;
    await _store(cityId);
  }

  /// Mengembalikan ke kota bawaan dan menghapus pilihan tersimpan (setelah akun dihapus).
  Future<void> resetLocal() async {
    state = defaultCityId;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(cityStorageKey);
    } catch (e) {
      debugPrint('[PilahIn] Gagal mereset pilihan kota: $e');
    }
  }

  Future<void> _store(String cityId) async {
    state = cityId;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(cityStorageKey, cityId);
    } catch (e) {
      debugPrint('[PilahIn] Gagal menyimpan pilihan kota: $e');
    }
  }
}

final cityProvider = NotifierProvider<CityNotifier, String>(CityNotifier.new);

/// Tabel harga untuk kota terpilih, diambil sekali dan di-cache selama app berjalan.
///
/// Kegagalan (offline, server mati) menjadi error: pemakai menganggapnya "tidak ada harga",
/// dan [AppController] memuat ulang saat klasifikasi berikutnya. Jika kota tersimpan tidak
/// lagi dikenal server, tabel kota bawaan yang dipakai dan pilihan kota diperbarui.
final pricesProvider = FutureProvider<PriceTable>((ref) async {
  final city = ref.watch(cityProvider);
  final service = ref.watch(priceServiceProvider);

  try {
    return await service.fetch(city);
  } on UnknownCityException catch (e) {
    final fallbackId = e.cities.isNotEmpty ? e.cities.first.id : defaultCityId;
    if (fallbackId == city) rethrow;
    // Perbarui pilihan setelah build selesai, lalu pakai tabel kota pengganti.
    Future.microtask(() => ref.read(cityProvider.notifier).select(fallbackId));
    return service.fetch(fallbackId);
  }
});
