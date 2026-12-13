import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/category_meta.dart';
import '../core/history_stats.dart';
import '../core/jakarta_time.dart';
import '../core/theme.dart';
import '../core/value_estimate.dart';
import '../models/material_price.dart';
import '../models/enums.dart';
import '../models/history_entry.dart';
import '../core/sharing.dart';
import '../state/account_controller.dart';
import '../state/action_providers.dart';
import '../state/history_provider.dart';
import '../state/price_providers.dart';
import '../state/tab_state.dart';
import '../widgets/account_section.dart';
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
      error: (_, _) => const _EmptyWithAccount(),
      data: (entries) {
        if (entries.isEmpty) return const _EmptyWithAccount();
        return _HistoryContent(entries: entries, stats: stats, now: now);
      },
    );
  }
}

/// Keadaan kosong. Ajakan masuk tetap tampil: di HP baru, riwayat kosong justru saat orang ingin memulihkannya.
class _EmptyWithAccount extends StatelessWidget {
  const _EmptyWithAccount();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _EmptyHistory(),
        SizedBox(height: 16),
        AccountSection(),
      ],
    );
  }
}

class _HistoryContent extends ConsumerWidget {
  const _HistoryContent({required this.entries, required this.stats, required this.now});

  final List<HistoryEntry> entries;
  final HistoryStats stats;
  final DateTime now;

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final inCloud = ref.read(accountProvider).isGoogle;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus semua riwayat?'),
        content: Text(
          inCloud
              ? 'Seluruh riwayat dan streak-mu akan dihapus dari perangkat ini dan dari akun Google-mu. Tindakan ini tidak bisa dibatalkan.'
              : 'Seluruh riwayat dan streak-mu akan dihapus dari perangkat ini. Tindakan ini tidak bisa dibatalkan.',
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
    final table = ref.watch(pricesProvider).valueOrNull;
    final savings = table == null ? Savings.empty : computeSavings(entries, table.prices);
    final showSavings = table != null && table.hasPrices && savings.countedItems > 0;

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
        const SizedBox(height: 12),
        const AccountSection(),
        if (table != null && table.cities.length > 1) ...[
          const SizedBox(height: 12),
          _CityPicker(table: table),
        ],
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
        if (showSavings) ...[
          _SavingsCard(savings: savings, cityName: table.cityName),
          const SizedBox(height: 16),
        ],
        SecondaryButton(
          icon: Icons.ios_share_rounded,
          label: 'Bagikan ringkasan',
          onPressed: () => ref.read(shareTextProvider)(
            historyShareText(stats, savings: showSavings ? savings : null),
          ),
          height: 48,
          compact: true,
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
        Text(
          ref.watch(accountProvider.select((a) => a.isGoogle))
              ? 'Riwayat disimpan di perangkat ini dan di akun Google-mu. Foto tidak pernah disimpan.'
              : 'Riwayat hanya disimpan di perangkat ini. Foto tidak pernah disimpan.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.5),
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

/// Perkiraan nilai seluruh riwayat. Selalu diberi penjelasan cara menghitungnya.
class _SavingsCard extends StatelessWidget {
  const _SavingsCard({required this.savings, required this.cityName});

  final Savings savings;
  final String cityName;

  @override
  Widget build(BuildContext context) {
    final where = cityName.isEmpty ? '' : ' di $cityName';

    return InfoCard(
      borderColor: AppColors.mintBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.mintBorder,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.savings_outlined, size: 16, color: AppColors.brandDark),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Tabungan Sampah',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Semantics(
            label: 'Perkiraan tabungan sampah ${formatRupiah(savings.totalRupiah)}',
            excludeSemantics: true,
            child: Text(
              '≈ ${formatRupiah(savings.totalRupiah)}',
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: AppColors.heading,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Perkiraan kasar dari ${savings.countedItems} benda yang punya data harga$where: '
            'berat tipikal satu benda × harga tengah per kg. Nilainya ikut berubah mengikuti harga terbaru.',
            style: const TextStyle(fontSize: 12, color: AppColors.textBody, height: 1.5),
          ),
          if (savings.skippedItems > 0) ...[
            const SizedBox(height: 6),
            Text(
              '${savings.skippedItems} benda lain belum dihitung karena data harga atau beratnya belum lengkap.',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted, height: 1.5),
            ),
          ],
        ],
      ),
    );
  }
}

/// Pemilih kota untuk harga. Hanya tampil jika server menyediakan lebih dari satu kota.
class _CityPicker extends ConsumerWidget {
  const _CityPicker({required this.table});

  final PriceTable table;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Align(
      alignment: Alignment.centerLeft,
      child: PopupMenuButton<String>(
        tooltip: 'Pilih kota untuk harga',
        onSelected: (id) => ref.read(cityProvider.notifier).select(id),
        itemBuilder: (context) => [
          for (final city in table.cities)
            CheckedPopupMenuItem<String>(
              value: city.id,
              checked: city.id == table.city,
              child: Text(city.name),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.borderStrong),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_on_outlined, size: 16, color: AppColors.brandDark),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Harga untuk ${table.cityName}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textStrong,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.arrow_drop_down_rounded, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
