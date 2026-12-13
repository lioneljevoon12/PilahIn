import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/category_meta.dart';
import '../core/jakarta_time.dart';
import '../core/value_estimate.dart';
import '../core/theme.dart';
import '../models/classification_result.dart';
import '../models/enums.dart';
import '../models/material_price.dart';
import '../models/packaging_info.dart';
import '../models/upcycle_idea.dart';
import '../core/sharing.dart';
import '../widgets/common.dart';

class ResultScreen extends StatelessWidget {
  const ResultScreen({
    super.key,
    required this.result,
    required this.previewBytes,
    required this.onSortAnother,
    this.price,
    this.cityName,
    this.onOpenUrl,
    this.onFindNearby,
    this.onShare,
  });

  final ClassificationResult result;
  final Uint8List? previewBytes;
  final VoidCallback onSortAnother;

  /// Perkiraan harga bahan ini. `null` (belum ada data) menyembunyikan kartu nilai.
  final MaterialPrice? price;

  /// Nama kota untuk keterangan harga.
  final String? cityName;

  /// Dipanggil saat tautan sumber diketuk.
  final ValueChanged<String>? onOpenUrl;

  /// Membuka pencarian titik terdekat di Maps. Tombolnya hanya tampil untuk kategori yang punya
  /// tujuan (anorganik: bank sampah, B3: titik pengumpulan), dan bila callback ini diberikan.
  final VoidCallback? onFindNearby;

  /// Membagikan ringkasan hasil (teks saja). `null` menyembunyikan tombolnya.
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    final meta = categoryMeta[result.category]!;
    final confidence = confidenceStyles[result.confidence]!;
    final isB3 = result.category == WasteCategory.b3;
    final preview = previewBytes;
    final nearby = nearbySearchFor(result.category);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isB3) ...[const _B3Warning(), const SizedBox(height: 16)],

        // Kartu hasil utama
        InfoCard(
          borderColor: meta.border,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (preview != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceMuted,
                      border: Border.all(color: AppColors.border),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Image.memory(
                      preview,
                      fit: BoxFit.cover,
                      semanticLabel: 'Foto ${result.itemName}',
                    ),
                  ),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CategoryBadge(category: result.category),
                    const SizedBox(height: 8),
                    Semantics(
                      header: true,
                      child: Text(
                        result.itemName,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _ConfidencePill(style: confidence),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Info kemasan (hanya jika ada isinya)
        if (result.packaging != null) ...[
          _PackagingCard(info: result.packaging!),
          const SizedBox(height: 16),
        ],

        // Cara membuang
        InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 20,
                    color: meta.accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Cara Membuang',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < result.disposalSteps.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _StepRow(
                  number: i + 1,
                  text: result.disposalSteps[i],
                  color: meta.badge,
                ),
              ],
            ],
          ),
        ),

        // Perkiraan nilai (hanya jika bahan ini punya data harga)
        if (price != null) ...[
          const SizedBox(height: 16),
          _PriceCard(price: price!, cityName: cityName, onOpenUrl: onOpenUrl),
        ],

        // Kreasi dari bekas (hanya jika ada ide; server hanya mengirimnya untuk anorganik)
        if (result.upcycleIdeas.isNotEmpty) ...[
          const SizedBox(height: 16),
          _UpcycleCard(ideas: result.upcycleIdeas),
        ],

        // Tips daur ulang (disembunyikan jika kosong)
        if (result.recycleTips.isNotEmpty) ...[
          const SizedBox(height: 16),
          InfoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppColors.tipBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.lightbulb_outline_rounded,
                        size: 16,
                        color: AppColors.tipIcon,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Tips Daur Ulang',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < result.recycleTips.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _BulletRow(text: result.recycleTips[i]),
                ],
              ],
            ),
          ),
        ],

        // Fakta dampak lingkungan
        const SizedBox(height: 16),
        InfoCard(
          color: AppColors.page,
          borderColor: AppColors.mint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: AppColors.brand,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.public_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tahukah Kamu?',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.heading,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                result.impactFact,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.heading,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),
        if (nearby != null && onFindNearby != null) ...[
          SecondaryButton(
            icon: Icons.place_outlined,
            label: nearby.label,
            onPressed: onFindNearby,
            height: 48,
            compact: true,
          ),
          const SizedBox(height: 10),
        ],
        if (onShare != null) ...[
          SecondaryButton(
            icon: Icons.ios_share_rounded,
            label: 'Bagikan',
            onPressed: onShare,
            height: 48,
            compact: true,
          ),
          const SizedBox(height: 10),
        ],
        PrimaryButton(
          icon: Icons.restart_alt_rounded,
          label: 'Pilah Sampah Lain',
          onPressed: onSortAnother,
        ),
      ],
    );
  }
}

