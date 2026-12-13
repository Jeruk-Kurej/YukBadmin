import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/data/supabase_config.dart';

/// Membuka pop up pilih akun Google di dalam app dan mengembalikan ID token,
/// atau null kalau pengguna menutupnya.
typedef GoogleIdToken = Future<String?> Function();

Future<void>? _initialized;

/// Null kalau pop up tidak tersedia (bukan Android, atau
/// `GOOGLE_WEB_CLIENT_ID` belum diisi); masuk Google lalu lewat browser.
final googleIdTokenProvider = Provider<GoogleIdToken?>((ref) {
  const clientId = SupabaseConfig.googleWebClientId;
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  if (clientId.isEmpty || !android) return null;
  return () async {
    final google = GoogleSignIn.instance;
    await (_initialized ??= google.initialize(serverClientId: clientId));
    try {
      final account = await google.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw StateError('Google tidak memberi ID token.');
      return token;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  };
});

/// Melupakan akun yang dipilih, supaya setelah keluar pop up menanyakan lagi.
Future<void> forgetGoogleAccount() async {
  if (_initialized == null) return;
  try {
    await GoogleSignIn.instance.signOut();
  } on Exception catch (e) {
    debugPrint('Gagal keluar dari Google: $e');
  }
}
