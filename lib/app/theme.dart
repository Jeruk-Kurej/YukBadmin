import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'light_page_turn.dart';
import 'platform.dart';
import 'slider_shapes.dart';

/// Satu set warna YukBadmin, mengikuti koleksi variabel "YukBadmin Warna v3"
/// di Figma (halaman Final Design v4). Ada versi terang dan gelap.
///
/// Nama lama dipertahankan supaya layar tidak perlu diubah satu per satu:
/// `ink` = text/primary, `muted` = text/secondary, `bg` = surface/page,
/// `surface` = surface/card, `line` = border/subtle, `primary` =
/// action/primary, `primarySoft`/`primaryDark` = selection/bg dan
/// selection/text, `night` = brand/hero.
class YbPalette {
  const YbPalette({
    required this.ink,
    required this.muted,
    required this.bg,
    required this.surface,
    required this.line,
    required this.edge,
    required this.quiet,
    required this.control,
    required this.primary,
    required this.onPrimary,
    required this.pressed,
    required this.primaryDark,
    required this.primarySoft,
    required this.accent,
    required this.accentSoft,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.error,
    required this.onError,
    required this.errorSoft,
    required this.pending,
    required this.pendingSoft,
    required this.night,
    required this.onNight,
  });

  final Color ink;
  final Color muted;
  final Color bg;
  final Color surface;
  final Color line;
  final Color edge;
  final Color quiet;
  final Color control;
  final Color primary;
  final Color onPrimary;
  final Color pressed;
  final Color primaryDark;
  final Color primarySoft;
  final Color accent;
  final Color accentSoft;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color error;
  final Color onError;
  final Color errorSoft;
  final Color pending;
  final Color pendingSoft;
  final Color night;
  final Color onNight;

  static const light = YbPalette(
    ink: Color(0xFF152334),
    muted: Color(0xFF5A6877),
    bg: Color(0xFFFCFCFA),
    surface: Color(0xFFFFFFFF),
    line: Color(0xFFE1E5E8),
    edge: Color(0xFFCBD3DA),
    quiet: Color(0xFFE3E8ED),
    control: Color(0xFF6A7888),
    primary: Color(0xFF1C4570),
    onPrimary: Color(0xFFFFFFFF),
    pressed: Color(0xFF163857),
    primaryDark: Color(0xFF1C4570),
    primarySoft: Color(0xFFE1ECF8),
    accent: Color(0xFFD5E88A),
    accentSoft: Color(0xFFEEF5D3),
    success: Color(0xFF1D6B4B),
    successSoft: Color(0xFFDDEFE3),
    warning: Color(0xFF7A4700),
    warningSoft: Color(0xFFFFF0CC),
    error: Color(0xFFA3282B),
    onError: Color(0xFFFFFFFF),
    errorSoft: Color(0xFFFBE6E4),
    pending: Color(0xFF415264),
    pendingSoft: Color(0xFFE6EAEE),
    night: Color(0xFF0D1D2E),
    onNight: Color(0xFFFFFFFF),
  );

  static const dark = YbPalette(
    ink: Color(0xFFF0F3F6),
    muted: Color(0xFFBCC8D4),
    bg: Color(0xFF101820),
    surface: Color(0xFF1C2835),
    line: Color(0xFF2C3846),
    edge: Color(0xFF3B4B5E),
    quiet: Color(0xFF2B394A),
    control: Color(0xFF8592A2),
    primary: Color(0xFFA9C8EF),
    onPrimary: Color(0xFF10263E),
    pressed: Color(0xFF93B9E6),
    primaryDark: Color(0xFFD6E7FA),
    primarySoft: Color(0xFF2C425C),
    accent: Color(0xFFD5E88A),
    accentSoft: Color(0xFF2B3520),
    success: Color(0xFF9CE5B3),
    successSoft: Color(0xFF173C2A),
    warning: Color(0xFFF4CB8B),
    warningSoft: Color(0xFF45351D),
    error: Color(0xFFFFB6B4),
    onError: Color(0xFF5C1114),
    errorSoft: Color(0xFF48252A),
    pending: Color(0xFFD0D9E6),
    pendingSoft: Color(0xFF303A49),
    night: Color(0xFF13283F),
    onNight: Color(0xFFF0F3F6),
  );
}

