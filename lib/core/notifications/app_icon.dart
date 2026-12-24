import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Jalur ke bagian Android app (AppActivity.kt).
const phoneChannel = MethodChannel('yukbadmin/hp');

/// Tahap ikon app menurut lama iuran lewat batas bayar: nota di samping logo
/// yang tersulut, terbakar, lalu membeku.
///
/// Yang memakainya adalah Android (Mood.kt), karena ikon harus tetap berubah
/// walau app tertutup. Aturan yang sama ditulis di sini supaya bisa dites;
/// test/app_icon_test.dart membandingkan keduanya.
enum AppMood {
  normal(0),
  mohon(1),
  curiga(3),
  marah(7),
  retak(14),
  beku(30);

  const AppMood(this.fromDay);

  /// Mulai dipakai setelah telat sekian hari.
  final int fromDay;

  /// [unpaidSince]: tanggal batas bayar terlama yang sudah lewat, pukul 00.00.
  /// Null kalau tidak ada yang telat.
  static AppMood of(DateTime? unpaidSince, DateTime now) {
    if (unpaidSince == null) return normal;
    final days = now.difference(unpaidSince).inDays;
    return values.lastWhere((m) => days >= m.fromDay, orElse: () => normal);
  }
}

/// Memberi tahu HP tentang tagihan akun yang masuk, untuk ekspresi ikon app
/// dan pengingat iuran yang datang saat app tertutup.
abstract interface class AppIcon {
  /// Akun yang sedang masuk. Null mengembalikan ikon biasa dan menghentikan
  /// pengingat iuran di HP ini.
  Future<void> setAccount(String? account);

  /// Tanggal batas bayar terlama yang sudah lewat, null kalau tidak ada yang
  /// telat.
  Future<void> setUnpaidSince(DateTime? since);
}

/// Hanya Android. Di iPhone sengaja tidak ada: iOS menampilkan peringatan
/// setiap kali ikon app diganti, dan itu mengganggu kalau sering berubah.
class AndroidAppIcon implements AppIcon {
  const AndroidAppIcon._();

  /// Null di selain Android, supaya pemakainya tidak melakukan apa pun.
  static AndroidAppIcon? create() =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const AndroidAppIcon._()
      : null;

  @override
  Future<void> setAccount(String? account) => _send('account', account);

  @override
  Future<void> setUnpaidSince(DateTime? since) =>
      _send('unpaid', since?.millisecondsSinceEpoch);

  Future<void> _send(String method, Object? value) async {
    try {
      await phoneChannel.invokeMethod<void>(method, value);
    } catch (error) {
      debugPrint('Ikon app tidak bisa diperbarui: $error');
    }
  }
}

/// Null kalau ikon tidak bisa berubah (tes, mode lokal, iPhone). Diisi di
/// `main`.
final appIconProvider = Provider<AppIcon?>((ref) => null);
