import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme.dart';
import 'screens/app_shell.dart';
import 'state/sync_controller.dart';

class PilahInApp extends ConsumerWidget {
  const PilahInApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Menyalakan sinkron sejak app dibuka (bukan hanya saat layar Riwayat dibuka). `read`, bukan
    // `watch`: perubahan status tidak perlu membangun ulang seluruh app.
    ref.read(syncControllerProvider);
    return MaterialApp(
      title: 'PilahIn',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const AppShell(),
    );
  }
}
