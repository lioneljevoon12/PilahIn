import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppTab { beranda, riwayat }

/// Tab yang sedang aktif di navigasi bawah.
class TabNotifier extends Notifier<AppTab> {
  @override
  AppTab build() => AppTab.beranda;

  void select(AppTab tab) => state = tab;
}

final tabProvider = NotifierProvider<TabNotifier, AppTab>(TabNotifier.new);
