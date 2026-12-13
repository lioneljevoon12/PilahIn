import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/audit_guidance.dart';
import '../core/category_meta.dart';
import '../core/theme.dart';
import '../models/audit_result.dart';
import '../models/enums.dart';
import '../widgets/common.dart';

/// Hasil audit isi tong sampah: ringkasan, daftar benda, dan penanda salah tempat.
/// Mengetuk satu benda membuka lembar detail tanpa panggilan API baru.
class AuditScreen extends StatelessWidget {
  const AuditScreen({
    super.key,
    required this.result,
    required this.previewBytes,
    required this.onAuditAnother,
    required this.onGoHome,
  });

  final AuditResult result;
  final Uint8List? previewBytes;
  final VoidCallback onAuditAnother;
  final VoidCallback onGoHome;

  @override
  Widget build(BuildContext context) {
    final b3Names = [
      for (final item in result.items)
        if (item.category == WasteCategory.b3) item.itemName,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Peringatan B3 selalu tampil bila ada benda B3, apa pun jenis kantong yang dipilih.
        if (result.hasB3) ...[
          _AuditB3Warning(names: b3Names),
          const SizedBox(height: 16),
        ],
        _SummaryCard(result: result, previewBytes: previewBytes),
        const SizedBox(height: 16),
        if (result.items.isEmpty)
          const _EmptyAudit()
        else ...[
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Benda yang terlihat',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.heading,
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < result.items.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _ItemCard(
              item: result.items[i],
              misplaced: result.isMisplaced(i),
              onTap: () =>
                  _showDetail(context, result.items[i], result.isMisplaced(i)),
            ),
          ],
        ],
        const SizedBox(height: 20),
        PrimaryButton(
          icon: Icons.fact_check_rounded,
          label: 'Audit Kantong Lain',
          onPressed: onAuditAnother,
        ),
        const SizedBox(height: 12),
        SecondaryButton(
          icon: Icons.home_rounded,
          label: 'Kembali ke Beranda',
          onPressed: onGoHome,
        ),
      ],
    );
  }

  void _showDetail(BuildContext context, AuditItem item, bool misplaced) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (_) => _ItemSheet(item: item, misplaced: misplaced),
    );
  }
}

class _AuditB3Warning extends StatelessWidget {
  const _AuditB3Warning({required this.names});