/// Token warna YukBadmin. Nilainya mengikuti tema yang sedang aktif
/// (lihat [YbColors.use]), jadi tidak bisa dipakai di dalam `const`.
abstract final class YbColors {
  static YbPalette _palette = YbPalette.light;

  /// Mengganti palet aktif. Dipanggil `YukBadminApp` saat tema berubah.
  static void use(Brightness brightness) => _palette =
      brightness == Brightness.dark ? YbPalette.dark : YbPalette.light;

  static bool get isDark => identical(_palette, YbPalette.dark);

  static Color get ink => _palette.ink;
  static Color get muted => _palette.muted;
  static Color get bg => _palette.bg;
  static Color get surface => _palette.surface;
  static Color get line => _palette.line;

  /// Tepi tipis kartu dan kolom isian.
  static Color get edge => _palette.edge;

  /// Isi tombol kedua dan kontrol abu-abu yang tenang.
  static Color get quiet => _palette.quiet;

  /// Garis kontrol yang perlu terlihat jelas, misalnya radio dan kotak centang.
  static Color get control => _palette.control;
  static Color get primary => _palette.primary;

  /// Teks dan ikon di atas [primary].
  static Color get onPrimary => _palette.onPrimary;
  static Color get pressed => _palette.pressed;
  static Color get primaryDark => _palette.primaryDark;
  static Color get primarySoft => _palette.primarySoft;
  static Color get accent => _palette.accent;
  static Color get accentSoft => _palette.accentSoft;
  static Color get success => _palette.success;
  static Color get successSoft => _palette.successSoft;
  static Color get warning => _palette.warning;
  static Color get warningSoft => _palette.warningSoft;
  static Color get error => _palette.error;
  static Color get errorSoft => _palette.errorSoft;
  static Color get pending => _palette.pending;
  static Color get pendingSoft => _palette.pendingSoft;

  /// Latar biru tua yang tetap gelap di kedua tema, misalnya hero dashboard.
  static Color get night => _palette.night;

  /// Teks di atas [night].
  static Color get onNight => _palette.onNight;
  static Color get onError => _palette.onError;

  /// Teks di atas warna aksen hijau limau. Tetap gelap di kedua tema.
  static const onAccent = Color(0xFF0D1D2E);
}

/// Warna tetap merek (Final Design V5): sama di tema terang dan gelap.
abstract final class YbBrand {
  /// Biru malam yang sedikit lebih terang, untuk chip dan kartu di atas hero.
  static const nightRaised = Color(0xFF23374C);

  /// Kotak gelap bertulisan limau di atas kertas, misalnya tanggal dan nomor.
  static Color get chipNight => YbColors.isDark ? nightRaised : YbColors.night;

  /// Wajah yang belum menjawab, lalu yang tidak ikut, di atas biru malam.
  static const nightPending = Color(0xFF2F4459);
  static const nightOut = Color(0xFF1B2E42);
  static const nightOutInk = Color(0xFF8FA2B5);

  /// Garis tegak dan pemisah di atas biru malam.
  static const nightLine = Color(0xFF34506B);

  /// Cahaya biru samar di pojok hero.
  static const nightGlow = Color(0xFF1C4570);

  /// Bulu shuttlecock di logo, dari atas ke bawah setelah bulu biru malam.
  static const featherBlue = Color(0xFF2F5C9E);
  static const featherBlueLight = Color(0xFF4A78BD);
  static const featherLime = Color(0xFFC6DC6E);

  /// Titik cetak di panel limau, sedikit lebih tua dari limau.
  static const limeDot = Color(0xFFB4CA5E);

  /// Tulisan kedua di atas biru malam.
  static const nightMuted = Color(0xFF9FB2C6);

  /// Lantai lapangan hijau di layar kosong dan sampul.
  static const court = Color(0xFF1D6B4B);
  static const courtDeep = Color(0xFF174D3E);
  static const courtBright = Color(0xFF2A8468);

  /// Biru muda di gambar dan lingkaran wajah.
  static const sky = Color(0xFFA9C8F2);

  /// Lingkaran tombol di atas foto.
  static const onPhoto = Color(0xAA0D1D2E);

  /// Latar di belakang balon chat.
  static Color get chat =>
      YbColors.isDark ? nightRaised : const Color(0xFFE6EBE3);

  /// Nomor langkah dan huruf level di atas latar terang.
  static Color get step => YbColors.isDark ? YbColors.accent : court;

