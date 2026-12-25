import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import 'motion.dart' show YbMotion;

/// Tombol kembali Android di layar tab: dari tab lain ke tab pertama dulu,
/// lalu keluar app. Halaman yang ditumpuk di dalam tab (misalnya peta) tetap
/// ditutup lebih dulu.
class YbTabBack extends StatelessWidget {
  const YbTabBack({super.key, required this.shell, required this.child});

  final StatefulNavigationShell shell;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: shell.currentIndex == 0,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) shell.goBranch(0);
    },
    child: child,
  );
}

/// Isi tab yang memudar masuk singkat saat berpindah tab, supaya pergantiannya
/// tidak terasa meloncat. Halaman dan posisi gulirnya tetap.
class YbTabFade extends StatelessWidget {
  const YbTabFade({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) => YbFresh(
    on: index,
    child: YbFreshRow(child: child),
  );
}

/// Daftar yang isinya berganti karena [on] berganti, misalnya kategori atau
/// nomor halaman. Isi barunya memudar masuk singkat, supaya tidak terasa
/// meloncat; yang di atasnya (kepala, pilihan) tetap diam.
///
/// Bungkus seluruh daftarnya dengan ini, lalu tiap baris yang ikut berganti
/// dengan [YbFreshRow]. Baris yang baru terlihat saat digulir tidak memudar.
class YbFresh extends StatefulWidget {
  const YbFresh({super.key, required this.on, required this.child});

  final Object? on;
  final Widget child;

  @override
  State<YbFresh> createState() => _YbFreshState();
}

class _YbFreshState extends State<YbFresh> with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(
    vsync: this,
    duration: YbMotion.enter,
    value: 1,
  );
  late final _shown = CurvedAnimation(parent: _fade, curve: YbMotion.curve);

  @override
  void didUpdateWidget(YbFresh old) {
    super.didUpdateWidget(old);
    if (old.on != widget.on && !MediaQuery.disableAnimationsOf(context)) {
      _fade.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _FreshScope(shown: _shown, child: widget.child);
}

class _FreshScope extends InheritedWidget {
  const _FreshScope({required this.shown, required super.child});

  final Animation<double> shown;

  @override
  bool updateShouldNotify(_FreshScope old) => old.shown != shown;
}

/// Satu baris yang isinya ikut berganti (lihat [YbFresh]).
class YbFreshRow extends StatelessWidget {
  const YbFreshRow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_FreshScope>();
    if (scope == null) return child;
    return CustomPaint(
      foregroundPainter: YbTabCover(
        shown: scope.shown,
        color: YbColors.bg,
        // Bayangan padat kartu sedikit melewati tempatnya.
        spill: 6,
      ),
      child: RepaintBoundary(child: child),
    );
  }
}

/// Warna latar yang menipis di atas isi tab. Hasilnya sama dengan isi yang
/// memudar masuk, tapi tanpa lapisan selayar penuh yang berat untuk HP lama.
class YbTabCover extends CustomPainter {
  YbTabCover({required this.shown, required this.color, this.spill = 0})
    : super(repaint: shown);

  /// 0 = isinya belum terlihat, 1 = terlihat penuh.
  final Animation<double> shown;
  final Color color;

  /// Kelebihan tutupnya di kanan dan bawah.
  final double spill;

  @override
  void paint(Canvas canvas, Size size) {
    if (shown.value >= 1) return;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width + spill, size.height + spill),
      Paint()..color = color.withValues(alpha: 1 - shown.value),
    );
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(YbTabCover old) =>
      old.shown != shown || old.color != color;
}