  final List<String> names;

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
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const DecoratedBox(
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
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ada limbah B3 di dalam kantong',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.b3Text,
                    ),
                  ),
                  if (names.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      names.join(', '),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.b3Text,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 4),
                  const Text(
                    b3SafetyText,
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

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.result, required this.previewBytes});

  final AuditResult result;
  final Uint8List? previewBytes;

  @override
  Widget build(BuildContext context) {
    final preview = previewBytes;
    final bin = result.declaredBin;
    final misplacedCount = result.misplaced.length;

    return InfoCard(
      borderColor: AppColors.mintBorder,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                  semanticLabel: 'Foto isi kantong',
                ),
              ),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: const Text(
                    'Isi kantong',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  result.summary,
                  style: const TextStyle(
                    fontSize: 14,
                    color: AppColors.textBody,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _Chip(
                      label: '${result.items.length} benda',
                      background: AppColors.surfaceMuted,
                      foreground: AppColors.textBody,
                    ),
                    if (bin != null)
                      _Chip(
                        label: 'Kantong ${bin.label.toLowerCase()}',
                        background: AppColors.surfaceMuted,
                        foreground: AppColors.textBody,
                      ),
                    if (result.isJudged && result.items.isNotEmpty)
                      misplacedCount == 0
                          ? const _Chip(
                              label: 'Semua sesuai',
                              background: Color(0xFFDCFCE7),
                              foreground: Color(0xFF14532D),
                            )
                          : _Chip(
                              label: '$misplacedCount salah tempat',
                              background: AppColors.warnSoft,
                              foreground: AppColors.warnText,
                            ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}

class _EmptyAudit extends StatelessWidget {
  const _EmptyAudit();

  @override
  Widget build(BuildContext context) {
    return const InfoCard(
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 32, color: AppColors.textMuted),
          SizedBox(height: 8),
          Text(
            'Tidak ada benda yang terlihat jelas',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Coba foto lagi dari atas dengan cahaya yang lebih terang dan isi kantong terlihat.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textBody,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.item,
    required this.misplaced,
    required this.onTap,
  });

  final AuditItem item;
  final bool misplaced;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final meta = categoryMeta[item.category]!;
    final material = materialLabel(item.material);
    final destination = destinationLabel(item.category);

    final semantics = StringBuffer('${item.itemName}, ${meta.label}');
    if (material.isNotEmpty) semantics.write(', $material');
    if (misplaced) semantics.write(', salah tempat, pindahkan ke $destination');
    semantics.write('. Ketuk untuk detail.');

    return Semantics(
      button: true,
      label: semantics.toString(),
      excludeSemantics: true,
      child: Material(
        color: misplaced ? AppColors.warnSoft : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: misplaced ? AppColors.warnBorder : AppColors.border,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: meta.badge,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Icon(meta.icon, size: 20, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.itemName,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        material.isEmpty
                            ? meta.label
                            : '${meta.label} • $material',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: meta.accent,
                        ),
                      ),
                      if (misplaced) ...[
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 1),
                              child: Icon(
                                Icons.swap_horiz_rounded,
                                size: 16,
                                color: AppColors.warnText,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Salah tempat. Pindahkan ke $destination',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.warnText,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 10, left: 4),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lembar detail satu benda. Seluruh isinya berasal dari hasil audit yang sudah ada dan teks
/// panduan statis: tidak ada panggilan API baru.
class _ItemSheet extends StatelessWidget {
  const _ItemSheet({required this.item, required this.misplaced});

  final AuditItem item;
  final bool misplaced;

  @override
  Widget build(BuildContext context) {
    final material = materialLabel(item.material);
    final handling = categoryHandling(item.category);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: CategoryBadge(category: item.category),
            ),
            const SizedBox(height: 10),
            Semantics(
              header: true,
              child: Text(
                item.itemName,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                  height: 1.3,
                ),
              ),
            ),
            if (material.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Bahan: $material',
                style: const TextStyle(fontSize: 14, color: AppColors.textBody),
              ),
            ],
            if (item.note.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                item.note,
                style: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textBody,
                  height: 1.5,
                ),
              ),
            ],
            if (misplaced) ...[
              const SizedBox(height: 12),
              _Callout(
                icon: Icons.swap_horiz_rounded,
                background: AppColors.warnSoft,
                border: AppColors.warnBorder,
                foreground: AppColors.warnText,
                title: 'Salah tempat',
                body: 'Pindahkan ke ${destinationLabel(item.category)}.',
              ),
            ],
            if (item.category == WasteCategory.b3) ...[
              const SizedBox(height: 12),
              const _Callout(
                icon: Icons.warning_amber_rounded,
                background: AppColors.b3Bg,
                border: AppColors.b3Border,
                foreground: AppColors.b3Text,
                title: 'Peringatan keselamatan B3',
                body: b3SafetyText,
              ),
            ],
            if (handling.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Cara menangani',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.heading,
                ),
              ),
              const SizedBox(height: 6),
              for (final line in handling)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '•  ',
                        style: TextStyle(color: AppColors.textBody),
                      ),
                      Expanded(
                        child: Text(
                          line,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textBody,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 12),
            SecondaryButton(
              icon: Icons.close_rounded,
              label: 'Tutup',
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

class _Callout extends StatelessWidget {
  const _Callout({
    required this.icon,
    required this.background,
    required this.border,
    required this.foreground,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final Color background;
  final Color border;
  final Color foreground;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: foreground,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: TextStyle(
                    fontSize: 12,
                    color: foreground,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
