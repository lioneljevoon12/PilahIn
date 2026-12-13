import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../core/category_meta.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../models/enums.dart';
import '../state/history_provider.dart';
import '../state/providers.dart';
import '../widgets/common.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sortedCount = ref.watch(statsProvider.select((s) => s.today));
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
              const SizedBox(height: 16),
              const _OrDivider(),
              const SizedBox(height: 16),
              const _TextInputBox(),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _AuditEntry(onTap: controller.openAuditSetup),
        const SizedBox(height: 20),
        const _GuideSection(),
      ],
    );
  }
}

/// Pilihan sekunder: audit isi satu kantong/tong yang berisi banyak benda.
class _AuditEntry extends StatelessWidget {
  const _AuditEntry({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Audit isi tong sampah. Foto satu kantong berisi banyak benda.',
      excludeSemantics: true,
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.mint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const SizedBox(
                    width: 40,
                    height: 40,
                    child: Icon(Icons.fact_check_rounded, size: 20, color: AppColors.brandDark),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Audit isi tong sampah',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.text,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Foto satu kantong berisi banyak benda, lihat mana yang salah tempat.',
                        style: TextStyle(fontSize: 12, color: AppColors.textBody, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
              ],
            ),
          ),
        ),
      ),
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
              Flexible(
                child: Text(
                  '4 Kategori Utama',
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.brandDark,
                  ),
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

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: Row(
        children: [
          Expanded(child: Divider(color: AppColors.border, height: 1)),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'atau',
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ),
          Expanded(child: Divider(color: AppColors.border, height: 1)),
        ],
      ),
    );
  }
}

/// Kolom untuk mengetik nama benda, sebagai alternatif foto.
class _TextInputBox extends ConsumerStatefulWidget {
  const _TextInputBox();

  @override
  ConsumerState<_TextInputBox> createState() => _TextInputBoxState();
}

class _TextInputBoxState extends ConsumerState<_TextInputBox> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _canSend = false;

  static String _normalize(String raw) => raw.replaceAll(RegExp(r'\s+'), ' ').trim();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  void _onChanged() {
    final canSend = _normalize(_controller.text).length >= AppConfig.minTextLength;
    if (canSend != _canSend) setState(() => _canSend = canSend);
  }

  void _send() {
    if (!_canSend) return;
    final text = _controller.text;
    _focus.unfocus();
    _controller.clear();
    ref.read(appControllerProvider.notifier).classifyText(text);
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: AppColors.borderStrong),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            focusNode: _focus,
            maxLength: AppConfig.maxTextLength,
            maxLengthEnforcement: MaxLengthEnforcement.enforced,
            textInputAction: TextInputAction.send,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => _send(),
            style: const TextStyle(fontSize: 15, color: AppColors.text),
            decoration: InputDecoration(
              hintText: 'Contoh: kardus pizza bekas',
              hintStyle: const TextStyle(fontSize: 14, color: AppColors.textMuted),
              counterText: '',
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              enabledBorder: border,
              border: border,
              focusedBorder: border.copyWith(
                borderSide: const BorderSide(color: AppColors.brand, width: 2),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 48,
          height: 48,
          child: IconButton.filled(
            tooltip: 'Kirim',
            onPressed: _canSend ? _send : null,
            icon: const Icon(Icons.send_rounded, size: 20),
            style: IconButton.styleFrom(
              backgroundColor: AppColors.brand,
              foregroundColor: Colors.white,
              disabledBackgroundColor: AppColors.border,
              disabledForegroundColor: AppColors.textMuted,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ),
      ],
    );
  }
}
