import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/category_meta.dart';
import '../core/theme.dart';
import '../models/classification_result.dart';
import '../models/enums.dart';
import '../widgets/common.dart';

class ResultScreen extends StatelessWidget {
  const ResultScreen({
    super.key,
    required this.result,
    required this.previewBytes,
    required this.onSortAnother,
  });

  final ClassificationResult result;
  final Uint8List? previewBytes;
  final VoidCallback onSortAnother;

  @override
  Widget build(BuildContext context) {
    final meta = categoryMeta[result.category]!;
    final confidence = confidenceStyles[result.confidence]!;
    final isB3 = result.category == WasteCategory.b3;
    final preview = previewBytes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isB3) ...[
          const _B3Warning(),
          const SizedBox(height: 16),
        ],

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

        // Cara membuang
        InfoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.check_circle_rounded, size: 20, color: meta.accent),
                  const SizedBox(width: 8),
                  const Text(
                    'Cara Membuang',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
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
                    const Text(
                      'Tips Daur Ulang',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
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
                    child: const Icon(Icons.public_rounded, size: 16, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Tahukah Kamu?',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.heading,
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
                child: Icon(Icons.warning_amber_rounded, size: 20, color: Colors.white),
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
                    style: TextStyle(fontSize: 12, color: AppColors.b3Text, height: 1.5),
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
          Text(
            style.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: style.foreground,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.number, required this.text, required this.color});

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
