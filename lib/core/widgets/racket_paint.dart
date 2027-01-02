import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Kepala raket besar di ruang gelap. Dipakai di layar Masuk, sampul toko, dan
/// produk raket yang belum punya foto. Diam, jadi cukup digambar sekali.
///
/// Susunannya dibuat untuk bidang 390×330, lalu memenuhi kotaknya.
class YbRacketPainter extends CustomPainter {
  const YbRacketPainter({this.color, this.close = false, this.fade = false});

  /// Warna rangkanya. Null: limau.
  final Color? color;

  /// Lebih dekat, untuk kotak kecil.
  final bool close;

  /// Bagian bawahnya memudar ke biru malam, tempat tulisan di atasnya.
  final bool fade;

  static const _design = Size(390, 330);

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(all)
      ..drawRect(
        all,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2A3A4B), Color(0xFF0B1622)],
          ).createShader(all),
      );

    final scale = math.max(
      size.width / _design.width,
      size.height / _design.height,
    );
    canvas
      ..save()
      ..translate(
        (size.width - _design.width * scale) / 2,
        (size.height - _design.height * scale) / 2,
      )
      ..scale(scale)
      ..translate(close ? 211 : 196, close ? 148 : 146)
      ..rotate(34 * math.pi / 180)
      ..scale(close ? 1.42 : 1.08);
    ybPaintRacket(canvas, color: color ?? YbPalette.light.accent);
    canvas.restore();

    if (fade) {
      canvas.drawRect(
        all,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0.45, 0.92],
            colors: [
              YbPalette.light.night.withValues(alpha: 0),
              YbPalette.light.night,
            ],
          ).createShader(all),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(YbRacketPainter old) =>
      old.color != color || old.close != close || old.fade != fade;
}

const _head = Rect.fromLTRB(-91, -115, 91, 115);
const _bed = Rect.fromLTRB(-88, -112, 88, 112);

/// Raket dengan pusat kepalanya di titik nol, gagangnya ke bawah. Di latar
/// terang, [strings] gelap dan tanpa [shadow].
void ybPaintRacket(
  Canvas canvas, {
  required Color color,
  Color strings = const Color(0xB8E9EFF5),
  bool shadow = true,
}) {
  if (shadow) _shadow(canvas);
  _strings(canvas, strings);
  _frame(canvas, color);
}

void _shadow(Canvas canvas) {
  final paint = Paint()
    ..color = Colors.black.withValues(alpha: 0.55)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 10
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
  canvas
    ..save()
    ..translate(16, 20)
    ..drawOval(_head, paint)
    ..drawLine(const Offset(0, 114), const Offset(0, 330), paint)
    ..restore();
}

void _strings(Canvas canvas, Color color) {
  final lines = Path();
  for (var x = -84.0; x <= 84; x += 8) {
    lines
      ..moveTo(x, -116)
      ..lineTo(x, 116);
  }
  for (var y = -108.0; y <= 108; y += 8) {
    lines
      ..moveTo(-92, y)
      ..lineTo(92, y);
  }
  canvas
    ..save()
    ..clipPath(Path()..addOval(_bed))
    ..drawPath(
      lines,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    )
    ..restore();
}

void _frame(Canvas canvas, Color color) {
  const shaft = Rect.fromLTRB(-4, 140, 4, 360);
  Paint stroke(double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width;
  canvas
    ..drawPath(
      Path()
        ..moveTo(-14, 111)
        ..lineTo(-5, 146)
        ..lineTo(5, 146)
        ..lineTo(14, 111)
        ..close(),
      Paint()..color = color,
    )
    ..drawRect(
      shaft,
      Paint()
        ..shader = const LinearGradient(
          stops: [0, 0.4, 1],
          colors: [Color(0xFF111820), Color(0xFF8E9BA8), Color(0xFF0C1117)],
        ).createShader(shaft),
    )
    ..drawOval(
      _head,
      stroke(8.5)
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0, 0.22, 0.6, 1],
          colors: [
            const Color(0xFFF4F7FA),
            color,
            Color.lerp(color, const Color(0xFF10161D), 0.35)!,
            color,
          ],
        ).createShader(_head),
    )
    ..drawOval(_bed, stroke(1)..color = Colors.white.withValues(alpha: 0.35))
    ..drawArc(
      const Rect.fromLTRB(-93, -117, 93, 117),
      math.pi + 0.17,
      0.85,
      false,
      stroke(2)..color = Colors.white.withValues(alpha: 0.8),
    );
}
