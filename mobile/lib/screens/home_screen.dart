import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/category_meta.dart';
import '../core/theme.dart';
import '../models/enums.dart';
import '../state/providers.dart';
import '../widgets/common.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sortedCount = ref.watch(appControllerProvider.select((s) => s.sortedCount));
    final controller = ref.read(appControllerProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InfoCard(
          borderColor: AppColors.mintBorder,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const _HeroBins(),
              const SizedBox(height: 16),
              const Text(
                'Bingung buang sampah ke mana?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.heading,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Foto sampahmu sekarang untuk tahu kategori, cara membuang yang benar, dan tips daur ulangnya.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: AppColors.textBody, height: 1.5),
              ),
              const SizedBox(height: 20),
              if (sortedCount > 0) ...[
                _SortedCounter(count: sortedCount),
                const SizedBox(height: 16),
              ],
              PrimaryButton(
                icon: Icons.photo_camera_rounded,
                label: 'Ambil Foto',
                onPressed: () => controller.pickImage(ImageSource.camera),
              ),
              const SizedBox(height: 12),
              SecondaryButton(
                icon: Icons.image_rounded,
                label: 'Unggah dari Galeri',
                onPressed: () => controller.pickImage(ImageSource.gallery),
              ),
              const SizedBox(height: 12),
              const Text(
                'Format JPG, PNG, atau WebP • Maksimal 10 MB',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const _GuideSection(),
      ],
    );
  }
}

/// Ilustrasi sederhana: empat tong sampah berwarna sesuai kategori.
class _HeroBins extends StatelessWidget {
  const _HeroBins();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final category in homeGuideCategories)
            Container(
              width: 56,
              height: 72,
              decoration: BoxDecoration(
                color: categoryMeta[category]!.badge,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(10),
                  bottom: Radius.circular(14),
                ),
              ),
              child: Icon(categoryMeta[category]!.icon, color: Colors.white, size: 28),
            ),
        ],
      ),
    );
  }
}

class _SortedCounter extends StatelessWidget {
  const _SortedCounter({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.page,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.mint),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.auto_awesome_rounded, size: 16, color: AppColors.brand),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Kamu sudah memilah $count sampah hari ini',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.heading,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuideSection extends StatelessWidget {
  const _GuideSection();

  @override
  Widget build(BuildContext context) {
    final cards = [
      for (final category in homeGuideCategories) _GuideCard(category: category),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Kenali jenis sampah',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.heading,
                  ),
                ),
              ),
              SizedBox(width: 8),
              Text(
                '4 Kategori Utama',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.brandDark,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < cards.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[i]),
                const SizedBox(width: 12),
                Expanded(child: i + 1 < cards.length ? cards[i + 1] : const SizedBox()),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({required this.category});

  final WasteCategory category;

  @override
  Widget build(BuildContext context) {
    final meta = categoryMeta[category]!;
    return InfoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: meta.badge,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(meta.icon, size: 16, color: Colors.white),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  meta.label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            meta.exampleLine,
            style: const TextStyle(fontSize: 12, color: AppColors.textBody, height: 1.5),
          ),
        ],
      ),
    );
  }
}
