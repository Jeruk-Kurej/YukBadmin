import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/racket_paint.dart';
import '../data/gear_models.dart';

/// Gambar sederhana per kategori, dipakai selama produk belum punya foto.
class ProductArt extends StatelessWidget {
  const ProductArt({super.key, required this.category, this.seed = 0});

  final GearCategory category;
  final int seed;

  static List<Color> get _accents => [
    YbColors.primary,
    YbBrand.limeDot,
    YbBrand.featherBlue,
  ];

  /// Warna rangka raket: biru, limau, merah.
  static const _rackets = [
    Color(0xFF2F6DB5),
    Color(0xFFD5E88A),
    Color(0xFFB5342F),
  ];

  @override
  Widget build(BuildContext context) {
    if (category == GearCategory.raket) {
      return ExcludeSemantics(
        child: RepaintBoundary(
          child: LayoutBuilder(
            builder: (context, box) => CustomPaint(
              painter: YbRacketPainter(
                color: _rackets[seed % _rackets.length],
                close: box.maxWidth < 250,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
    }
    return ExcludeSemantics(
      child: ColoredBox(
        color: YbColors.isDark ? YbColors.line : YbColors.primarySoft,
        child: CustomPaint(
          painter: _ArtPainter(category, _accents[seed % _accents.length]),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.category, this.accent);

  final GearCategory category;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = size.center(Offset.zero);
    final ink = Paint()
      ..color = YbColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.025
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = accent;

    switch (category) {
      case GearCategory.raket:
        // Digambar [YbRacketPainter].
        break;
      case GearCategory.sepatu:
        final w = s * 0.62;
        final left = c.dx - w / 2;
        final base = c.dy + s * 0.12;
        final shoe = Path()
          ..moveTo(left, base)
          ..lineTo(left, base - s * 0.2)
          ..quadraticBezierTo(
            left + w * 0.05,
            base - s * 0.3,
            left + w * 0.3,
            base - s * 0.28,
          )
          ..lineTo(left + w * 0.45, base - s * 0.14)
          ..quadraticBezierTo(left + w * 0.9, base - s * 0.14, left + w, base)
          ..close();
        canvas.drawPath(shoe, Paint()..color = Colors.white);
        // Garis dan talinya di atas putih, jadi tetap gelap di mode gelap.
        canvas.drawPath(shoe, ink..color = YbColors.night);
        canvas.drawRect(
          Rect.fromLTWH(left, base - s * 0.02, w, s * 0.06),
          fill,
        );
        for (var i = 0; i < 3; i++) {
          final x = left + w * (0.22 + i * 0.08);
          canvas.drawLine(
            Offset(x, base - s * 0.24 + i * s * 0.03),
            Offset(x + w * 0.06, base - s * 0.22 + i * s * 0.03),
            ink,
          );
        }
      case GearCategory.senar:
        canvas.drawCircle(
          c,
          s * 0.22,
          Paint()
            ..color = accent
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * 0.07,
        );
        canvas.drawCircle(
          c,
          s * 0.22,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * 0.01,
        );
      case GearCategory.grip:
        // Gagang miring yang baru dibalut, dengan pita limau di ujungnya.
        canvas
          ..save()
          ..clipRect(Offset.zero & size)
          ..translate(c.dx, c.dy)
          ..rotate(-0.38);
        final bar = Rect.fromLTRB(-size.width, -s * 0.17, s * 0.5, s * 0.17);
        canvas
          ..drawRRect(
            RRect.fromRectAndRadius(bar, Radius.circular(s * 0.05)),
            Paint()
              ..shader = const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.3, 1],
                colors: [
                  Color(0xFF1B242E),
                  Color(0xFF55636F),
                  Color(0xFF0B1118),
                ],
              ).createShader(bar),
          )
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(s * 0.4, -s * 0.18, s * 0.53, s * 0.18),
              Radius.circular(s * 0.03),
            ),
            Paint()..color = YbPalette.light.accent,
          );
        final wrap = Paint()
          ..color = const Color(0xFF0A0F14)
          ..strokeWidth = s * 0.014;
        for (var x = s * 0.34; x > -size.width; x -= s * 0.11) {
          canvas.drawLine(
            Offset(x - s * 0.08, -s * 0.17),
            Offset(x, s * 0.17),
            wrap,
          );
        }
        canvas.restore();
      case GearCategory.shuttlecock:
        // Kepala gabus di bawah, bulu melebar ke atas.
        final cork = Offset(c.dx, c.dy + s * 0.18);
        final feathers = Path()
          ..moveTo(cork.dx - s * 0.08, cork.dy - s * 0.04)
          ..lineTo(c.dx - s * 0.2, c.dy - s * 0.24)
          ..lineTo(c.dx + s * 0.2, c.dy - s * 0.24)
          ..lineTo(cork.dx + s * 0.08, cork.dy - s * 0.04)
          ..close();
        canvas.drawPath(feathers, Paint()..color = Colors.white);
        canvas.drawPath(feathers, ink);
        for (var i = -1; i <= 1; i++) {
          canvas.drawLine(
            Offset(cork.dx + i * s * 0.03, cork.dy - s * 0.04),
            Offset(c.dx + i * s * 0.1, c.dy - s * 0.24),
            ink,
          );
        }
        canvas.drawCircle(cork, s * 0.09, fill);
      case GearCategory.pakaian:
        // Kaus.
        final w = s * 0.5;
        final top = c.dy - s * 0.22;
        final shirt = Path()
          ..moveTo(c.dx - s * 0.08, top)
          ..lineTo(c.dx - w / 2, top + s * 0.08)
          ..lineTo(c.dx - w / 2 + s * 0.06, top + s * 0.2)
          ..lineTo(c.dx - s * 0.15, top + s * 0.16)
          ..lineTo(c.dx - s * 0.15, top + s * 0.46)
          ..lineTo(c.dx + s * 0.15, top + s * 0.46)
          ..lineTo(c.dx + s * 0.15, top + s * 0.16)
          ..lineTo(c.dx + w / 2 - s * 0.06, top + s * 0.2)
          ..lineTo(c.dx + w / 2, top + s * 0.08)
          ..lineTo(c.dx + s * 0.08, top)
          ..quadraticBezierTo(c.dx, top + s * 0.07, c.dx - s * 0.08, top)
          ..close();
        canvas.drawPath(shirt, fill);
        canvas.drawPath(shirt, ink);
      case GearCategory.lainnya:
        // Cincin grommet: barang kecil pelengkap.
        canvas.drawCircle(c, s * 0.2, fill);
        canvas.drawCircle(c, s * 0.2, ink);
        canvas.drawCircle(c, s * 0.08, Paint()..color = Colors.white);
        canvas.drawCircle(c, s * 0.08, ink);
      case GearCategory.jasa:
        // Kepala raket dengan anyaman senar: jasa pasang senar dan sejenisnya.
        final head = Rect.fromCenter(
          center: c,
          width: s * 0.42,
          height: s * 0.54,
        );
        canvas.save();
        canvas.clipPath(Path()..addOval(head));
        final string = Paint()
          ..color = accent
          ..strokeWidth = s * 0.012;
        for (var i = 1; i < 6; i++) {
          final x = head.left + head.width * i / 6;
          final y = head.top + head.height * i / 6;
          canvas.drawLine(Offset(x, head.top), Offset(x, head.bottom), string);
          canvas.drawLine(Offset(head.left, y), Offset(head.right, y), string);
        }
        canvas.restore();
        canvas.drawOval(head, ink);
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) =>
      old.category != category || old.accent != accent;
}
