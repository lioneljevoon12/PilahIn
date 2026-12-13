import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/classification_result.dart';
import '../widgets/common.dart';

/// Layar satu pertanyaan lanjutan dari AI.
///
/// Menampilkan foto dan tebakan sementara, lalu pilihan jawaban sebagai tombol besar.
/// "Lewati" selalu tersedia dan menampilkan hasil sementara, jadi tidak ada jalan buntu.
class ClarifyScreen extends StatelessWidget {
  const ClarifyScreen({
    super.key,
    required this.provisional,
    required this.previewBytes,
    required this.onAnswer,
    required this.onSkip,
  });

  /// Hasil sementara; [ClassificationResult.followUp] harus tidak null.
  final ClassificationResult provisional;
  final Uint8List? previewBytes;
  final ValueChanged<String> onAnswer;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final followUp = provisional.followUp;
    final preview = previewBytes;

    // Tanpa pertanyaan tidak ada yang bisa ditanyakan; layar ini tidak seharusnya tampil.
    if (followUp == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InfoCard(
          borderColor: AppColors.mintBorder,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (preview != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          border: Border.all(color: AppColors.border),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Image.memory(
                          preview,
                          fit: BoxFit.cover,
                          semanticLabel: 'Foto ${provisional.itemName}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Terlihat seperti',
                          style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          provisional.itemName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.infoBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.help_outline_rounded, size: 14, color: AppColors.infoIcon),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Satu pertanyaan lagi',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.infoIcon,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Semantics(
                header: true,
                child: Text(
                  followUp.question,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.heading,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Pilih yang paling sesuai supaya hasilnya lebih tepat.',
                style: TextStyle(fontSize: 13, color: AppColors.textBody, height: 1.4),
              ),
              const SizedBox(height: 18),
              for (var i = 0; i < followUp.options.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _OptionButton(label: followUp.options[i], onPressed: () => onAnswer(followUp.options[i])),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 52,
          child: TextButton.icon(
            onPressed: onSkip,
            icon: const Icon(Icons.skip_next_rounded, size: 20),
            label: const Text('Lewati, tampilkan hasil sementara'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textStrong,
              textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}

/// Tombol pilihan jawaban: tinggi minimal 56 supaya mudah ditekan, label boleh dua baris.
class _OptionButton extends StatelessWidget {
  const _OptionButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          foregroundColor: AppColors.heading,
          backgroundColor: Colors.white,
          side: const BorderSide(color: AppColors.brand, width: 2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.3),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}
