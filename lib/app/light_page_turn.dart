import 'package:flutter/material.dart';

import '../core/widgets/idle_motion.dart' show YbCovered;
import 'theme.dart';

/// Perpindahan halaman untuk Android 13 ke bawah, yang belum punya gestur
/// kembali prediktif. Geraknya sama dengan Android terbaru: halaman lama
/// bergeser dan menghilang, lalu halaman baru masuk dari samping.
///
/// Bawaannya membuat dua halaman penuh tembus pandang bersamaan, dan itu berat
/// untuk HP lama. Di sini yang digambar selalu satu halaman saja, dengan warna
/// latar yang menipis di atasnya.
class YbLightPageTurn extends PageTransitionsBuilder {
  const YbLightPageTurn();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => _turn(
    animation,
    side: 1,
    // Halaman ini bergeser ke kiri saat ada halaman lain di atasnya.
    child: _turn(
      ReverseAnimation(secondaryAnimation),
      side: -1,
      below: true,
      child: child,
    ),
  );

  static Widget _turn(
    Animation<double> animation, {
    required double side,
    bool below = false,
    required Widget child,
  }) => DualTransitionBuilder(
    animation: animation,
    forwardBuilder: (_, progress, child) =>
        _Turn(progress, side: side, coming: true, below: below, child: child!),
    reverseBuilder: (_, progress, child) =>
        _Turn(progress, side: side, coming: false, below: below, child: child!),
    child: child,
  );
}

/// Satu halaman yang sedang datang atau pergi.
class _Turn extends StatelessWidget {
  const _Turn(
    this.progress, {
    required this.side,
    required this.coming,
    required this.below,
    required this.child,
  });

  /// 0 = baru mulai, 1 = selesai.
  final Animation<double> progress;

  /// 1 dari kanan, -1 dari kiri.
  final double side;
  final bool coming;

  /// Halaman yang di bawah. Latarnya selalu digambar, supaya tidak ada layar
  /// hitam di antara dua halaman.
  final bool below;
  final Widget child;

  /// Halaman lama hilang di seperempat pertama, baru halaman baru muncul.
  static const _swap = 0.25;
  static const _shown = 0.75;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: progress,
    child: child,
    builder: (context, child) {
      final t = progress.value;
      final moved = Curves.easeInOutCubicEmphasized.transform(t);
      final seen = coming
          ? ((t - _swap) / (_shown - _swap)).clamp(0.0, 1.0)
          : 1 - (t / _swap).clamp(0.0, 1.0);
      final still = coming ? t == 1 : t == 0;
      return CustomPaint(
        painter: still || (seen == 0 && !below) ? null : _Fill(YbColors.bg),
        foregroundPainter: still || seen == 0 || seen == 1
            ? null
            : _Fill(YbColors.bg.withValues(alpha: 1 - seen)),
        child: FractionalTranslation(
          translation: Offset(0.25 * side * (coming ? 1 - moved : moved), 0),
          child: YbCovered(covered: seen == 0, child: child!),
        ),
      );
    },
  );
}

class _Fill extends CustomPainter {
  const _Fill(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawRect(Offset.zero & size, Paint()..color = color);

  @override
  bool? hitTest(Offset position) => false;

  @override
  bool shouldRepaint(_Fill old) => old.color != color;
}
