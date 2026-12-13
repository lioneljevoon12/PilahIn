import 'package:flutter/material.dart';

import '../core/category_meta.dart';
import '../core/theme.dart';
import '../models/enums.dart';

/// Kartu putih bersudut membulat yang dipakai di semua layar.
class InfoCard extends StatelessWidget {
  const InfoCard({
    super.key,
    required this.child,
    this.color = Colors.white,
    this.borderColor = AppColors.border,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final Color color;
  final Color borderColor;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Tombol utama hijau. Tinggi 54 supaya mudah ditekan di HP.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.brand,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// Tombol sekunder dengan garis tepi hijau.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.height = 54,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final double height;

  /// Versi tenang (garis abu-abu) untuk aksi tambahan.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final borderColor = compact ? AppColors.borderStrong : AppColors.brand;
    final foreground = compact ? AppColors.textStrong : AppColors.heading;
    return SizedBox(
      width: double.infinity,
      height: height,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: compact ? 18 : 20, color: compact ? foreground : AppColors.brand),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: foreground,
          backgroundColor: Colors.white,
          side: BorderSide(color: borderColor, width: compact ? 1 : 2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: TextStyle(
            fontSize: compact ? 14 : 16,
            fontWeight: compact ? FontWeight.w600 : FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// Lencana kategori berwarna (ikon + nama).
class CategoryBadge extends StatelessWidget {
  const CategoryBadge({super.key, required this.category});

  final WasteCategory category;

  @override
  Widget build(BuildContext context) {
    final meta = categoryMeta[category]!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: meta.badge,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(meta.icon, size: 16, color: Colors.white),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              meta.label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Logo PilahIn: kotak hijau berisi ikon daur ulang.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.brand,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(color: Color(0x1A000000), blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      child: Icon(Icons.recycling_rounded, color: Colors.white, size: size * 0.6),
    );
  }
}
