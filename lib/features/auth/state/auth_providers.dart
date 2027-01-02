import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../location/data/place_name.dart';
import '../../../core/data/local_store.dart';
import '../../../core/data/supabase_config.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/state/providers.dart';
import '../data/local_accounts.dart';
import '../signing_in.dart';

import 'package:flutter/foundation.dart' show debugPrint;

import '../data/google_native.dart';

/// Alasan daftar atau masuk ditolak.
enum AuthError {
  emailTaken(
    'Email ini sudah terdaftar. Kalau dulu masuk lewat Google, pakai tombol "Masuk dengan Google". Kalau lewat email, pilih Masuk.',
  ),
  notRegistered('Email ini belum terdaftar. Pilih Daftar untuk membuat akun.'),
  wrongPassword('Kata sandi salah. Cek lagi huruf besar dan kecilnya.'),

  /// Supabase sengaja tidak membedakan email belum terdaftar dan kata sandi
  /// salah, supaya orang lain tidak bisa menebak email siapa yang terdaftar.
  invalidCredentials(
    'Email atau kata sandi salah. Kalau akunmu dibuat lewat Google, pakai tombol "Masuk dengan Google". Belum punya akun? Pilih Daftar.',
  ),
  emailNotConfirmed(
    'Email belum diverifikasi. Buka tautan yang kami kirim ke emailmu, lalu masuk lagi.',
  ),
  weakPassword(
    'Kata sandi terlalu mudah ditebak. Pakai minimal 8 karakter campuran huruf dan angka.',
  ),
  tooManyAttempts(
    'Terlalu banyak percobaan. Tunggu beberapa menit, lalu coba lagi.',
  ),
  network('Tidak tersambung ke server. Periksa internet, lalu coba lagi.'),
  googleUnavailable(
    'Masuk dengan Google tersedia setelah app tersambung ke server. Untuk sekarang, pakai email.',
  ),
  unknown('Gagal memproses akun. Coba lagi sebentar lagi.');

  const AuthError(this.message);
  final String message;

  /// Galat yang ditampilkan di bawah kolom email.
  bool get onEmail =>
      this == emailTaken || this == notRegistered || this == emailNotConfirmed;

  /// Galat yang ditampilkan di bawah kolom kata sandi.
  bool get onPassword =>
      this == wrongPassword ||
      this == invalidCredentials ||
      this == weakPassword;
}

/// Hasil daftar atau masuk.
class AuthOutcome {
  const AuthOutcome.success({required this.preferencesDone})
    : error = null,
      needsVerification = false;
  const AuthOutcome.failed(AuthError this.error)
    : preferencesDone = false,
      needsVerification = false;

  /// Akun dibuat, tapi harus verifikasi email sebelum bisa masuk.
  const AuthOutcome.verifyEmail()
    : error = null,
      preferencesDone = false,
      needsVerification = true;

  /// Halaman masuk Google sudah dibuka di browser. Hasilnya datang lewat
  /// tautan balik ke app, bukan lewat nilai ini.
  const AuthOutcome.redirected()
    : error = null,
      preferencesDone = false,
      needsVerification = false;

  final AuthError? error;
  final bool preferencesDone;
  final bool needsVerification;
}

/// Daftar, masuk, dan keluar. Layar Masuk hanya memakai antarmuka ini, jadi
/// akun lokal dan Supabase Auth bisa ditukar tanpa mengubah layar.
abstract interface class AuthService {
  Future<AuthOutcome> register({
    required String name,
    required String email,
    required String password,
  });
  Future<AuthOutcome> signIn({required String email, required String password});

  /// Masuk dengan akun Google: pop up di Android, selain itu lewat browser.
  Future<AuthOutcome> signInWithGoogle();

  /// Halaman preferensi selesai (diisi atau dilewati): tidak muncul lagi.
  Future<void> completePreferences(PlayerPreferences prefs);
  Future<void> signOut();

  /// Mengganti nama pengguna yang sedang masuk. [name] sudah lolos
  /// [nameError].
  Future<void> updateName(String name);
}

/// Pesan galat nama orang, atau null kalau sah. Dipakai saat mengubah nama.
String? nameError(String raw) {
  final name = raw.trim();
  if (name.length < 2) return 'Isi namamu, minimal 2 huruf.';
  if (name.length > 80) return 'Nama paling panjang 80 huruf.';
  return null;
}

