import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Lapangan badminton dilihat dari atas. [filled] tempat berisi pemain (titik
/// limau), sisanya sampai [slots] lingkaran putus-putus.
class YbCourtPlan extends StatelessWidget {
  const YbCourtPlan({
    super.key,
    this.filled = 0,
    this.slots = perCourt,
    required this.label,
  });

  /// Tempat di satu lapangan: empat yang main dan empat yang menunggu.
  static const perCourt = 8;

  final int filled;
  final int slots;

  /// Dibacakan pembaca layar, misalnya "4 dari 6 hadir".
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: label,
    child: AspectRatio(
      aspectRatio: 280 / 142,
      child: RepaintBoundary(
        child: CustomPaint(painter: _CourtPlanPainter(filled, slots)),
      ),
    ),
  );
}

/// Titik untuk [slots] orang di lapangan 280 × 142. Sampai delapan orang
/// letaknya seperti pemain di lapangan; lebih dari itu berjajar rapi.
List<Offset> courtSpots(int slots) {
  const main = [
    Offset(62, 41),
    Offset(218, 101),
    Offset(62, 101),
    Offset(218, 41),
    Offset(118, 71),
    Offset(162, 71),
    Offset(118, 30),
    Offset(162, 112),
  ];
  if (slots <= main.length) return main.take(math.max(slots, 0)).toList();
  final perHalf = (slots / 2).ceil();
  final rows = perHalf <= 9 ? 3 : 4;
  final columns = (perHalf / rows).ceil();
  final spots = [
    for (var i = 0; i < perHalf; i++)
      for (final left in [22.0, 152.0])
        Offset(
          left + 106 / columns * (i ~/ rows + 0.5),
          14 + 114 / rows * (i % rows + 0.5),
        ),
  ];
  return spots.take(slots).toList();
}

class _CourtPlanPainter extends CustomPainter {
  const _CourtPlanPainter(this.filled, this.slots);

  final int filled;
  final int slots;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 280);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 0, 280, 142),
        const Radius.circular(7),
      ),
      Paint()..color = YbBrand.courtDeep,
    );
    const floor = Rect.fromLTWH(10, 10, 260, 122);
    canvas.drawRect(
      floor,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [YbBrand.courtBright, YbBrand.court],
        ).createShader(floor),
    );
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawRect(floor, line);
    for (final (a, b) in const [
      (Offset(10, 19), Offset(270, 19)),
      (Offset(10, 123), Offset(270, 123)),
      (Offset(25, 10), Offset(25, 132)),
      (Offset(255, 10), Offset(255, 132)),
      (Offset(100, 10), Offset(100, 132)),
      (Offset(180, 10), Offset(180, 132)),
      (Offset(10, 71), Offset(100, 71)),
      (Offset(180, 71), Offset(270, 71)),
    ]) {
      canvas.drawLine(a, b, line);
    }
    canvas.drawLine(
      const Offset(140, 4),
      const Offset(140, 138),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 3.4,
    );

    // Lebih dari 32 orang tidak muat satu-satu: titiknya mewakili bagiannya.
    const most = 32;
    final shown = math.min(slots, most);
    final full = slots <= most
        ? math.min(filled, slots)
        : (filled / slots * most).round();
    final spots = courtSpots(shown);
    final r = spots.length <= YbCourtPlan.perCourt
        ? 11.5
        : spots.length <= 18
        ? 9.5
        : 8.0;
    final shade = Paint()..color = Colors.black.withValues(alpha: 0.22);
    final dot = Paint()..color = YbPalette.light.accent;
    final hole = Paint()..color = YbPalette.light.night.withValues(alpha: 0.28);
    final ring = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (final (i, c) in spots.indexed) {
      if (i < full) {
        canvas
          ..drawCircle(c + const Offset(2, 3), r, shade)
          ..drawCircle(c, r, dot);
        continue;
      }
      final empty = Rect.fromCircle(center: c, radius: r - 1.5);
      canvas.drawOval(empty, hole);
      for (var a = 0; a < 8; a++) {
        canvas.drawArc(empty, a * math.pi / 4, math.pi / 7, false, ring);
      }
    }
  }

  @override
  bool shouldRepaint(_CourtPlanPainter old) =>
      old.filled != filled || old.slots != slots;
}
