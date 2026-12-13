import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

class LoadingScreen extends StatefulWidget {
  const LoadingScreen({
    super.key,
    required this.previewBytes,
    this.messages = AppConfig.loadingMessages,
  });

  final Uint8List? previewBytes;

  /// Pesan status yang bergantian. Audit memakai [AppConfig.auditLoadingMessages].
  final List<String> messages;

  @override
  State<LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<LoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  late final Animation<double> _opacity;
  Timer? _messageTimer;
  int _messageIndex = 0;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.45, end: 1).animate(
      CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
    );
    _messageTimer = Timer.periodic(const Duration(milliseconds: 2200), (_) {
      if (!mounted) return;
      setState(() {
        _messageIndex = (_messageIndex + 1) % widget.messages.length;
      });
    });
  }

  @override
  void dispose() {
    _messageTimer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.messages[_messageIndex];
    final preview = widget.previewBytes;

    return Semantics(
      liveRegion: true,
      label: message,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InfoCard(
            borderColor: AppColors.mintBorder,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (preview != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AspectRatio(
                      aspectRatio: 4 / 3,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.memory(preview, fit: BoxFit.cover, gaplessPlayback: true),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.center,
                                colors: [Color(0x6614532D), Color(0x0014532D)],
                              ),
                            ),
                          ),
                          Positioned(
                            left: 12,
                            right: 12,
                            bottom: 12,
                            child: _StatusPill(message: message),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: _StatusPill(message: message, framed: false)),
                  ),
                const SizedBox(height: 16),
                FadeTransition(
                  opacity: _opacity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      _Bone(width: 128, height: 28, color: AppColors.mintBorder, radius: 14),
                      SizedBox(height: 10),
                      _Bone(widthFactor: 0.75, height: 24, color: AppColors.border),
                      SizedBox(height: 10),
                      _Bone(widthFactor: 0.33, height: 16, color: AppColors.surfaceMuted),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FadeTransition(
            opacity: _opacity,
            child: const InfoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Bone(width: 144, height: 20, color: AppColors.border),
                  SizedBox(height: 12),
                  _StepBone(widthFactor: 1),
                  SizedBox(height: 10),
                  _StepBone(widthFactor: 0.83),
                  SizedBox(height: 10),
                  _StepBone(widthFactor: 0.66),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FadeTransition(
            opacity: _opacity,
            child: const InfoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Bone(width: 128, height: 20, color: AppColors.border),
                  SizedBox(height: 10),
                  _Bone(widthFactor: 1, height: 16, color: AppColors.surfaceMuted),
                  SizedBox(height: 8),
                  _Bone(widthFactor: 0.8, height: 16, color: AppColors.surfaceMuted),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.message, this.framed = true});

  final String message;
  final bool framed;

  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.brand),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            message,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.heading,
            ),
          ),
        ),
      ],
    );

    if (!framed) return content;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xF2FFFFFF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: content,
    );
  }
}

/// Kotak abu-abu pengganti konten yang sedang dimuat.
class _Bone extends StatelessWidget {
  const _Bone({
    this.width,
    this.widthFactor,
    required this.height,
    required this.color,
    this.radius = 8,
  });

  final double? width;
  final double? widthFactor;
  final double height;
  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    if (widthFactor == null) return box;
    return FractionallySizedBox(widthFactor: widthFactor, alignment: Alignment.centerLeft, child: box);
  }
}

class _StepBone extends StatelessWidget {
  const _StepBone({required this.widthFactor});

  final double widthFactor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            color: AppColors.mintBorder,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _Bone(
            widthFactor: widthFactor,
            height: 16,
            color: AppColors.surfaceMuted,
            radius: 4,
          ),
        ),
      ],
    );
  }
}
