import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';

/// Halaman berhenti di atas tombol HP.
///
/// HP dengan tiga tombol (kembali, home, aplikasi terakhir) menaruh tombolnya
/// di atas app. Area tombol itu diberi warna dasar halaman, dan halaman disusun
/// di atasnya, jadi tidak ada isi yang lewat atau tertutup di balik tombol.
///
/// Garis gestur Android dan garis Home iPhone tipis, jadi isi tetap lewat di
/// baliknya seperti app lain; ujung halaman memakai `ybScrollBottom`.
///
/// Pesan singkat (SnackBar) juga diatur di sini: di halaman bertombol bawah,
/// pesannya muncul di atas tombol itu, tidak menutupinya ([liftMessages]).
///
/// Dipasang sekali di router untuk semua halaman (`test/nav_area_test.dart`).
class YbNavArea extends StatefulWidget {
  const YbNavArea({super.key, required this.child, this.tabs = false});

  final Widget child;

  /// Layar dengan tab bar. Tab bar gaya Android mengisi area tombol dengan
  /// warnanya sendiri.
  final bool tabs;

  static const areaKey = ValueKey('area-tombol-hp');

  /// Tiga tombol tingginya 36 sampai 48 dp, garis gestur paling tinggi 24 dp.
  static const _minButtons = 32.0;

  /// Bar tombol setinggi [height] menempel di bawah halaman di sekitar
  /// [context]. Dipanggil setelah tata letak, bukan saat membangun halaman.
  static void liftMessages(BuildContext context, double height) =>
      context.findAncestorStateOfType<_YbNavAreaState>()?._setBar(height);

  @override
  State<YbNavArea> createState() => _YbNavAreaState();
}

class _YbNavAreaState extends State<YbNavArea> {
  Color? _tint;
  double _bar = 0;

  void _setTint(Color? color) {
    if (mounted && color != _tint) setState(() => _tint = color);
  }

  void _setBar(double height) {
    if (mounted && height != _bar) setState(() => _bar = height);
  }

  /// Tema halaman ini, dengan pesan singkat di atas bar tombolnya. Jarak aman
  /// di bawah layar sudah dihitung Scaffold, dan sudah termasuk tinggi barnya.
  ThemeData _theme(BuildContext context, double safeBottom) {
    final theme = Theme.of(context);
    if (_bar == 0) return theme;
    return theme.copyWith(
      snackBarTheme: theme.snackBarTheme.copyWith(
        insetPadding: EdgeInsets.fromLTRB(24, 0, 24, 12 + _bar - safeBottom),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final system = media.viewPadding.bottom;
    // Tombol HP bergantung pada HP-nya, bukan pada gaya app yang dipilih.
    final buttons =
        defaultTargetPlatform == TargetPlatform.android &&
        system >= YbNavArea._minButtons &&
        // Di dalam tab, inset bawah sudah setinggi tab bar yang menutupnya.
        media.padding.bottom <= system &&
        (!widget.tabs || ybIos);
    // Papan ketik ikut menutup area tombol: tingginya menyusut sampai nol.
    final height = buttons ? media.padding.bottom : 0.0;
    final color = _tint ?? YbColors.bg;
    // Selagi papan ketik terbuka, jarak aman itu tidak dihitung.
    final safe = buttons || media.viewInsets.bottom > 0 ? 0.0 : system;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: MediaQuery(
            data: buttons
                ? media.copyWith(
                    padding: media.padding.copyWith(bottom: 0),
                    viewPadding: media.viewPadding.copyWith(bottom: 0),
                  )
                : media,
            child: Theme(data: _theme(context, safe), child: widget.child),
          ),
        ),
        if (height > 0)
          AnnotatedRegion<SystemUiOverlayStyle>(
            value: ybOverlay(
              lightStatus: YbColors.isDark,
              lightNav:
                  ThemeData.estimateBrightnessForColor(color) ==
                  Brightness.dark,
            ),
            child: SizedBox(
              height: height,
              child: ColoredBox(key: YbNavArea.areaKey, color: color),
            ),
          ),
      ],
    );
  }
}

/// Warna area tombol HP untuk layar yang dasarnya bukan [YbColors.bg],
/// misalnya perkenalan paket yang biru malam.
class YbNavTint extends StatefulWidget {
  const YbNavTint({super.key, required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  State<YbNavTint> createState() => _YbNavTintState();
}

class _YbNavTintState extends State<YbNavTint> {
  _YbNavAreaState? _area;

  void _apply(Color? color) {
    final area = _area;
    WidgetsBinding.instance.addPostFrameCallback((_) => area?._setTint(color));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _area = context.findAncestorStateOfType<_YbNavAreaState>();
    _apply(widget.color);
  }

  @override
  void didUpdateWidget(YbNavTint old) {
    super.didUpdateWidget(old);
    _apply(widget.color);
  }

  @override
  void dispose() {
    _apply(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
