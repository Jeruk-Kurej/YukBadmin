import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Lapangan dari atas dengan enam pemain, untuk ajakan mendaftarkan PB.
class CourtArtMini extends StatelessWidget {
  const CourtArtMini({super.key});

  @override
  Widget build(BuildContext context) => const AspectRatio(
    aspectRatio: 280 / 142,
    child: CustomPaint(painter: _CourtPainter()),
  );
}

class _CourtPainter extends CustomPainter {
  const _CourtPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 280, size.height / 142)
      ..translate(6, 6);
    const floor = Rect.fromLTWH(4, 4, 260, 122);
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-6, -6, 280, 142),
          const Radius.circular(7),
        ),
        Paint()..color = YbBrand.courtDeep,
      )
      ..drawRect(floor, Paint()..color = YbBrand.court);
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.78)
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;
    canvas.drawRect(floor, line);
    for (final y in [13.0, 117.0]) {
      canvas.drawLine(Offset(4, y), Offset(264, y), line);
    }
    for (final x in [19.0, 94.0, 174.0, 249.0]) {
      canvas.drawLine(Offset(x, 4), Offset(x, 126), line);
    }
    canvas
      ..drawLine(const Offset(4, 65), const Offset(94, 65), line)
      ..drawLine(const Offset(174, 65), const Offset(264, 65), line)
      ..drawLine(
        const Offset(134, -2),
        const Offset(134, 132),
        Paint()
          ..color = Colors.white
          ..strokeWidth = 3.4,
      );
    final shade = Paint()..color = Colors.black.withValues(alpha: 0.22);
    final player = Paint()..color = YbPalette.light.accent;
    for (final at in const [
      Offset(56, 35),
      Offset(56, 95),
      Offset(112, 65),
      Offset(156, 65),
      Offset(212, 35),
      Offset(212, 95),
    ]) {
      canvas
        ..drawCircle(at + const Offset(2, 3), 11.5, shade)
        ..drawCircle(at, 11.5, player);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CourtPainter old) => false;
}

/// Gagang raket berbalut grip, untuk ajakan membuka toko perlengkapan.
class GripArtMini extends StatelessWidget {
  const GripArtMini({super.key});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(7),
    child: const AspectRatio(
      aspectRatio: 84 / 44,
      child: CustomPaint(painter: _GripPainter()),
    ),
  );
}

class _GripPainter extends CustomPainter {
  const _GripPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE9EDF1), Color(0xFFB9C2CB)],
        ).createShader(Offset.zero & size),
    );
    // Gambar aslinya 170×140, memenuhi kotaknya.
    final scale = size.width / 170;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale)
      ..rotate(-22 * 3.14159 / 180)
      ..translate(-85, -70);
    const handle = Rect.fromLTWH(-10, 46, 170, 48);
    canvas.drawRRect(
      RRect.fromRectAndRadius(handle, const Radius.circular(7)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: [0, 0.3, 1],
          colors: [Color(0xFF1B242E), Color(0xFF55636F), Color(0xFF0B1118)],
        ).createShader(handle),
    );
    final wrap = Paint()
      ..color = const Color(0xFF0A0F14)
      ..strokeWidth = 2;
    final shine = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 1;
    for (var x = 22.0; x < 146; x += 15) {
      canvas
        ..drawLine(Offset(x, 46), Offset(x + 12, 94), wrap)
        ..drawLine(Offset(x + 2, 46), Offset(x + 14, 94), shine);
    }
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(146, 43, 14, 54),
          const Radius.circular(4),
        ),
        Paint()..color = const Color(0xFFC6DB72),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_GripPainter old) => false;
}
