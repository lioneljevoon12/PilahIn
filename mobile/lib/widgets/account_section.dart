import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../state/account_controller.dart';
import '../state/sync_controller.dart';
import 'common.dart';

/// Bagian akun di layar Riwayat: ajakan masuk dengan Google (opsional) atau kartu akun yang sedang
/// masuk beserta status sinkron. Hilang sepenuhnya bila Firebase tidak tersedia.
///
/// Tidak ada pop-up paksa di tempat lain: login Google hanya ditawarkan di sini.
class AccountSection extends ConsumerWidget {
  const AccountSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Pesan singkat (mis. gagal masuk) tampil sekali sebagai snackbar, lalu dibersihkan.
    ref.listen<AccountState>(accountProvider, (previous, next) {
      final message = next.message;
      if (message != null && message != previous?.message) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
        ref.read(accountProvider.notifier).clearMessage();
      }
    });

    final account = ref.watch(accountProvider);
    if (!account.available) return const SizedBox.shrink();

    return account.isGoogle ? _SignedInCard(account: account) : _SignInBanner(busy: account.busy);
  }
}

class _SignInBanner extends ConsumerWidget {
  const _SignInBanner({required this.busy});

  final bool busy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return InfoCard(
      borderColor: AppColors.mintBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.mint,
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(Icons.cloud_upload_outlined, size: 22, color: AppColors.brandDark),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: const Text(
                        'Simpan riwayatmu agar tidak hilang',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                          height: 1.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Masuk dengan Google untuk mencadangkan riwayat, streak, dan tabungan, '
                      'dan memulihkannya saat ganti HP. Yang tersimpan hanya teks (tanpa foto, nama, atau email). '
                      'Boleh dilewati: semua fitur tetap bisa dipakai.',
                      style: TextStyle(fontSize: 12, color: AppColors.textBody, height: 1.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SecondaryButton(
            icon: busy ? Icons.hourglass_top_rounded : Icons.login_rounded,
            label: busy ? 'Memproses…' : 'Masuk dengan Google',
            onPressed: busy ? null : () => ref.read(accountProvider.notifier).signInWithGoogle(),
            height: 48,
            compact: true,
          ),
        ],
      ),
    );
  }
}

class _SignedInCard extends ConsumerWidget {
  const _SignedInCard({required this.account});

  final AccountState account;

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    var clearLocal = true; // bawaan: hapus, demi perangkat bersama
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Keluar dari akun?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Riwayatmu tetap aman di akun Google-mu dan kembali saat kamu masuk lagi.',
                style: TextStyle(height: 1.4),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                value: clearLocal,
                onChanged: (v) => setState(() => clearLocal = v ?? true),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Hapus juga riwayat di perangkat ini'),
                subtitle: const Text('Disarankan untuk perangkat bersama.'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Batal')),
            TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Keluar')),
          ],
        ),
      ),
    );
    if (result == true) {
      await ref.read(accountProvider.notifier).signOut(clearLocalData: clearLocal);
    }
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus akun dan data?'),
        content: const Text(
          'Akunmu, seluruh riwayat di cloud, dan riwayat di perangkat ini akan dihapus permanen. '
          'Tindakan ini tidak bisa dibatalkan.',
          style: TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.errorIcon),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(accountProvider.notifier).deleteAccount();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    final label = account.info!.label;

    return InfoCard(
      borderColor: AppColors.mintBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.mint,
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Icon(Icons.account_circle_outlined, size: 22, color: AppColors.brandDark),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Masuk sebagai $label',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _SyncStatus(status: sync.status, onRetry: () => ref.read(syncControllerProvider.notifier).syncNow()),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 0,
            children: [
              TextButton.icon(
                onPressed: account.busy ? null : () => _confirmSignOut(context, ref),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('Keluar'),
              ),
              TextButton.icon(
                onPressed: account.busy ? null : () => _confirmDelete(context, ref),
                style: TextButton.styleFrom(foregroundColor: AppColors.errorIcon),
                icon: const Icon(Icons.delete_forever_outlined, size: 18),
                label: const Text('Hapus akun dan data'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Status sinkron yang kecil dan tenang. "Belum tersinkron" bukan galat: bisa diketuk untuk mencoba lagi.
class _SyncStatus extends StatelessWidget {
  const _SyncStatus({required this.status, required this.onRetry});

  final SyncStatus status;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case SyncStatus.synced:
        return const _StatusLine(
          icon: Icons.cloud_done_outlined,
          text: 'Tersinkron',
          color: AppColors.brandDark,
        );
      case SyncStatus.syncing:
        return const _StatusLine(
          icon: Icons.sync_rounded,
          text: 'Menyinkronkan…',
          color: AppColors.textMuted,
        );
      case SyncStatus.pending:
        return InkWell(
          onTap: onRetry,
          borderRadius: BorderRadius.circular(8),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 2),
            child: _StatusLine(
              icon: Icons.cloud_off_outlined,
              text: 'Belum tersinkron. Ketuk untuk coba lagi',
              color: AppColors.warnText,
            ),
          ),
        );
      case SyncStatus.off:
        return const SizedBox.shrink();
    }
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: text,
      excludeSemantics: true,
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
