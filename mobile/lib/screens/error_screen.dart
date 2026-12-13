import 'package:flutter/material.dart';

import '../core/errors.dart';
import '../core/theme.dart';
import '../models/enums.dart';
import '../widgets/common.dart';

class ErrorScreen extends StatelessWidget {
  const ErrorScreen({
    super.key,
    required this.error,
    required this.onRetry,
    required this.onGoHome,
    this.secondaryLabel = 'Pilih Foto Lain',
    this.onShowProvisional,
  });

  final ClassifyException error;
  final VoidCallback onRetry;
  final VoidCallback onGoHome;

  /// Label tombol kembali: "Pilih Foto Lain" untuk foto, "Ketik Benda Lain" untuk teks.
  final String secondaryLabel;

  /// Jika ada hasil sementara (setelah menjawab pertanyaan), tampilkan jalan keluar
  /// "Lihat hasil sementara". `null` menyembunyikan tombolnya.
  final VoidCallback? onShowProvisional;

  @override
  Widget build(BuildContext context) {
    final isOffline = error.kind == ErrorKind.offline;
    final detail = error.detail;

    return Semantics(
      liveRegion: true,
      child: InfoCard(
        borderColor: AppColors.errorBorder,
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: const BoxDecoration(
                    color: AppColors.page,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.public_rounded, size: 44, color: AppColors.brand),
                ),
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: AppColors.errorSoft,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Icon(
                      isOffline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
                      size: 16,
                      color: AppColors.errorIcon,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              error.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              error.message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: AppColors.textBody, height: 1.5),
            ),
            if (detail != null && detail.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.errorSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.errorBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.terminal_rounded, size: 14, color: AppColors.errorHead),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'DETAIL ERROR TEKNIS',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.errorHead,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 112),
                      child: SingleChildScrollView(
                        child: SelectableText(
                          detail,
                          style: const TextStyle(
                            fontSize: 12,
                            fontFamily: 'monospace',
                            color: AppColors.errorText,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            PrimaryButton(
              icon: Icons.refresh_rounded,
              // Kuota harian habis: mengulang tidak membantu, jadi labelnya jujur.
              label: error.kind == ErrorKind.quotaExceeded ? 'Kembali ke Beranda' : 'Coba Lagi',
              onPressed: error.canRetry ? onRetry : onGoHome,
            ),
            if (error.canRetry) ...[
              const SizedBox(height: 10),
              SecondaryButton(
                icon: Icons.arrow_back_rounded,
                label: secondaryLabel,
                onPressed: onGoHome,
                height: 48,
                compact: true,
              ),
            ],
            if (onShowProvisional != null) ...[
              const SizedBox(height: 4),
              SizedBox(
                height: 48,
                child: TextButton(
                  onPressed: onShowProvisional,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textStrong,
                    textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  child: const Text('Lihat hasil sementara'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
