import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/theme.dart';
import '../models/audit_result.dart';
import '../state/providers.dart';
import '../widgets/common.dart';

/// Persiapan audit isi tong sampah: pilih jenis kantong (opsional) lalu ambil foto.
class AuditSetupScreen extends ConsumerStatefulWidget {
  const AuditSetupScreen({super.key});

  @override
  ConsumerState<AuditSetupScreen> createState() => _AuditSetupScreenState();
}

class _AuditSetupScreenState extends ConsumerState<AuditSetupScreen> {
  DeclaredBin? _bin;

  String get _hint {
    final category = _bin?.category;
    if (category == null) {
      return 'Tanpa pilihan jenis kantong, kami hanya mendaftar isinya.';
    }
    return 'Benda yang tidak cocok dengan kantong ${_bin!.label.toLowerCase()} akan ditandai salah tempat.';
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.read(appControllerProvider.notifier);

    return InfoCard(
      borderColor: AppColors.mintBorder,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.brand,
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(
                    Icons.fact_check_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  header: true,
                  child: const Text(
                    'Audit isi tong sampah',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.heading,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Foto satu kantong atau tong berisi banyak benda. Kami daftar benda yang terlihat jelas dan menandai mana yang salah tempat.',
            style: TextStyle(
              fontSize: 14,
              color: AppColors.textBody,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Kantong ini untuk sampah apa? (opsional)',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final bin in DeclaredBin.values)
                ChoiceChip(
                  label: Text(bin.label),
                  selected: _bin == bin,
                  showCheckmark: false,
                  selectedColor: AppColors.mint,
                  backgroundColor: Colors.white,
                  side: BorderSide(
                    color: _bin == bin
                        ? AppColors.brand
                        : AppColors.borderStrong,
                  ),
                  labelStyle: TextStyle(
                    fontSize: 14,
                    fontWeight: _bin == bin ? FontWeight.w700 : FontWeight.w500,
                    color: AppColors.text,
                  ),
                  // Mengetuk pilihan yang sedang aktif membatalkannya (kembali ke "tidak dipilih").
                  onSelected: (_) =>
                      setState(() => _bin = _bin == bin ? null : bin),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _hint,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            icon: Icons.photo_camera_rounded,
            label: 'Ambil Foto',
            onPressed: () =>
                controller.pickAuditImage(ImageSource.camera, bin: _bin),
          ),
          const SizedBox(height: 12),
          SecondaryButton(
            icon: Icons.image_rounded,
            label: 'Unggah dari Galeri',
            onPressed: () =>
                controller.pickAuditImage(ImageSource.gallery, bin: _bin),
          ),
          const SizedBox(height: 12),
          const Text(
            'Foto isi kantong dari atas dengan cahaya cukup. Paling banyak 8 benda yang terlihat jelas.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 4),
          TextButton(onPressed: controller.reset, child: const Text('Batal')),
        ],
      ),
    );
  }
}
