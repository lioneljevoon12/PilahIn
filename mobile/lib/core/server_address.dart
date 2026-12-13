/// Kunci penyimpanan alamat server yang diatur pengguna (hanya untuk build non-rilis).
const String serverAddressKey = 'pilahin.server.v1';

/// Menormalkan alamat server yang diketik pengguna menjadi `skema://host[:port]`.
///
/// - Tanpa skema, `http://` ditambahkan (mis. `192.168.1.3:8082`).
/// - Hanya `http` dan `https`; host wajib ada.
/// - Path (selain `/`), query, fragmen, dan info pengguna ditolak: alamat ini adalah akar server,
///   endpoint ditambahkan oleh app.
/// - Garis miring di akhir dibuang.
///
/// Mengembalikan `null` bila tidak valid.
String? normalizeServerAddress(String raw) {
  var text = raw.trim();
  if (text.isEmpty || text.contains(RegExp(r'\s'))) return null;
  if (!text.contains('://')) text = 'http://$text';

  final Uri uri;
  try {
    uri = Uri.parse(text);
  } on FormatException {
    return null;
  }

  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  if (uri.host.isEmpty) return null;
  if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) return null;
  if (uri.path.isNotEmpty && uri.path != '/') return null;
  if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return null;

  final port = uri.hasPort ? ':${uri.port}' : '';
  return '${uri.scheme}://${uri.host}$port';
}
