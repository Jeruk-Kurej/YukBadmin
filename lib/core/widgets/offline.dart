import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'court_scene.dart';

/// Layar "Internet terputus": Wi-Fi yang dicoret di lapangan, lalu tombol untuk
/// mencoba lagi.
class YbOffline extends StatelessWidget {
  const YbOffline({
    super.key,
    required this.onRetry,
    this.title = 'Internet terputus',
  });

  final String title;

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => YbCourtEmpty(
    title: title,
    message: 'Periksa koneksimu, lalu coba lagi.',
    art: const ExcludeSemantics(
      child: SizedBox(
        width: 264,
        height: 215,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: CustomPaint(size: Size(264, 215), painter: _WifiOff()),
        ),
      ),
    ),
    actionLabel: 'Coba lagi',
    onAction: onRetry,
  );
}

class _WifiOff extends CustomPainter {
  const _WifiOff();

  @override
  void paint(Canvas canvas, Size size) {
    // Ukuran gambar aslinya 160 × 130.
    final scale = math.min(size.width / 160, size.height / 130);
    canvas
      ..translate(
        (size.width - 160 * scale) / 2,
        (size.height - 130 * scale) / 2,
      )
      ..scale(scale);
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    const from = Offset(36, 112);
    const to = Offset(124, 20);
    canvas
      ..drawPath(
        Path()
          ..moveTo(28, 52)
          ..quadraticBezierTo(80, 8, 132, 52),
        line(YbBrand.sky, 11),
      )
      ..drawPath(
        Path()
          ..moveTo(47, 74)
          ..quadraticBezierTo(80, 46, 113, 74),
        line(Colors.white, 11),
      )
      ..drawCircle(
        const Offset(80, 98),
        10,
        Paint()..color = YbPalette.light.accent,
      )
      ..drawLine(from, to, line(YbPalette.light.night, 17))
      ..drawLine(from, to, line(YbBrand.dueLate, 8));
  }

  @override
  bool shouldRepaint(_WifiOff old) => false;
}
