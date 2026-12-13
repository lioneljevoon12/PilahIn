import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'screens/app_shell.dart';

class PilahInApp extends StatelessWidget {
  const PilahInApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PilahIn',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const AppShell(),
    );
  }
}