/// Akun yang tersimpan di HP (dipakai saat Supabase belum dikonfigurasi dan
/// di tes).
class LocalAuthService implements AuthService {
  const LocalAuthService(this.ref);
  final Ref ref;

  AccountsNotifier get _accounts => ref.read(accountsProvider.notifier);

  @override
  Future<AuthOutcome> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final error = _accounts.register(
      name: name,
      email: email,
      password: password,
    );
    return error == null
        ? AuthOutcome.success(preferencesDone: _accounts.preferencesDone(email))
        : AuthOutcome.failed(error);
  }

  @override
  Future<AuthOutcome> signIn({
    required String email,
    required String password,
  }) async {
    final error = _accounts.signIn(email: email, password: password);
    return error == null
        ? AuthOutcome.success(preferencesDone: _accounts.preferencesDone(email))
        : AuthOutcome.failed(error);
  }

  @override
  Future<AuthOutcome> signInWithGoogle() async =>
      const AuthOutcome.failed(AuthError.googleUnavailable);

  @override
  Future<void> completePreferences(PlayerPreferences prefs) async {
    final email = ref.read(sessionProvider)?.email;
    if (email != null) _accounts.markPreferencesDone(email);
    ref.read(pendingPreferencesProvider.notifier).set(false);
  }

  @override
  Future<void> signOut() async => ref.read(sessionProvider.notifier).signOut();

  @override
  Future<void> updateName(String name) async {
    final email = ref.read(sessionProvider)?.email;
    if (email == null) return;
    _accounts.rename(email, name.trim());
    ref.read(sessionProvider.notifier).rename(name.trim());
  }
}

/// Supabase Auth. Profil (nama, preferensi, tanda preferensi selesai) ada di
/// tabel `profiles`, dibuat otomatis oleh trigger saat akun dibuat.
class SupabaseAuthService implements AuthService {
  const SupabaseAuthService(this.client, this.ref);
  final SupabaseClient client;
  final Ref ref;

  @override
  Future<AuthOutcome> register({
    required String name,
    required String email,
    required String password,
  }) => _guard(() async {
    final res = await client.auth.signUp(
      email: normalizeEmail(email),
      password: password,
      data: {'name': name.trim()},
    );
    // Email yang sudah dipakai (misalnya lewat Google): Supabase tidak
    // membuat akun kedua dan mengembalikan pengguna tanpa identitas.
    if (res.user != null && (res.user!.identities?.isEmpty ?? false)) {
      return const AuthOutcome.failed(AuthError.emailTaken);
    }
    // Dengan "Confirm email" aktif, sesi baru ada setelah email diverifikasi.
    if (res.session == null) return const AuthOutcome.verifyEmail();
    return const AuthOutcome.success(preferencesDone: false);
  });

  @override
  Future<AuthOutcome> signIn({
    required String email,
    required String password,
  }) => _guard(() async {
    final res = await client.auth.signInWithPassword(
      email: normalizeEmail(email),
      password: password,
    );
    final row = await client
        .from('profiles')
        .select('prefs_done, area, level, weekdays')
        .eq('id', res.user!.id)
        .maybeSingle();
    final done = row?['prefs_done'] == true;
    if (done) {
      ref.read(preferencesProvider.notifier).save(profileToPreferences(row!));
    }
    return AuthOutcome.success(preferencesDone: done);
  });

  @override
  Future<AuthOutcome> signInWithGoogle() => _guard(() async {
    final pickAccount = ref.read(googleIdTokenProvider);
    if (pickAccount != null) {
      try {
        final token = await pickAccount();
        // Pop up ditutup pengguna: tetap di layar Masuk tanpa pesan.
        if (token == null) return const AuthOutcome.redirected();
        ref.read(signingInProvider.notifier).start();
        await client.auth.signInWithIdToken(
          provider: OAuthProvider.google,
          idToken: token,
        );
        // Selanjutnya diurus [signInLandingProvider], sama seperti browser.
        return const AuthOutcome.redirected();
      } on Object catch (error) {
        ref.read(signingInProvider.notifier).finish();
        // Pengaturan Google belum pas: jangan sampai tidak bisa masuk.
        debugPrint('Pop up Google gagal, memakai browser: $error');
      }
    }
    // Halaman Google dibuka di browser. Setelah selesai, Google kembali ke
    // app lewat [googleRedirectUrl], lalu sesi diproses oleh supabase_flutter
    // dan [signInLandingProvider].
    final opened = await client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: googleRedirectUrl,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
    return opened
        ? const AuthOutcome.redirected()
        : const AuthOutcome.failed(AuthError.unknown);
  });

