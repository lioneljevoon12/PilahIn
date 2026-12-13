import 'package:flutter/material.dart';

import '../models/enums.dart';

/// Tampilan satu kategori sampah. Nilainya mengikuti `CATEGORY_META` di versi web.
class CategoryMeta {
  const CategoryMeta({
    required this.label,
    required this.examples,
    required this.badge,
    required this.soft,
    required this.border,
    required this.accent,
    required this.icon,
  });

  final String label;
  final (String, String) examples;

  /// Warna utama (lencana, lingkaran langkah).
  final Color badge;

  /// Latar lembut dan garis tepi.
  final Color soft;
  final Color border;

  /// Warna teks/ikon aksen.
  final Color accent;
  final IconData icon;

  /// Contoh untuk kartu panduan, mis. "Kulit buah, sisa makanan".
  String get exampleLine => '${examples.$1}, ${examples.$2.toLowerCase()}';
}

const Map<WasteCategory, CategoryMeta> categoryMeta = {
  WasteCategory.organik: CategoryMeta(
    label: 'Organik',
    examples: ('Kulit buah', 'Sisa makanan'),
    badge: Color(0xFF22C55E),
    soft: Color(0xFFF0FDF4),
    border: Color(0xFFBBF7D0),
    accent: Color(0xFF15803D),
    icon: Icons.eco_rounded,
  ),
  WasteCategory.anorganik: CategoryMeta(
    label: 'Anorganik',
    examples: ('Botol plastik', 'Kaleng & kertas'),
    badge: Color(0xFF3B82F6),
    soft: Color(0xFFEFF6FF),
    border: Color(0xFFBFDBFE),
    accent: Color(0xFF1D4ED8),
    icon: Icons.recycling_rounded,
  ),
  WasteCategory.b3: CategoryMeta(
    label: 'Sampah B3',
    examples: ('Baterai bekas', 'Lampu & obat'),
    badge: Color(0xFFF97316),
    soft: Color(0xFFFFF7ED),
    border: Color(0xFFFED7AA),
    accent: Color(0xFFC2410C),
    icon: Icons.warning_amber_rounded,
  ),
  WasteCategory.residu: CategoryMeta(
    label: 'Residu',
    examples: ('Puntung rokok', 'Popok & tisu'),
    badge: Color(0xFF78716C),
    soft: Color(0xFFF5F5F4),
    border: Color(0xFFD6D3D1),
    accent: Color(0xFF44403C),
    icon: Icons.delete_outline_rounded,
  ),
  WasteCategory.tidakYakin: CategoryMeta(
    label: 'Tidak Yakin',
    examples: ('Foto buram', 'Bukan sampah'),
    badge: Color(0xFF6B7280),
    soft: Color(0xFFF3F4F6),
    border: Color(0xFFD1D5DB),
    accent: Color(0xFF374151),
    icon: Icons.help_outline_rounded,
  ),
};

/// Empat kategori yang ditampilkan di panduan beranda.
const List<WasteCategory> homeGuideCategories = [
  WasteCategory.organik,
  WasteCategory.anorganik,
  WasteCategory.b3,
  WasteCategory.residu,
];

class ConfidenceStyle {
  const ConfidenceStyle(this.label, this.dot, this.background, this.foreground);

  final String label;
  final Color dot;
  final Color background;
  final Color foreground;
}

const Map<ConfidenceLevel, ConfidenceStyle> confidenceStyles = {
  ConfidenceLevel.tinggi: ConfidenceStyle(
    'Keyakinan Tinggi',
    Color(0xFF16A34A),
    Color(0xFFDCFCE7),
    Color(0xFF14532D),
  ),
  ConfidenceLevel.sedang: ConfidenceStyle(
    'Keyakinan Sedang',
    Color(0xFFD97706),
    Color(0xFFFEF3C7),
    Color(0xFF92400E),
  ),
  ConfidenceLevel.rendah: ConfidenceStyle(
    'Keyakinan Rendah',
    Color(0xFF6B7280),
    Color(0xFFF3F4F6),
    Color(0xFF374151),
  ),
};
