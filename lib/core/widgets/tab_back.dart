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
class YbTabFade extends StatefulWidget {
  const YbTabFade({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<YbTabFade> createState() => _YbTabFadeState();
}

class _YbTabFadeState extends State<YbTabFade>
    with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(
    vsync: this,
    duration: YbMotion.enter,
    value: 1,
  );
  late final _opacity = CurvedAnimation(parent: _fade, curve: YbMotion.curve);

  @override
  void didUpdateWidget(YbTabFade old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !MediaQuery.disableAnimationsOf(context)) {
      _fade.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _opacity.dispose();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: YbTabCover(shown: _opacity, color: YbColors.bg),
    child: RepaintBoundary(child: widget.child),
  );
}

/// Warna latar yang menipis di atas isi tab. Hasilnya sama dengan isi yang
/// memudar masuk, tapi tanpa lapisan selayar penuh yang berat untuk HP lama.
class YbTabCover extends CustomPainter {
  YbTabCover({required this.shown, required this.color})
    : super(repaint: shown);

  /// 0 = isinya belum terlihat, 1 = terlihat penuh.
  final Animation<double> shown;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (shown.value >= 1) return;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = color.withValues(alpha: 1 - shown.value),
    );
  }

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(YbTabCover old) =>
      old.shown != shown || old.color != color;
}
