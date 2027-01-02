import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../data/advisor.dart';

/// Gambar jawaban di Saran perlengkapan, dibuat untuk bidang 170×92 lalu
/// memenuhi kotaknya. Warnanya sama di mode terang dan gelap.
class AdvisorArt extends StatelessWidget {
  const AdvisorArt.style(PlayStyle this.style, {super.key}) : position = null;
  const AdvisorArt.position(CourtPosition this.position, {super.key})
    : style = null;

  final PlayStyle? style;
  final CourtPosition? position;

  @override
  Widget build(BuildContext context) {
    final unknown =
        style == PlayStyle.belumTahu || position == CourtPosition.belumTahu;
    return ExcludeSemantics(
      child: unknown
          ? ColoredBox(
              color: const Color(0xFF1F3A54),
              child: Center(
                child: Text(
                  '?',
                  textScaler: TextScaler.noScaling,
                  style: YbText.score(size: 62, color: YbColors.accent),
                ),
              ),
            )
          : CustomPaint(
              painter: switch (style) {
                final style? => _Flight(style),
                null => _Court(position!),
              },
              child: const SizedBox.expand(),
            ),
    );
  }
}

const _size = Size(170, 92);

void _fit(Canvas canvas, Size size) {
  final scale = math.max(size.width / _size.width, size.height / _size.height);
  canvas
    ..clipRect(Offset.zero & size)
    ..translate(
      (size.width - _size.width * scale) / 2,
      (size.height - _size.height * scale) / 2,
    )
    ..scale(scale);
}

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round;

/// Lintasan shuttlecock di atas net: menukik, melambung, atau keduanya.
class _Flight extends CustomPainter {
  const _Flight(this.style);

  final PlayStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final lime = YbPalette.light.accent;
    _fit(canvas, size);
    canvas
      ..drawRect(Offset.zero & _size, Paint()..color = YbPalette.light.night)
      ..drawRect(
        const Rect.fromLTWH(0, 76, 170, 16),
        Paint()..color = YbBrand.court,
      )
      ..drawRect(
        const Rect.fromLTWH(83.5, 46, 3, 30),
        Paint()..color = Colors.white,
      );
    for (var y = 47.0; y < 61; y += 4) {
      canvas.drawRect(
        Rect.fromLTWH(81.5, y, 7, 2),
        Paint()..color = Colors.white,
      );
    }
    Path line(double x, double y, double toX, double toY) => Path()
      ..moveTo(x, y)
      ..lineTo(toX, toY);
    switch (style) {
      case PlayStyle.menyerang:
        canvas.drawPath(line(28, 14, 128, 68), _stroke(lime, 3.5));
        _shuttle(canvas, const Offset(132, 70), 28);
      case PlayStyle.bertahan:
        canvas.drawPath(
          Path()
            ..moveTo(28, 66)
            ..quadraticBezierTo(85, -38, 142, 64),
          _stroke(lime, 3.5),
        );
        _shuttle(canvas, const Offset(143, 66), 62);
      case PlayStyle.seimbang:
        canvas.drawPath(line(26, 16, 124, 66), _stroke(lime, 3));
        final arc = Path()
          ..moveTo(30, 68)
          ..quadraticBezierTo(85, -18, 146, 60);
        for (final metric in arc.computeMetrics()) {
          for (var at = 0.0; at < metric.length; at += 9) {
            canvas.drawCircle(
              metric.getTangentForOffset(at)!.position,
              1.6,
              Paint()..color = lime,
            );
          }
        }
        _shuttle(canvas, const Offset(128, 68), 27);
      case PlayStyle.belumTahu:
        break;
    }
  }

  void _shuttle(Canvas canvas, Offset at, double degrees) => canvas
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(degrees * math.pi / 180)
    ..drawPath(
      Path()
        ..lineTo(-15, -7)
        ..lineTo(-15, 7)
        ..close(),
      Paint()..color = Colors.white,
    )
    ..drawCircle(Offset.zero, 4.5, Paint()..color = YbPalette.light.accent)
    ..restore();

  @override
  bool shouldRepaint(_Flight old) => old.style != style;
}

/// Setengah lapangan dari atas dengan net di kiri; tempat pemainnya ditandai
/// limau.
class _Court extends CustomPainter {
  const _Court(this.position);

  final CourtPosition position;

  @override
  void paint(Canvas canvas, Size size) {
    _fit(canvas, size);
    final lines = Path()
      ..addRect(const Rect.fromLTRB(14, 10, 156, 82))
      ..moveTo(14, 19)
      ..lineTo(156, 19)
      ..moveTo(14, 73)
      ..lineTo(156, 73)
      ..moveTo(62, 10)
      ..lineTo(62, 82)
      ..moveTo(140, 10)
      ..lineTo(140, 82)
      ..moveTo(62, 46)
      ..lineTo(156, 46);
    canvas
      ..drawRect(Offset.zero & _size, Paint()..color = YbBrand.court)
      ..drawRect(switch (position) {
        CourtPosition.depan => const Rect.fromLTWH(14, 10, 48, 72),
        CourtPosition.belakang => const Rect.fromLTWH(104, 10, 52, 72),
        _ => const Rect.fromLTWH(14, 19, 142, 54),
      }, Paint()..color = YbPalette.light.accent.withValues(alpha: 0.8))
      ..drawPath(
        lines,
        _stroke(Colors.white.withValues(alpha: 0.85), 2)
          ..strokeCap = StrokeCap.butt,
      )
      ..drawRect(
        const Rect.fromLTRB(11.5, 6, 16.5, 86),
        Paint()..color = Colors.white,
      );
  }

  @override
  bool shouldRepaint(_Court old) => old.position != position;
}