  /// Poster bawaan lomba yang belum punya gambar.
  static const poster = Color(0xFF152B5E);
  static const posterLight = Color(0xFF22428A);
  static const posterGold = Color(0xFFE6B94A);

  /// Titik tanda ada yang baru.
  static const news = Color(0xFF3E8BE0);

  /// Kotak inisial PB, lomba, dan toko di daftar admin, beserta hurufnya.
  static Color get mark =>
      YbColors.isDark ? nightRaised : const Color(0xFFD9E3EC);
  static Color get markInk => YbColors.ink;

  /// Batang di tepi kartu iuran yang telat.
  static const dueBar = Color(0xFFF2B431);

  /// Kuning penanda member insidental (tepi stiker dan kartu PB).
  static const amber = Color(0xFFE3A008);

  /// Kartu tagihan yang lewat batas bayar, beserta titik cetaknya. Sama di
  /// mode terang dan gelap, seperti [YbColors.accent].
  static const dueLate = Color(0xFFFFD36B);
  static const dueLateDot = Color(0xFFEDB93F);
  static const dueVeryLate = Color(0xFFA3282B);
  static const dueVeryLateDot = Color(0xFF85242A);

  /// Bulu biru versi logo di atas latar biru malam.
  static const featherBlueOnDark = Color(0xFF7FA6DD);
  static const featherBlueLightOnDark = Color(0xFFA9C8EF);
}

/// Warna grafik: dua deret yang tetap beda bagi yang buta warna, di atas kartu
/// terang maupun gelap. Bukan warna status, jadi tidak berarti baik atau buruk.
abstract final class YbChart {
  static Color get first =>
      YbColors.isDark ? const Color(0xFF5B93D6) : const Color(0xFF1C4570);
  static Color get second =>
      YbColors.isDark ? const Color(0xFFD9982F) : const Color(0xFFD08A1E);
}

/// Warna tombol "Masuk dengan Google" menurut pedoman merek Google
/// (Sign in with Google branding guidelines). Tidak boleh diganti warna app.
abstract final class GoogleBrand {
  static const blue = Color(0xFF4285F4);
  static const red = Color(0xFFEA4335);
  static const yellow = Color(0xFFFBBC05);
  static const green = Color(0xFF34A853);

  static Color get fill =>
      YbColors.isDark ? const Color(0xFF131314) : const Color(0xFFFFFFFF);
  static Color get stroke =>
      YbColors.isDark ? const Color(0xFF8E918F) : const Color(0xFF747775);
  static Color get text =>
      YbColors.isDark ? const Color(0xFFE3E3E3) : const Color(0xFF1F1F1F);
}

/// Kedalaman kartu. Kartu biasa bertepi tipis ([hairline]) tanpa bayangan. Tepi
/// biru malam ([popEdge]) hanya untuk yang perlu ditindak, dan bayangan padat
/// ([pop]) hanya untuk satu sorotan utama.
abstract final class YbDepth {
  /// Tepi tipis kartu dan kolom isian.
  static BorderSide get hairline => BorderSide(color: YbColors.edge, width: 1);

  /// Tepi dan bayangan tegas kartu "pop": biru malam di mode terang. Di mode
  /// gelap warna gelap tenggelam di latar, jadi dibalik: abu-biru terang,
  /// seperti stiker berpotongan putih di atas kertas gelap.
  static Color get popEdge =>
      YbColors.isDark ? const Color(0xFF8394AA) : YbPalette.light.night;

  /// Tepi pilihan yang belum dipilih. Di mode gelap garis rambut hampir
  /// hilang, jadi dibuat sedikit lebih terang.
  static Color get choiceEdge =>
      YbColors.isDark ? const Color(0xFF4E6178) : YbColors.edge;

  /// Kartu sorotan bergaya stiker: isi berwarna, garis tepi tegas, dan
  /// bayangan padat bergeser ke kanan bawah. Dipakai hemat (satu atau dua
  /// kartu per layar) supaya tetap jadi sorotan.
  ///
  /// Varian dengan tema yang sama: [circle] untuk lencana dan cap bulat,
  /// [offset] lebih kecil untuk elemen kecil, [radius] untuk sudut lain.
  static BoxDecoration pop(
    Color fill, {
    bool circle = false,
    double radius = YbRadius.lg,
    Offset offset = const Offset(0, 4),
  }) => BoxDecoration(
    color: fill,
    shape: circle ? BoxShape.circle : BoxShape.rectangle,
    borderRadius: circle ? null : BorderRadius.circular(radius),
    border: Border.all(color: popEdge, width: 1.5),
    boxShadow: [BoxShadow(color: popEdge, offset: offset)],
  );
}

