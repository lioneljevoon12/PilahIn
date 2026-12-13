import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../services/link_opener.dart';

/// Membagikan teks lewat lembar berbagi sistem. **Hanya teks, tanpa foto.**
typedef ShareText = Future<void> Function(String text);

/// Getaran halus. Tidak melempar.
typedef Haptic = Future<void> Function();

/// Membuka tautan di browser atau aplikasi lain. Tidak melempar.
typedef LinkOpener = Future<void> Function(String url);

/// Pembuka tautan (sumber harga, Google Maps). Bisa diganti di tes.
final linkOpenerProvider = Provider<LinkOpener>((ref) => openExternalUrl);

/// Lembar berbagi sistem. Bisa diganti di tes. Kegagalan hanya dicatat.
final shareTextProvider = Provider<ShareText>((ref) {
  return (text) async {
    try {
      await SharePlus.instance.share(ShareParams(text: text));
    } catch (e) {
      debugPrint('[PilahIn] Gagal membuka lembar berbagi: ${e.runtimeType}');
    }
  };
});

/// Getaran saat hasil muncul. Bisa diganti di tes. Perangkat tanpa getar atau gagal = diam saja.
final hapticProvider = Provider<Haptic>((ref) {
  return () async {
    try {
      await HapticFeedback.mediumImpact();
    } catch (_) {
      // Tidak penting: getaran hanya sentuhan tambahan.
    }
  };
});
