/// Ukuran gambar dalam piksel.
class PixelSize {
  const PixelSize(this.width, this.height);

  final int width;
  final int height;

  int get longestSide => width > height ? width : height;

  @override
  bool operator ==(Object other) =>
      other is PixelSize && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => 'PixelSize($width x $height)';
}

/// Mengecilkan ukuran sehingga sisi terpanjang tidak melebihi [maxSide],
/// dengan menjaga rasio. Gambar yang sudah cukup kecil tidak diperbesar.
PixelSize computeTargetSize(int width, int height, int maxSide) {
  if (width <= 0 || height <= 0 || maxSide <= 0) {
    throw ArgumentError('Ukuran gambar dan batas harus positif.');
  }
  final longest = width > height ? width : height;
  if (longest <= maxSide) return PixelSize(width, height);

  final scale = maxSide / longest;
  final scaledWidth = (width * scale).round();
  final scaledHeight = (height * scale).round();
  return PixelSize(
    scaledWidth < 1 ? 1 : scaledWidth,
    scaledHeight < 1 ? 1 : scaledHeight,
  );
}