  @override
  Future<void> completePreferences(PlayerPreferences prefs) async {
    ref.read(pendingPreferencesProvider.notifier).set(false);
    final id = client.auth.currentUser?.id;
    if (id == null) return;
    await client
        .from('profiles')
        .update({...preferencesToProfile(prefs), 'prefs_done': true})
        .eq('id', id);
  }

  @override
  Future<void> signOut() async {
    await forgetGoogleAccount();
    await client.auth.signOut();
  }

  static Future<AuthOutcome> _guard(Future<AuthOutcome> Function() run) async {
    try {
      return await run();
    } on AuthException catch (e) {
      return AuthOutcome.failed(authErrorFromSupabase(e));
    } on PostgrestException {
      return const AuthOutcome.failed(AuthError.unknown);
    } on Exception {
      return const AuthOutcome.failed(AuthError.network);
    }
  }

  /// Nama ada di dua tempat: metadata akun (dibaca sesi) dan `profiles`
  /// (dibaca orang lain, misalnya pengurus saat menerima permintaan gabung).
  @override
  Future<void> updateName(String name) async {
    final id = client.auth.currentUser?.id;
    if (id == null) return;
    final trimmed = name.trim();
    await client.from('profiles').update({'name': trimmed}).eq('id', id);
    await client.auth.updateUser(UserAttributes(data: {'name': trimmed}));
    ref.read(sessionProvider.notifier).rename(trimmed);
  }
}

/// Menerjemahkan galat Supabase Auth ke pesan yang bisa ditindaklanjuti.
AuthError authErrorFromSupabase(AuthException e) => switch (e.code) {
  'user_already_exists' || 'email_exists' => AuthError.emailTaken,
  'invalid_credentials' => AuthError.invalidCredentials,
  'email_not_confirmed' => AuthError.emailNotConfirmed,
  'weak_password' => AuthError.weakPassword,
  'over_request_rate_limit' ||
  'over_email_send_rate_limit' => AuthError.tooManyAttempts,
  _ when e.statusCode == '429' => AuthError.tooManyAttempts,
  _ => AuthError.unknown,
};

/// Kolom preferensi di tabel `profiles`.
Map<String, Object?> preferencesToProfile(PlayerPreferences p) => {
  'area': p.area,
  'level': p.level?.name,
  'weekdays': p.weekdays.toList()..sort(),
};

PlayerPreferences profileToPreferences(Map<String, dynamic> row) {
  final level = row['level'] as String?;
  return PlayerPreferences(
    area: switch (row['area']) {
      final String area => cityName(area),
      _ => null,
    },
    level: level == null ? null : Level.values.byName(level),
    weekdays: {
      for (final d in (row['weekdays'] as List? ?? const [])) d as int,
    },
  );
}

/// Tautan balik dari halaman masuk Google ke app. Harus sama dengan yang
/// didaftarkan di AndroidManifest.xml, Info.plist, dan daftar Redirect URLs
/// di Supabase (Authentication → URL Configuration).
const googleRedirectUrl = 'com.oheb.yukbadmin://login-callback';

/// Pengguna memilih "Masuk tanpa akun". Hanya berlaku selama app
/// terbuka dan tidak disimpan: buka app lagi, layar Masuk muncul lagi. Begitu
/// ada akun yang masuk, mode tamu selesai.
class GuestNotifier extends Notifier<bool> {
  @override
  bool build() {
    ref.listen(sessionProvider.select((s) => s != null), (_, signedIn) {
      if (signedIn) state = false;
    });
    return false;
  }

  void enter() => state = true;
}

final guestProvider = NotifierProvider<GuestNotifier, bool>(GuestNotifier.new);

/// Yang ditekan tamu sebelum diminta masuk: halaman yang dibuka setelahnya, dan
/// PB yang mau ia simpan.
class AfterLogin {
  const AfterLogin(this.location, {this.savePb});

  final String location;
  final String? savePb;
}

/// Dijalankan oleh router begitu proses masuk selesai.
class AfterLoginNotifier extends Notifier<AfterLogin?> {
  @override
  AfterLogin? build() => null;

  void set(AfterLogin? next) => state = next;
}

final afterLoginProvider = NotifierProvider<AfterLoginNotifier, AfterLogin?>(
  AfterLoginNotifier.new,
);