abstract final class YbRadius {
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;

  /// Sudut atas lembar bawah dan dialog.
  static const sheet = 22.0;
  static const pill = 999.0;

  /// Sudut tombol.
  static const button = 12.0;
}

/// Latar bilah yang melayang di atas isi (bilah judul ringkas, tab bar, dan
/// bar tombol bawah). iOS: kaca buram. Android: warna penuh tanpa buram.
abstract final class YbGlass {
  /// Kekuatan buram latar di balik kaca.
  static const blur = 24.0;

  /// Isi kaca: di iOS tembus pandang, jadi isi di bawahnya samar terlihat.
  /// Tidak lebih bening dari 88 %, supaya nama tab dan judul tetap terbaca
  /// walau kartu biru malam atau foto gelap lewat di belakangnya.
  static Color get fill =>
      ybIos ? YbColors.surface.withValues(alpha: 0.88) : YbColors.surface;

  /// Membungkus bilah dengan latar buram di iOS; di Android [child] apa
  /// adanya.
  static Widget blurred({required Widget child}) => ybIos
      ? ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: child,
          ),
        )
      : child;

  /// Garis tipis di tepi kaca.
  static Color get edge => YbColors.line.withValues(alpha: 0.6);
}

/// Nama keluarga font yang dibundel di `assets/fonts` (lihat `pubspec.yaml`).
abstract final class YbFonts {
  /// Judul: berkarakter, sedikit sporty.
  static const judul = 'Bricolage Grotesque';

  /// Isi dan teks Material: mudah dibaca, buatan desainer Indonesia.
  static const isi = 'Plus Jakarta Sans';

  /// Angka besar seperti papan skor: sempit dan tegas.
  static const skor = 'Barlow Condensed';
}

/// Font variabel: ketebalan dipilih lewat sumbu `wght`. Tanpa ini Flutter
/// selalu menggambar ketebalan bawaan berkas (400) dan menebalkan palsu.
/// Bricolage juga punya sumbu `opsz` (ukuran optik) yang diikutkan ukuran
/// teks supaya judul besar tampil lebih rapat dan tegas.
TextStyle _font(
  String family, {
  required double size,
  required FontWeight weight,
  required Color color,
  double? height,
  double? letterSpacing,
  double? wordSpacing,
  List<FontFeature>? fontFeatures,
}) => TextStyle(
  fontFamily: family,
  fontSize: size,
  fontWeight: weight,
  fontVariations: [
    FontVariation.weight(weight.value.toDouble()),
    if (family == YbFonts.judul)
      FontVariation('opsz', size.clamp(12, 96).toDouble()),
  ],
  color: color,
  height: height,
  letterSpacing: letterSpacing,
  wordSpacing: wordSpacing,
  fontFeatures: fontFeatures,
);

/// Tambahkan sumbu `wght` yang cocok dengan `fontWeight` gaya Material.
TextStyle? _withWeightAxis(TextStyle? s) => s?.copyWith(
  fontVariations: [
    FontVariation.weight((s.fontWeight ?? FontWeight.w400).value.toDouble()),
  ],
);

/// Gaya teks. Judul memakai Bricolage Grotesque, isi Plus Jakarta Sans, dan
/// angka besar Barlow Condensed dengan angka tabular.
abstract final class YbText {
  /// Judul. 32 untuk judul layar, 20 untuk judul seksi, 17 untuk judul kartu.
  static TextStyle display({
    double size = 28,
    Color? color,
    double height = 1.15,
  }) => _font(
    YbFonts.judul,
    size: size,
    weight: FontWeight.w700,
    color: color ?? YbColors.ink,
    height: height,
    letterSpacing: size >= 24 ? -0.4 : -0.1,
  );

