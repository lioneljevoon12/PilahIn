import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/category_meta.dart';
import '../core/history_stats.dart';
import '../core/jakarta_time.dart';
import '../core/theme.dart';
import '../models/enums.dart';
import '../models/history_entry.dart';
import '../state/history_provider.dart';
import '../state/tab_state.dart';
import '../widgets/common.dart';

/// Layar Riwayat: statistik, streak, dan daftar benda yang pernah dipilah.
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(historyProvider);
    final stats = ref.watch(statsProvider);
    final now = ref.watch(clockProvider)();

    return history.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 64),
        child: Center(child: CircularProgressIndicator(color: AppColors.brand)),
      ),
      // Riwayat tidak pernah melempar error (kegagalan baca menjadi daftar kosong),
      // tetapi jika ada, tampilkan keadaan kosong alih-alih layar rusak.
      error: (_, _) => const _EmptyHistory(),
      data: (entries) {
        if (entries.isEmpty) return const _EmptyHistory();
        return _HistoryContent(entries: entries, stats: stats, now: now);
      },
    );
  }
}

class _HistoryContent extends ConsumerWidget {
  const _HistoryContent({required this.entries, required this.stats, required this.now});

  final List<HistoryEntry> entries;
  final HistoryStats stats;
  final DateTime now;

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus semua riwayat?'),
        content: const Text(
          'Seluruh riwayat dan streak-mu akan dihapus dari perangkat ini. Tindakan ini tidak bisa dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.errorIcon),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(historyProvider.notifier).clear();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Riwayat',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.heading,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Semua benda yang sudah kamu pilah.',
                style: TextStyle(fontSize: 14, color: AppColors.textBody),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _StatTile(
                  icon: Icons.today_rounded,
                  label: 'Hari ini',
                  value: '${stats.today}',
                  unit: 'sampah',
                  accent: AppColors.brand,
                  accentSoft: AppColors.mintBorder,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  icon: Icons.local_fire_department_rounded,
                  label: 'Streak',
                  value: '${stats.currentStreak}',
                  unit: 'hari',
                  accent: const Color(0xFFEA580C),
                  accentSoft: const Color(0xFFFFEDD5),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _StatTile(
                  icon: Icons.inventory_2_outlined,
                  label: 'Total',
                  value: '${stats.total}',
                  unit: 'sampah',
                  accent: AppColors.infoIcon,
                  accentSoft: AppColors.infoBg,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatTile(
                  icon: Icons.emoji_events_outlined,
                  label: 'Streak terpanjang',
                  value: '${stats.longestStreak}',
                  unit: 'hari',
                  accent: AppColors.craftIcon,
                  accentSoft: AppColors.craftBg,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _CategoryBreakdown(stats: stats),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Terbaru',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.heading,
                  ),
                ),
              ),
              Text(
                '${entries.length} entri',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.brandDark,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _EntryTile(entry: entries[i], now: now),
        ],
        const SizedBox(height: 20),
        SecondaryButton(
          icon: Icons.delete_outline_rounded,
          label: 'Hapus riwayat',
          onPressed: () => _confirmClear(context, ref),
          height: 48,
          compact: true,
        ),
        const SizedBox(height: 12),
        const Text(
          'Riwayat hanya disimpan di perangkat ini. Foto tidak pernah disimpan.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.5),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
    required this.accent,
    required this.accentSoft,
  });

  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final Color accent;
  final Color accentSoft;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label: $value $unit',
      excludeSemantics: true,
      child: InfoCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accentSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 22, color: accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 12, color: AppColors.textBody, height: 1.2),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        value,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          unit,
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                        ),
                      ),
                    ],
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

/// Jumlah per kategori dengan batang proporsional.
class _CategoryBreakdown extends StatelessWidget {
  const _CategoryBreakdown({required this.stats});

  final HistoryStats stats;

  @override
  Widget build(BuildContext context) {
    return InfoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Per kategori',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text),
          ),
          const SizedBox(height: 12),
          for (final category in homeGuideCategories) ...[
            _CategoryRow(
              category: category,
              count: stats.countFor(category),
              total: stats.total,
            ),
            if (category != homeGuideCategories.last) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.category, required this.count, required this.total});

  final WasteCategory category;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final meta = categoryMeta[category]!;
    final fraction = total == 0 ? 0.0 : count / total;

    return Semantics(
      label: '${meta.label}: $count',
      excludeSemantics: true,
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(color: meta.badge, borderRadius: BorderRadius.circular(8)),
            child: Icon(meta.icon, size: 15, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 4,
            child: Text(
              meta.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textStrong),
            ),
          ),
          Expanded(
            flex: 5,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 8,
                backgroundColor: meta.soft,
                valueColor: AlwaysStoppedAnimation<Color>(meta.badge),
              ),
            ),
          ),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 28),
            child: Text(
              '$count',
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.text),
            ),
          ),
        ],
      ),
    );
  }
}

class _EntryTile extends StatelessWidget {
  const _EntryTile({required this.entry, required this.now});

  final HistoryEntry entry;
  final DateTime now;

  static String _sourceLabel(HistorySource source) {
    switch (source) {
      case HistorySource.photo:
        return 'Foto';
      case HistorySource.text:
        return 'Teks';
      case HistorySource.audit:
        return 'Audit';
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = categoryMeta[entry.category]!;
    final when = formatJakartaDateTime(entry.timestamp, now: now);

    return InfoCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: meta.badge, borderRadius: BorderRadius.circular(12)),
            child: Icon(meta.icon, size: 20, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.itemName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_sourceLabel(entry.source)} • $when',
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            meta.label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: meta.accent),
          ),
        ],
      ),
    );
  }
}

class _EmptyHistory extends ConsumerWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return InfoCard(
      borderColor: AppColors.mintBorder,
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(color: AppColors.page, shape: BoxShape.circle),
            child: const Icon(Icons.history_rounded, size: 40, color: AppColors.brand),
          ),
          const SizedBox(height: 16),
          const Text(
            'Belum ada riwayat',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppColors.text),
          ),
          const SizedBox(height: 6),
          const Text(
            'Pilah sampah pertamamu, lalu hasilnya akan muncul di sini beserta streak harianmu.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: AppColors.textBody, height: 1.5),
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            icon: Icons.photo_camera_rounded,
            label: 'Mulai Memilah',
            onPressed: () => ref.read(tabProvider.notifier).select(AppTab.beranda),
          ),
        ],
      ),
    );
  }
}