class _B3Warning extends StatelessWidget {
  const _B3Warning();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.b3Bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.b3Border, width: 2),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.b3Border,
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
              child: SizedBox(
                width: 36,
                height: 36,
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: Colors.white,
                ),
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Peringatan Limbah B3 (Berbahaya & Beracun)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.b3Text,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Jangan dibuang ke tempat sampah rumah tangga biasa! Simpan terpisah di wadah aman, jauhkan dari anak-anak, dan bawa ke titik pengumpulan limbah B3 atau dropbox e-waste terdekat.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.b3Text,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfidencePill extends StatelessWidget {
  const _ConfidencePill({required this.style});

  final ConfidenceStyle style;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: style.dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              style.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: style.foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.number,
    required this.text,
    required this.color,
  });

  final int number;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Text(
            '$number',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textStrong,
                height: 1.5,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BulletRow extends StatelessWidget {
  const _BulletRow({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.brand,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.textStrong,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}

class _CardHeader extends StatelessWidget {
  const _CardHeader({
    required this.icon,
    required this.title,
    required this.iconBackground,
    required this.iconColor,
  });

  final IconData icon;
  final String title;
  final Color iconBackground;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: iconBackground,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: iconColor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Kode daur ulang yang terbaca dari label, penanda kemasan multilayer, dan catatan model.
class _PackagingCard extends StatelessWidget {
  const _PackagingCard({required this.info});

  final PackagingInfo info;

  @override
  Widget build(BuildContext context) {
    final resinCode = info.resinCode;

    return InfoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardHeader(
            icon: Icons.inventory_2_outlined,
            title: 'Info Kemasan',
            iconBackground: AppColors.infoBg,
            iconColor: AppColors.infoIcon,
          ),
          if (resinCode != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.page,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.mint),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.recycling_rounded,
                    size: 18,
                    color: AppColors.brand,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Kode daur ulang',
                    style: TextStyle(fontSize: 12, color: AppColors.textBody),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      resinCode,
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.heading,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (info.isMultilayer) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.warnSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.warnBorder),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.layers_outlined,
                    size: 18,
                    color: AppColors.warnText,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Kemasan multilayer: sulit didaur ulang',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.warnText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (info.note.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              info.note,
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textStrong,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Satu atau dua ide kreasi dari barang bekas, masing-masing dengan langkah bernomor.
class _UpcycleCard extends StatelessWidget {
  const _UpcycleCard({required this.ideas});

  final List<UpcycleIdea> ideas;

  @override
  Widget build(BuildContext context) {
    return InfoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardHeader(
            icon: Icons.palette_outlined,
            title: 'Kreasi dari Bekas',
            iconBackground: AppColors.craftBg,
            iconColor: AppColors.craftIcon,
          ),
          for (var i = 0; i < ideas.length; i++) ...[
            const SizedBox(height: 16),
            if (i > 0) ...[
              const Divider(height: 1, color: AppColors.border),
              const SizedBox(height: 16),
            ],
            Text(
              ideas[i].title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 10),
            for (var j = 0; j < ideas[i].steps.length; j++) ...[
              if (j > 0) const SizedBox(height: 10),
              _StepRow(
                number: j + 1,
                text: ideas[i].steps[j],
                color: AppColors.craftIcon,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Perkiraan harga beli bank sampah/pengepul untuk bahan benda ini.
///
/// Selalu diberi label "perkiraan", tanggal pembaruan, dan sumber, karena harga berbeda-beda
/// antar tempat dan waktu. Nilai satu benda ditampilkan apa adanya (biasanya kecil) bersama
/// ukuran "berapa benda per kg", supaya harapan pengguna tetap realistis.
class _PriceCard extends StatelessWidget {
  const _PriceCard({
    required this.price,
    required this.cityName,
    required this.onOpenUrl,
  });

  final MaterialPrice price;
  final String? cityName;
  final ValueChanged<String>? onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final perItem = valuePerItem(price);
    final itemsKg = itemsPerKg(price);
    final updatedAt = price.updatedAt;
    final where = (cityName == null || cityName!.isEmpty)
        ? ''
        : ' di $cityName';

    return InfoCard(
      borderColor: AppColors.mintBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardHeader(
            icon: Icons.payments_outlined,
            title: 'Perkiraan Nilai',
            iconBackground: AppColors.mintBorder,
            iconColor: AppColors.brandDark,
          ),
          const SizedBox(height: 12),
          Semantics(
            label:
                'Perkiraan harga ${formatRupiahRange(price.minPerKg, price.maxPerKg)} per kilogram',
            excludeSemantics: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    formatRupiahRange(price.minPerKg, price.maxPerKg),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppColors.heading,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'per kg',
                  style: TextStyle(fontSize: 14, color: AppColors.textBody),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Harga beli bank sampah atau pengepul$where',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textMuted,
              height: 1.4,
            ),
          ),
          if (itemsKg != null && perItem != null) ...[
            const SizedBox(height: 12),
            Text(
              'Sekitar $itemsKg benda seperti ini = 1 kg. Satu benda ini bernilai sekitar ${formatRupiah(perItem)}.',
              style: const TextStyle(
                fontSize: 14,
                color: AppColors.textStrong,
                height: 1.5,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.warnSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.warnBorder),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppColors.warnText,
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Perkiraan kasar. Harga bisa berbeda di tempatmu.',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.warnText,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            updatedAt != null
                ? 'Diperbarui ${formatJakartaDate(updatedAt)}'
                : (price.origin == PriceOrigin.manual
                      ? 'Perkiraan manual'
                      : 'Tanggal pembaruan tidak diketahui'),
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          if (price.sources.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 0,
              children: [
                for (final source in price.sources.take(3))
                  TextButton.icon(
                    onPressed: onOpenUrl == null
                        ? null
                        : () => onOpenUrl!(source.url),
                    icon: const Icon(Icons.open_in_new_rounded, size: 14),
                    label: Text(
                      source.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.infoIcon,
                      minimumSize: const Size(0, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