  /// Angka besar, misalnya "19.00–22.00" atau "Rp150.000".
  static TextStyle score({double size = 32, Color? color}) => _font(
    YbFonts.skor,
    size: size,
    weight: FontWeight.w700,
    color: color ?? YbColors.ink,
    height: 1.05,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  /// Judul besar: judul layar tab, judul hero, dan nama PB.
  static TextStyle hero({
    double size = 34,
    Color? color,
    double height = 1.12,
  }) => _font(
    YbFonts.judul,
    size: size,
    weight: FontWeight.w700,
    color: color ?? YbColors.ink,
    height: height,
    letterSpacing: -0.4,
  );

  static TextStyle body({
    double size = 15,
    Color? color,
    FontWeight weight = FontWeight.w400,
    double height = 1.45,
  }) => _font(
    YbFonts.isi,
    size: size,
    weight: weight,
    color: color ?? YbColors.ink,
    height: height,
    // Spasi bawaan hurufnya sempit, katanya jadi berdempetan.
    wordSpacing: size * 0.06,
  );

  static TextStyle label({Color? color}) =>
      body(size: 13, color: color ?? YbColors.muted);
}

/// Tulisan tombol yang turun baris tetap di tengah tombolnya.
Widget _centeredLabel(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) => DefaultTextStyle.merge(
  textAlign: TextAlign.center,
  child: _roomyLabel(context, states, child),
);

/// Ruang di atas dan bawah tulisan tombol saat huruf HP dibesarkan. Tombol
/// bawaan Material tidak punya, jadi tulisan dua baris menempel ke tepinya.
Widget _roomyLabel(BuildContext context, Set<WidgetState> _, Widget? child) {
  final label = child ?? const SizedBox.shrink();
  if (MediaQuery.textScalerOf(context).scale(15) < 20) return label;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: label,
  );
}

