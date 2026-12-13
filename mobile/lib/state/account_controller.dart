import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/account_service.dart';
import 'history_provider.dart';
import 'price_providers.dart';
import 'providers.dart';
import 'sync_controller.dart';

/// Backend akun. Bawaan nonaktif (tes, atau tanpa Firebase); `main()` menggantinya.
final accountBackendProvider = Provider<AccountBackend>((ref) => const DisabledAccountBackend());

/// Keadaan akun untuk layar. Login Google bersifat **opsional**: tanpa itu semua fitur tetap jalan.
class AccountState {
  const AccountState({
    this.available = false,
    this.info,
    this.busy = false,
    this.message,
  });

  /// Firebase tersedia. `false` menyembunyikan seluruh UI akun.
  final bool available;
  final AccountInfo? info;

  /// Sedang masuk, keluar, atau menghapus akun.
  final bool busy;

  /// Pesan singkat untuk ditampilkan sekali (mis. gagal masuk). Dihapus lewat [AccountController.clearMessage].
  final String? message;

  /// Masuk dengan Google (bukan anonim).
  bool get isGoogle => info != null && !info!.isAnonymous;

  AccountState copyWith({
    bool? available,
    AccountInfo? info,
    bool clearInfo = false,
    bool? busy,
    String? message,
    bool clearMessage = false,
  }) {
    return AccountState(
      available: available ?? this.available,
      info: clearInfo ? null : (info ?? this.info),
      busy: busy ?? this.busy,
      message: clearMessage ? null : (message ?? this.message),
    );
  }
}

const String signInFailedMessage = 'Gagal masuk dengan Google. Periksa koneksimu lalu coba lagi.';
const String signOutFailedMessage = 'Gagal keluar. Coba lagi.';
const String deleteFailedMessage = 'Gagal menghapus akun. Periksa koneksimu lalu coba lagi.';

class AccountController extends Notifier<AccountState> {
  StreamSubscription<AccountInfo?>? _subscription;
  bool _disposed = false;

  @override
  AccountState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _subscription?.cancel();
    });
    final backend = ref.watch(accountBackendProvider);
    unawaited(_attach(backend));
    return AccountState(available: backend.isAvailable, info: backend.currentUser);
  }

  AccountBackend get _backend => ref.read(accountBackendProvider);

  /// Menunggu inisialisasi Firebase (di latar belakang) lalu mengikuti perubahan sesi.
  Future<void> _attach(AccountBackend backend) async {
    await ref.read(authServiceProvider).init();
    if (_disposed) return;

    state = state.copyWith(available: backend.isAvailable, info: backend.currentUser);
    if (!backend.isAvailable) return;

    await _subscription?.cancel();
    _subscription = backend.changes.listen(
      (info) {
        if (_disposed) return;
        state = info == null ? state.copyWith(clearInfo: true) : state.copyWith(info: info);
      },
      onError: (Object e) => debugPrint('[PilahIn] Pantauan sesi gagal (${e.runtimeType}).'),
    );
  }

  void clearMessage() {
    if (state.message != null) state = state.copyWith(clearMessage: true);
  }

  /// Masuk dengan Google. Tidak melempar. Kembali `true` bila berhasil masuk.
  Future<bool> signInWithGoogle() async {
    if (state.busy) return false;
    state = state.copyWith(busy: true, clearMessage: true);

    final outcome = await _backend.signInWithGoogle();

    state = state.copyWith(
      busy: false,
      info: _backend.currentUser,
      message: outcome.status == GoogleSignInStatus.failed ? signInFailedMessage : null,
    );
    return outcome.status == GoogleSignInStatus.success;
  }

  /// Keluar. [clearLocalData] menghapus riwayat di perangkat ini (bawaan di dialog, demi perangkat
  /// bersama). Data di cloud tidak disentuh. Kembali `true` bila berhasil.
  Future<bool> signOut({required bool clearLocalData}) async {
    if (state.busy || !state.isGoogle) return false;
    state = state.copyWith(busy: true, clearMessage: true);

    try {
      await _backend.signOut();
      if (clearLocalData) {
        await ref.read(historyProvider.notifier).clear(syncToCloud: false);
      }
      state = state.copyWith(busy: false, info: _backend.currentUser);
      return true;
    } catch (e) {
      debugPrint('[PilahIn] Keluar gagal (${e.runtimeType}).');
      state = state.copyWith(busy: false, message: signOutFailedMessage);
      return false;
    }
  }

  /// Menghapus akun dan seluruh datanya: dokumen Firestore dulu (selagi masih punya hak akses),
  /// lalu akun Firebase, lalu riwayat di perangkat ini. Setelahnya app kembali ke mode anonim baru.
  /// Kembali `true` bila berhasil.
  Future<bool> deleteAccount() async {
    final info = state.info;
    if (state.busy || info == null || info.isAnonymous) return false;
    state = state.copyWith(busy: true, clearMessage: true);

    try {
      final cloud = ref.read(cloudHistoryStoreProvider);
      await cloud.deleteAllHistory(info.uid).timeout(const Duration(seconds: 60));
      await cloud.deleteProfile(info.uid).timeout(const Duration(seconds: 30));
      await _backend.deleteAccount();

      await ref.read(historyProvider.notifier).clear(syncToCloud: false);
      await ref.read(cityProvider.notifier).resetLocal();
      ref.read(syncControllerProvider.notifier).forgetPending();

      state = state.copyWith(busy: false, info: _backend.currentUser);
      return true;
    } catch (e) {
      debugPrint('[PilahIn] Hapus akun gagal (${e.runtimeType}).');
      state = state.copyWith(busy: false, message: deleteFailedMessage);
      return false;
    }
  }
}

final accountProvider = NotifierProvider<AccountController, AccountState>(AccountController.new);