/// True kalau pengguna yang baru masuk belum pernah mengisi atau melewati
/// halaman preferensi. Router lalu mengarahkannya ke /preferensi.
class PendingPreferencesNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

final pendingPreferencesProvider =
    NotifierProvider<PendingPreferencesNotifier, bool>(
      PendingPreferencesNotifier.new,
    );

/// Mendengarkan setiap kali pengguna masuk, termasuk lewat tautan balik
/// (masuk dengan Google, atau tautan verifikasi email yang membuka app).
/// Profil dicek: preferensi yang sudah ada dimuat, kalau belum ada pengguna
/// diarahkan ke halaman preferensi sekali.
final signInLandingProvider = Provider<void>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return;
  final sub = client.auth.onAuthStateChange.listen((data) async {
    final user = data.session?.user;
    if (data.event != AuthChangeEvent.signedIn || user == null) return;
    try {
      final row = await client
          .from('profiles')
          .select('prefs_done, area, level, weekdays')
          .eq('id', user.id)
          .maybeSingle();
      final done = row?['prefs_done'] == true;
      if (done) {
        ref.read(preferencesProvider.notifier).save(profileToPreferences(row!));
      }
      ref.read(pendingPreferencesProvider.notifier).set(!done);
    } on Exception {
      // Profil gagal dibaca: tetap masuk; preferensi bisa diisi dari Akun.
    } finally {
      // Arah halaman sudah pasti, kerangka boleh ditutup.
      ref.read(signingInProvider.notifier).finish();
    }
  });
  ref.onDispose(sub.cancel);
});

final authServiceProvider = Provider<AuthService>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null
      ? LocalAuthService(ref)
      : SupabaseAuthService(client, ref);
});

/// Semua akun di HP ini, dengan email (huruf kecil) sebagai kunci. Akun
/// contoh selalu ada.
class AccountsNotifier extends Notifier<Map<String, LocalAccount>> {
  @override
  Map<String, LocalAccount> build() {
    final store = ref.watch(localStoreProvider);
    listenSelf(
      (_, next) => writeCached(store, CacheKeys.accounts, {
        for (final a in next.values) a.email: a.toJson(),
      }),
    );
    final saved = readCached<Map<String, LocalAccount>>(
      store,
      CacheKeys.accounts,
      (json) => {
        for (final e in (json! as Map).entries)
          e.key as String: LocalAccount.fromJson(
            (e.value as Map).cast<String, Object?>(),
          ),
      },
      const {},
    );
    return {demoEmail: demoAccount(), ...saved};
  }

  /// Membuat akun baru lalu langsung masuk. Akun baru belum terverifikasi.
  AuthError? register({
    required String name,
    required String email,
    required String password,
  }) {
    final key = normalizeEmail(email);
    if (state.containsKey(key)) return AuthError.emailTaken;
    final salt = newSalt();
    final account = LocalAccount(
      name: name.trim(),
      email: key,
      salt: salt,
      passwordHash: hashPassword(password, salt),
    );
    state = {...state, key: account};
    _open(account);
    return null;
  }

  /// Masuk ke akun yang sudah ada.
  AuthError? signIn({required String email, required String password}) {
    final account = state[normalizeEmail(email)];
    if (account == null) return AuthError.notRegistered;
    if (!account.checkPassword(password)) return AuthError.wrongPassword;
    _open(account);
    return null;
  }

  /// Dipanggil setelah halaman preferensi diisi atau dilewati, supaya
  /// halaman itu tidak muncul lagi di akun ini.
  void markPreferencesDone(String email) {
    final key = normalizeEmail(email);
    final account = state[key];
    if (account == null || account.preferencesDone) return;
    state = {...state, key: account.copyWith(preferencesDone: true)};
  }

  void rename(String email, String name) {
    final key = normalizeEmail(email);
    final account = state[key];
    if (account == null) return;
    state = {...state, key: account.copyWith(name: name)};
  }

  /// Menghapus akun. Akun contoh ada lagi saat app dibuka berikutnya.
  void remove(String email) =>
      state = {...state}..remove(normalizeEmail(email));

  bool preferencesDone(String email) =>
      state[normalizeEmail(email)]?.preferencesDone ?? true;

  void _open(LocalAccount a) => ref
      .read(sessionProvider.notifier)
      .signInEmail(name: a.name, email: a.email, newAccount: !a.emailVerified);
}

final accountsProvider =
    NotifierProvider<AccountsNotifier, Map<String, LocalAccount>>(
      AccountsNotifier.new,
    );
