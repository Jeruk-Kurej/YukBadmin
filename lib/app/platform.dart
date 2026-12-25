import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Penentu gaya app. iPhone mengikuti Apple HIG, Android mengikuti Material 3.
/// Warna, font, hero, tiket, dan kartu tetap sama di keduanya; yang berbeda
/// hanya kontrol sistem dan cara berpindah halaman (docs/DESIGN.md, "Dua gaya
/// platform").
///
/// Admin bisa memilih gayanya sendiri ([ybUseLook]). Untuk hal yang bergantung
/// pada HP sebenarnya (pembayaran, login Google, kanal native), pakai
/// `defaultTargetPlatform`, bukan ini.
bool get ybIos => switch (_look) {
  YbLook.ios => true,
  YbLook.android => false,
  YbLook.system =>
    defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS,
};

/// Pilihan gaya app: ikuti HP, selalu iOS, atau selalu Android.
enum YbLook { system, ios, android }

var _look = YbLook.system;

/// Mengganti gaya app. Hanya dipanggil dari akar app, yang lalu membangun ulang
/// semuanya.
void ybUseLook(YbLook look) => _look = look;

/// Platform untuk tema: transisi halaman, cara menggulir, dan menu teks.
TargetPlatform get ybPlatform => switch (_look) {
  YbLook.ios => TargetPlatform.iOS,
  YbLook.android => TargetPlatform.android,
  YbLook.system => defaultTargetPlatform,
};

/// Android 13 ke bawah. HP-nya biasanya lebih tua, jadi perpindahan halamannya
/// memakai gerak yang lebih ringan. Diisi sekali di `main`.
var ybOldAndroid = false;

/// Area sentuh minimal: 44 pt di iOS, 48 dp di Android.
double get ybMinTap => ybIos ? 44 : 48;

/// Ikon kembali sesuai platform.
IconData get ybBackIcon =>
    ybIos ? CupertinoIcons.back : Icons.arrow_back_rounded;

/// Ikon tombol menu lainnya: tiga titik mendatar di iPhone, tegak di Android.
IconData get ybMoreIcon =>
    ybIos ? CupertinoIcons.ellipsis : Icons.more_vert_rounded;

/// Warna ikon bilah status dan bilah navigasi Android. Bilah navigasi selalu
/// tembus pandang dan ikonnya kontras dengan latar di bawahnya.
///
/// [lightStatus] true: jam dan baterai putih, untuk kepala layar gelap.
/// [lightNav] true: tombol navigasi putih, untuk dasar layar gelap.
SystemUiOverlayStyle ybOverlay({
  required bool lightStatus,
  required bool lightNav,
}) => SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: lightStatus ? Brightness.light : Brightness.dark,
  // Dibaca iOS: kecerahan latar bilah status, kebalikan warna ikonnya.
  statusBarBrightness: lightStatus ? Brightness.dark : Brightness.light,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarIconBrightness: lightNav
      ? Brightness.light
      : Brightness.dark,
  // Tanpa ini Android 10 ke atas menambah lapisan buram sendiri di balik tiga
  // tombol, sehingga warnanya beda dengan halaman (lihat YbNavArea).
  systemNavigationBarContrastEnforced: false,
);
