import 'enums.dart';

/// Satu sumber data harga (judul dan tautan https/http).
class PriceSource {
  const PriceSource({required this.title, required this.url});

  final String title;
  final String url;

  /// `null` jika bukan objek atau URL-nya bukan http(s) yang valid.
  static PriceSource? tryParse(Object? data) {
    if (data is! Map) return null;
    final rawUrl = data['url'];
    if (rawUrl is! String) return null;
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !uri.hasAuthority || (uri.scheme != 'https' && uri.scheme != 'http')) return null;

    final rawTitle = data['title'];
    final title = rawTitle is String ? rawTitle.replaceAll(RegExp(r'\s+'), ' ').trim() : '';
    return PriceSource(title: title.isEmpty ? uri.host : title, url: uri.toString());
  }
}

/// Dari mana angka harga berasal. Dipakai untuk label yang jujur di kartu nilai.
enum PriceOrigin {
  /// Dari pencarian bersumber oleh skrip server.
  grounding,

  /// Diisi manual oleh pemilik app.
  manual;

  static PriceOrigin parseOrDefault(Object? raw) =>
      raw == 'grounding' ? PriceOrigin.grounding : PriceOrigin.manual;
}

/// Perkiraan harga beli satu bahan (Rupiah per kg) di satu kota.
///
/// Angkanya selalu datang dari server; tidak ada angka harga di dalam kode app.
class MaterialPrice {
  const MaterialPrice({
    required this.material,
    required this.minPerKg,
    required this.maxPerKg,
    this.weightGPerItem,
    this.updatedAt,
    this.sources = const [],
    this.origin = PriceOrigin.manual,
  });

  final WasteMaterial material;
  final double minPerKg;
  final double maxPerKg;

  /// Berat tipikal satu benda (gram). `null` jika belum ada datanya.
  final double? weightGPerItem;
  final DateTime? updatedAt;
  final List<PriceSource> sources;
  final PriceOrigin origin;

  static double? _positiveNumber(Object? raw) {
    if (raw is! num) return null;
    final value = raw.toDouble();
    return value.isFinite && value > 0 ? value : null;
  }

  /// Mengurai satu entri dari server. `null` jika harganya tidak masuk akal
  /// (bukan angka, nol/negatif, atau min lebih besar dari max).
  static MaterialPrice? tryParse(WasteMaterial material, Object? data) {
    if (material == WasteMaterial.none || data is! Map) return null;

    final min = _positiveNumber(data['min']);
    final max = _positiveNumber(data['max']);
    if (min == null || max == null || min > max) return null;

    final rawDate = data['updated_at'];
    final sources = <PriceSource>[];
    final rawSources = data['sources'];
    if (rawSources is List) {
      for (final item in rawSources) {
        final source = PriceSource.tryParse(item);
        if (source != null) sources.add(source);
      }
    }

    return MaterialPrice(
      material: material,
      minPerKg: min,
      maxPerKg: max,
      weightGPerItem: _positiveNumber(data['weight_g_per_item']),
      updatedAt: rawDate is String ? DateTime.tryParse(rawDate)?.toUtc() : null,
      sources: List.unmodifiable(sources),
      origin: PriceOrigin.parseOrDefault(data['origin']),
    );
  }
}

/// Satu pilihan kota dari server.
class CityOption {
  const CityOption({required this.id, required this.name});

  final String id;
  final String name;

  static CityOption? tryParse(Object? data) {
    if (data is! Map) return null;
    final id = data['id'];
    final name = data['name'];
    if (id is! String || id.isEmpty || name is! String || name.isEmpty) return null;
    return CityOption(id: id, name: name);
  }
}

/// Tabel harga untuk satu kota, seperti dikirim `GET /api/prices`.
class PriceTable {
  const PriceTable({required this.city, required this.cities, required this.prices});

  /// Tabel kosong: tidak ada harga sama sekali, jadi kartu nilai tidak tampil.
  const PriceTable.empty({this.city = '', this.cities = const []}) : prices = const {};

  final String city;
  final List<CityOption> cities;
  final Map<WasteMaterial, MaterialPrice> prices;

  bool get hasPrices => prices.isNotEmpty;

  /// Nama kota untuk ditampilkan; memakai id jika daftar kota tidak memuatnya.
  String get cityName {
    for (final option in cities) {
      if (option.id == city) return option.name;
    }
    return city;
  }

  MaterialPrice? priceFor(WasteMaterial material) =>
      material == WasteMaterial.none ? null : prices[material];

  /// Mengurai respons server dengan toleran: entri rusak dibuang, bukan menggagalkan semuanya.
  static PriceTable parse(Object? data) {
    if (data is! Map) return const PriceTable.empty();

    final cities = <CityOption>[];
    final rawCities = data['cities'];
    if (rawCities is List) {
      for (final item in rawCities) {
        final option = CityOption.tryParse(item);
        if (option != null) cities.add(option);
      }
    }

    final prices = <WasteMaterial, MaterialPrice>{};
    final rawPrices = data['prices'];
    if (rawPrices is Map) {
      for (final entry in rawPrices.entries) {
        final key = entry.key;
        if (key is! String) continue;
        final material = WasteMaterial.parseOrDefault(key);
        if (material == WasteMaterial.none) continue;
        final price = MaterialPrice.tryParse(material, entry.value);
        if (price != null) prices[material] = price;
      }
    }

    final rawCity = data['city'];
    return PriceTable(
      city: rawCity is String ? rawCity : '',
      cities: List.unmodifiable(cities),
      prices: Map.unmodifiable(prices),
    );
  }
}
