import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Pengguna yang sedang masuk. Nama dan email hanya untuk ditampilkan di layar ("Masuk sebagai …")
/// dari sesi lokal; **tidak pernah disimpan** ke Firestore maupun penyimpanan lokal.
class AccountInfo {
  const AccountInfo({
    required this.uid,
    required this.isAnonymous,
    this.displayName,
    this.email,
  });

  final String uid;

  /// `true` untuk identitas anonim (bawaan). Login Google menjadikannya `false`.
  final bool isAnonymous;
  final String? displayName;
  final String? email;

  /// Label singkat untuk layar. Memilih nama, lalu email.
  String get label {
    final name = displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    final mail = email?.trim();
    if (mail != null && mail.isNotEmpty) return mail;
    return 'akun Google';
  }
}

enum GoogleSignInStatus {
  /// Berhasil masuk (akun anonim ditautkan, atau masuk ke akun Google yang sudah ada).
  success,

  /// Pengguna menutup pemilih akun. Bukan galat.
  cancelled,

  /// Gagal (jaringan, konfigurasi). Pesan untuk pengguna ada di pemanggil.
  failed,
}

class GoogleSignInOutcome {
  const GoogleSignInOutcome(this.status, {this.switchedToExistingAccount = false});

  final GoogleSignInStatus status;

  /// `true` jika akun Google itu sudah punya data (`credential-already-in-use`): app masuk ke
  /// akun yang sudah ada, bukan menautkan akun anonim. `uid` berubah, jadi riwayat lokal harus
  /// digabung ke akun itu.
  final bool switchedToExistingAccount;
}

/// Sumber akun di balik [AccountController]. Dipisah agar logikanya bisa dites tanpa Firebase.
abstract class AccountBackend {
  /// `false` jika Firebase tidak dikonfigurasi atau tidak terinisialisasi.
  bool get isAvailable;

  AccountInfo? get currentUser;

  /// Perubahan sesi (masuk, keluar, tautan). Menghasilkan nilai baru tiap kali.
  Stream<AccountInfo?> get changes;

  /// Menautkan akun anonim ke Google; jika akun Google itu sudah punya data, masuk ke sana.
  /// Tidak melempar: kegagalan menjadi [GoogleSignInStatus.failed].
  Future<GoogleSignInOutcome> signInWithGoogle();

  /// Keluar, lalu kembali ke identitas anonim yang baru. Tidak menghapus data di cloud.
  Future<void> signOut();

  /// Menghapus akun Firebase. Jika Firebase meminta login ulang, login Google diulang sekali.
  /// Setelahnya app kembali ke identitas anonim yang baru. Melempar bila gagal.
  Future<void> deleteAccount();
}

/// Dipakai saat Firebase tidak tersedia (tes, atau tanpa `google-services.json`).
class DisabledAccountBackend implements AccountBackend {
  const DisabledAccountBackend();

  @override
  bool get isAvailable => false;
  @override
  AccountInfo? get currentUser => null;
  @override
  Stream<AccountInfo?> get changes => const Stream.empty();
  @override
  Future<GoogleSignInOutcome> signInWithGoogle() async => const GoogleSignInOutcome(GoogleSignInStatus.failed);
  @override
  Future<void> signOut() async {}
  @override
  Future<void> deleteAccount() async {}
}

/// Implementasi Firebase Auth + Google Sign-In (Credential Manager di Android).
///
/// `google-services.json` harus memuat klien OAuth web (otomatis ada setelah penyedia Google
/// diaktifkan di konsol Firebase), sehingga tidak ada ID yang perlu diberikan dari Dart.
class FirebaseAccountBackend implements AccountBackend {
  FirebaseAccountBackend();

  bool _googleInitialized = false;

  @override
  bool get isAvailable => Firebase.apps.isNotEmpty;

  FirebaseAuth get _auth => FirebaseAuth.instance;

  static AccountInfo? _info(User? user) {
    if (user == null) return null;
    return AccountInfo(
      uid: user.uid,
      isAnonymous: user.isAnonymous,
      displayName: user.displayName,
      email: user.email,
    );
  }

  @override
  AccountInfo? get currentUser => isAvailable ? _info(_auth.currentUser) : null;

  @override
  Stream<AccountInfo?> get changes {
    if (!isAvailable) return const Stream.empty();
    return _auth.userChanges().map(_info);
  }

  Future<AuthCredential> _googleCredential() async {
    if (!_googleInitialized) {
      await GoogleSignIn.instance.initialize();
      _googleInitialized = true;
    }
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Google tidak mengembalikan ID token');
    }
    return GoogleAuthProvider.credential(idToken: idToken);
  }

  @override
  Future<GoogleSignInOutcome> signInWithGoogle() async {
    if (!isAvailable) return const GoogleSignInOutcome(GoogleSignInStatus.failed);

    final AuthCredential credential;
    try {
      credential = await _googleCredential();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return const GoogleSignInOutcome(GoogleSignInStatus.cancelled);
      }
      debugPrint('[PilahIn] Login Google gagal (${e.code}).');
      return const GoogleSignInOutcome(GoogleSignInStatus.failed);
    } catch (e) {
      debugPrint('[PilahIn] Login Google gagal (${e.runtimeType}).');
      return const GoogleSignInOutcome(GoogleSignInStatus.failed);
    }

    try {
      final user = _auth.currentUser;
      if (user != null && user.isAnonymous) {
        await user.linkWithCredential(credential);
      } else {
        await _auth.signInWithCredential(credential);
      }
      // Segarkan token supaya klaim penyedia baru ikut terbawa ke Firestore dan server.
      await _auth.currentUser?.getIdToken(true);
      return const GoogleSignInOutcome(GoogleSignInStatus.success);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'credential-already-in-use') {
        try {
          // Akun Google ini sudah punya data: masuk ke akun itu, lalu riwayat lokal digabung.
          await _auth.signInWithCredential(e.credential ?? credential);
          await _auth.currentUser?.getIdToken(true);
          return const GoogleSignInOutcome(
            GoogleSignInStatus.success,
            switchedToExistingAccount: true,
          );
        } catch (inner) {
          debugPrint('[PilahIn] Masuk ke akun yang ada gagal (${inner.runtimeType}).');
          return const GoogleSignInOutcome(GoogleSignInStatus.failed);
        }
      }
      debugPrint('[PilahIn] Menautkan akun gagal (${e.code}).');
      return const GoogleSignInOutcome(GoogleSignInStatus.failed);
    } catch (e) {
      debugPrint('[PilahIn] Menautkan akun gagal (${e.runtimeType}).');
      return const GoogleSignInOutcome(GoogleSignInStatus.failed);
    }
  }

  Future<void> _backToAnonymous() async {
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Tidak penting: sesi Firebase yang menentukan.
    }
    await _auth.signOut();
    await _auth.signInAnonymously();
  }

  @override
  Future<void> signOut() async {
    if (!isAvailable) return;
    await _backToAnonymous();
  }

  @override
  Future<void> deleteAccount() async {
    if (!isAvailable) return;
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      if (e.code != 'requires-recent-login') rethrow;
      await user.reauthenticateWithCredential(await _googleCredential());
      await user.delete();
    }
    await _backToAnonymous();
  }
}