/// Membangun tema dari palet yang sedang aktif di [YbColors].
ThemeData buildYbTheme() {
  final dark = YbColors.isDark;
  final base = ThemeData(
    useMaterial3: true,
    platform: ybPlatform,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      brightness: dark ? Brightness.dark : Brightness.light,
      seedColor: YbColors.primary,
      primary: YbColors.primary,
      onPrimary: YbColors.onPrimary,
      secondary: YbColors.primary,
      surface: YbColors.surface,
      onSurface: YbColors.ink,
      error: YbColors.error,
      onError: YbColors.onError,
    ),
    scaffoldBackgroundColor: YbColors.bg,
    // iOS: tanpa riak tinta, saat ditekan cukup redup sebentar. Android: riak
    // bawaan Material (null).
    splashFactory: ybIos ? NoSplash.splashFactory : null,
    splashColor: ybIos ? null : YbColors.ink.withValues(alpha: 0.10),
    highlightColor: YbColors.ink.withValues(alpha: ybIos ? 0.06 : 0.04),
    hoverColor: YbColors.ink.withValues(alpha: 0.04),
    // Terlihat hanya saat memakai papan ketik fisik atau pengendali lain.
    focusColor: YbColors.ink.withValues(alpha: 0.12),
    // iOS: halaman baru masuk dari kanan dan bisa digeser dari tepi kiri.
    // Android: transisi Android dengan gestur kembali prediktif. Android lama
    // belum punya gestur itu dan memakai gerak yang lebih ringan.
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final p in TargetPlatform.values)
          p: p == TargetPlatform.iOS || p == TargetPlatform.macOS
              ? const CupertinoPageTransitionsBuilder()
              : ybOldAndroid
              ? const YbLightPageTurn()
              : PredictiveBackPageTransitionsBuilder(
                  fallbackColor: YbColors.bg,
                ),
      },
    ),
  );

  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(YbRadius.md),
        borderSide: BorderSide(color: color, width: width),
      );

  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(YbRadius.button),
  );

  final text = base.textTheme.apply(
    fontFamily: YbFonts.isi,
    bodyColor: YbColors.ink,
    displayColor: YbColors.ink,
  );

  return base.copyWith(
    // Teks Material bawaan (pemilih tanggal, SnackBar, kolom tanpa gaya) juga
    // butuh sumbu wght supaya ketebalannya benar.
    textTheme: text.copyWith(
      displayLarge: _withWeightAxis(text.displayLarge),
      displayMedium: _withWeightAxis(text.displayMedium),
      displaySmall: _withWeightAxis(text.displaySmall),
      headlineLarge: _withWeightAxis(text.headlineLarge),
      headlineMedium: _withWeightAxis(text.headlineMedium),
      headlineSmall: _withWeightAxis(text.headlineSmall),
      titleLarge: _withWeightAxis(text.titleLarge),
      titleMedium: _withWeightAxis(text.titleMedium),
      titleSmall: _withWeightAxis(text.titleSmall),
      bodyLarge: _withWeightAxis(text.bodyLarge),
      bodyMedium: _withWeightAxis(text.bodyMedium),
      bodySmall: _withWeightAxis(text.bodySmall),
      labelLarge: _withWeightAxis(text.labelLarge),
      labelMedium: _withWeightAxis(text.labelMedium),
      labelSmall: _withWeightAxis(text.labelSmall),
    ),
    dividerColor: YbColors.line,
    dividerTheme: DividerThemeData(color: YbColors.line, thickness: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: YbColors.surface,
      hintStyle: YbText.body(color: YbColors.muted),
      // Pesan salah ditulis utuh, tidak dipotong di ujung baris.
      errorMaxLines: 3,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: border(YbDepth.choiceEdge),
      enabledBorder: border(YbDepth.choiceEdge),
      // Saat diisi, kolom tampil seperti stiker: tepi tegas dan bayangan
      // padat kecil, senada dengan kartu stiker.
      focusedBorder: YbStickerInputBorder(
        borderRadius: BorderRadius.circular(YbRadius.md),
        borderSide: BorderSide(color: YbDepth.popEdge, width: 1.5),
        shadowColor: YbDepth.popEdge,
        // Tanpa bayangan: bayangan padat hanya untuk sorotan utama.
        shadowOffset: Offset.zero,
      ),
      errorBorder: border(YbColors.error),
      focusedErrorBorder: border(YbColors.error, 1.5),
      errorStyle: YbText.body(size: 13, color: YbColors.error),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: YbColors.accent,
        foregroundColor: YbColors.onAccent,
        disabledBackgroundColor: YbColors.quiet,
        disabledForegroundColor: YbColors.muted,
        minimumSize: const Size.fromHeight(50),
        shape: buttonShape,
        textStyle: YbText.body(size: 15, weight: FontWeight.w700),
        foregroundBuilder: _centeredLabel,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: YbColors.ink,
        backgroundColor: YbColors.quiet,
        disabledBackgroundColor: YbColors.quiet,
        disabledForegroundColor: YbColors.muted,
        minimumSize: const Size(0, 44),
        side: BorderSide.none,
        shape: buttonShape,
        textStyle: YbText.body(size: 15, weight: FontWeight.w700),
        foregroundBuilder: _centeredLabel,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: YbColors.primary,
        textStyle: YbText.body(size: 15, weight: FontWeight.w600),
        // Bentuk pil memotong huruf pertama dan terakhir kalau tombolnya
        // tanpa jarak tepi.
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(YbRadius.md),
        ),
        foregroundBuilder: _roomyLabel,
      ),
    ),
    sliderTheme: ybSliderTheme(),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: YbColors.primary),
    // Sakelar Material, dipakai di Android ([YbSwitch]).
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.selected) ? YbColors.surface : Colors.white,
      ),
      // Ikon kosong: bulatannya tetap sama besar saat mati dan menyala.
      thumbIcon: const WidgetStatePropertyAll(Icon(null)),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? YbColors.success
            : YbColors.isDark
            ? YbColors.control
            : const Color(0xFFA9B4BF),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    // Tab bar Android. Penanda aktif biru lembut, bukan limau.
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: YbColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      indicatorColor: YbColors.primarySoft,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: 24,
          color: s.contains(WidgetState.selected)
              ? YbColors.primaryDark
              : YbColors.muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => YbText.body(
          size: 12,
          height: 1.2,
          weight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: s.contains(WidgetState.selected)
              ? YbColors.primaryDark
              : YbColors.muted,
        ),
      ),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: YbColors.surface,
      dialBackgroundColor: YbColors.bg,
      dialHandColor: YbColors.primary,
      dialTextColor: WidgetStateColor.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? YbColors.onPrimary
            : YbColors.ink,
      ),
      hourMinuteColor: WidgetStateColor.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? YbColors.primarySoft
            : YbColors.bg,
      ),
      hourMinuteTextColor: WidgetStateColor.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? YbColors.primaryDark
            : YbColors.ink,
      ),
      entryModeIconColor: YbColors.muted,
      helpTextStyle: YbText.body(size: 14, weight: FontWeight.w600),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? YbColors.primary
            : Colors.transparent,
      ),
      checkColor: WidgetStatePropertyAll(YbColors.onPrimary),
      side: BorderSide(color: YbColors.control, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? YbColors.primary
            : YbColors.control,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: YbColors.bg,
      surfaceTintColor: Colors.transparent,
      showDragHandle: false,
      dragHandleColor: YbColors.edge,
      dragHandleSize: const Size(40, 4),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(YbRadius.sheet),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: YbColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ybIos ? YbRadius.sheet : 24),
      ),
      titleTextStyle: YbText.display(size: 20),
      contentTextStyle: YbText.body(color: YbColors.muted),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: YbColors.night,
      contentTextStyle: YbText.body(color: YbColors.onNight),
      actionTextColor: YbColors.accent,
      // Kapsul kecil mengambang seperti pemberitahuan singkat di iOS.
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(YbRadius.lg),
      ),
    ),
  );
}

