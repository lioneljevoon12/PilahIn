import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../core/theme.dart';
import '../models/material_price.dart';
import '../core/sharing.dart';
import '../state/app_controller.dart';
import '../state/action_providers.dart';
import '../state/app_state.dart';
import '../state/price_providers.dart';
import '../state/providers.dart';
import '../state/tab_state.dart';
import '../widgets/common.dart';
import '../widgets/server_settings_dialog.dart';
import '../state/server_address_provider.dart';
import 'audit_screen.dart';
import 'audit_setup_screen.dart';
import 'clarify_screen.dart';
import 'error_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'loading_screen.dart';
import 'result_screen.dart';

/// Kerangka halaman: header, konten sesuai keadaan, dan footer.
class AppShell extends ConsumerWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(appControllerProvider);
    final tab = ref.watch(tabProvider);
    // Dibaca sejak awal agar harga sudah siap saat hasil pertama tampil. Gagal = tanpa harga.
    final prices = ref.watch(pricesProvider).valueOrNull;
    final controller = ref.read(appControllerProvider.notifier);
    final share = ref.read(shareTextProvider);
    final openLink = ref.read(linkOpenerProvider);
    final isLoading = state.view == AppView.loading;
    final onBeranda = tab == AppTab.beranda;

    void goHome() {
      ref.read(tabProvider.notifier).select(AppTab.beranda);
      controller.reset();
    }

    return PopScope(
      // Tombol kembali sistem: dari tab Riwayat kembali ke Beranda; dari hasil/error
      // kembali ke beranda. Hanya dari beranda yang kosong app boleh tertutup.
      canPop: onBeranda && state.view == AppView.home,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (!onBeranda) {
          ref.read(tabProvider.notifier).select(AppTab.beranda);
        } else {
          controller.reset();
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.page,
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab.index,
          // Selama memuat, pindah tab diabaikan agar hasil tidak "hilang" di belakang layar.
          onDestinationSelected: (index) {
            if (isLoading) return;
            ref.read(tabProvider.notifier).select(AppTab.values[index]);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Beranda',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_rounded),
              selectedIcon: Icon(Icons.history_rounded),
              label: 'Riwayat',
            ),
          ],
        ),
        body: SafeArea(
          // Align (bukan Center) agar konten pendek menempel di atas, bukan terpusat vertikal.
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(onGoHome: goHome, disabled: isLoading),
                    const SizedBox(height: 8),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      switchInCurve: Curves.easeOut,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.03),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.topCenter,
                        children: [...previous, ?current],
                      ),
                      child: KeyedSubtree(
                        key: ValueKey('${tab.name}-${state.view.name}'),
                        child: _buildBody(tab, state, controller, prices, share, openLink),
                      ),
                    ),
                    const _Footer(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    AppTab tab,
    AppState state,
    AppController controller,
    PriceTable? prices,
    ShareText share,
    LinkOpener openLink,
  ) {
    if (tab == AppTab.riwayat) return const HistoryScreen();

    switch (state.view) {
      case AppView.home:
        return const HomeScreen();
      case AppView.loading:
        return LoadingScreen(
          previewBytes: state.image?.previewBytes,
          messages: state.isAudit ? AppConfig.auditLoadingMessages : AppConfig.loadingMessages,
        );
      case AppView.auditSetup:
        return const AuditSetupScreen();
      case AppView.audit:
        final audit = state.audit;
        if (audit == null) return const HomeScreen();
        return AuditScreen(
          result: audit,
          previewBytes: state.image?.previewBytes,
          onAuditAnother: controller.openAuditSetup,
          onGoHome: controller.reset,
        );
      case AppView.clarify:
        final provisional = state.provisional;
        if (provisional == null || provisional.followUp == null) return const HomeScreen();
        return ClarifyScreen(
          provisional: provisional,
          previewBytes: state.image?.previewBytes,
          onAnswer: controller.answerClarification,
          onSkip: controller.showProvisional,
        );
      case AppView.result:
        final result = state.result;
        if (result == null) return const HomeScreen();
        return ResultScreen(
          result: result,
          previewBytes: state.image?.previewBytes,
          onSortAnother: controller.reset,
          price: prices?.priceFor(result.material),
          cityName: prices?.cityName,
          onOpenUrl: openLink,
          onFindNearby: () {
            final nearby = nearbySearchFor(result.category);
            if (nearby != null) openLink(nearby.uri.toString());
          },
          onShare: () => share(resultShareText(result)),
        );
      case AppView.error:
        final error = state.error;
        if (error == null) return const HomeScreen();
        return ErrorScreen(
          error: error,
          onRetry: controller.retry,
          // Pada audit, "pilih foto lain" kembali ke persiapan audit (jenis kantong tetap bisa dipilih).
          onGoHome: state.isAudit ? controller.openAuditSetup : controller.reset,
          secondaryLabel: state.isTextInput ? 'Ketik Benda Lain' : 'Pilih Foto Lain',
          // Jika jawaban gagal dikirim, hasil sementara tetap bisa dilihat.
          onShowProvisional: state.hasProvisional ? controller.showProvisional : null,
        );
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onGoHome, required this.disabled});

  final VoidCallback onGoHome;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 12),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          button: true,
          label: 'Kembali ke beranda PilahIn',
          excludeSemantics: true,
          child: InkWell(
            onTap: disabled ? null : onGoHome,
            borderRadius: BorderRadius.circular(16),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BrandLogo(),
                  SizedBox(width: 12),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PilahIn',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.heading,
                            height: 1,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Foto, pilah, selamatkan bumi',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.brandDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Footer extends ConsumerWidget {
  const _Footer();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Hanya build non-rilis: untuk mencoba APK dengan server di jaringan lokal.
    final serverHost = kReleaseMode
        ? null
        : ref.watch(effectiveApiBaseUrlProvider).replaceFirst(RegExp(r'^https?://'), '');

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 32, 0, 24),
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.verified_user_outlined, size: 14, color: AppColors.brandDark),
                  SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Foto tidak disimpan',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.brandDark,
                      ),
                    ),
                  ),
                ],
              ),
              Text('•', style: TextStyle(fontSize: 12, color: Color(0xFF86EFAC))),
              Text(
                'Mendukung SDG 11 & 12',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.brandDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'PilahIn · Pilah sampah dari satu foto',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          if (serverHost != null) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => showServerSettingsDialog(context),
              icon: const Icon(Icons.dns_outlined, size: 16),
              label: Text('Server: $serverHost', overflow: TextOverflow.ellipsis),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textMuted,
                textStyle: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