/// Tepi kolom isian bergaya stiker: [OutlineInputBorder] dengan bayangan
/// padat tanpa blur yang digeser [shadowOffset]. Bayangan hanya dilukis di
/// luar kolom supaya isian kolom tetap bersih.
class YbStickerInputBorder extends OutlineInputBorder {
  const YbStickerInputBorder({
    super.borderSide,
    super.borderRadius,
    required this.shadowColor,
    this.shadowOffset = const Offset(2, 3),
  });

  final Color shadowColor;
  final Offset shadowOffset;

  @override
  YbStickerInputBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) => YbStickerInputBorder(
    borderSide: borderSide ?? this.borderSide,
    borderRadius: borderRadius ?? this.borderRadius,
    shadowColor: shadowColor,
    shadowOffset: shadowOffset,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is OutlineInputBorder) {
      return YbStickerInputBorder(
        borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
        borderRadius: BorderRadius.lerp(a.borderRadius, borderRadius, t)!,
        shadowColor: shadowColor,
        shadowOffset: Offset.lerp(
          a is YbStickerInputBorder ? a.shadowOffset : Offset.zero,
          shadowOffset,
          t,
        )!,
      );
    }
    return super.lerpFrom(a, t);
  }

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    if (shadowOffset != Offset.zero) {
      final outer = borderRadius.toRRect(rect);
      canvas.drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRRect(outer.shift(shadowOffset)),
          Path()..addRRect(outer),
        ),
        Paint()..color = shadowColor,
      );
    }
    super.paint(
      canvas,
      rect,
      gapStart: gapStart,
      gapExtent: gapExtent,
      gapPercentage: gapPercentage,
      textDirection: textDirection,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is YbStickerInputBorder &&
      super == other &&
      other.shadowColor == shadowColor &&
      other.shadowOffset == shadowOffset;

  @override
  int get hashCode => Object.hash(super.hashCode, shadowColor, shadowOffset);
}

/// Gaya tombol selain tombol utama limau ([FilledButton] biasa) dan tombol
/// kedua abu-abu ([OutlinedButton] biasa).
abstract final class YbButtons {
  /// Tindakan di dalam isi halaman: biru, supaya limau tetap satu per layar.
  static ButtonStyle get blue => FilledButton.styleFrom(
    backgroundColor: YbColors.primary,
    foregroundColor: YbColors.onPrimary,
  );

  /// Tombol gelap di atas kuning atau limau.
  static ButtonStyle get night => FilledButton.styleFrom(
    backgroundColor: YbColors.onAccent,
    foregroundColor: Colors.white,
  );

  /// Tombol kedua di atas biru malam.
  static ButtonStyle get onNight => FilledButton.styleFrom(
    backgroundColor: YbBrand.nightRaised,
    foregroundColor: Colors.white,
  );

  /// Menghapus: merah muda, tulisannya merah.
  static ButtonStyle get danger => FilledButton.styleFrom(
    backgroundColor: YbColors.errorSoft,
    foregroundColor: YbColors.error,
  );

  /// Tombol pendek di ujung baris. Gabungkan: `YbButtons.blue.merge(YbButtons.small)`.
  static ButtonStyle get small => ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(64, 40)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18)),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    textStyle: WidgetStatePropertyAll(
      YbText.body(size: 14, weight: FontWeight.w700),
    ),
  );
}
