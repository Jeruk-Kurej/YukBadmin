import 'package:flutter/material.dart';

import '../../../app/theme.dart';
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

  @override
  Widget build(BuildContext context) {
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
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(-0.5);
        final head = Rect.fromCenter(
          center: Offset(0, -s * 0.17),
          width: s * 0.3,
          height: s * 0.4,
        );
        canvas.drawOval(head, Paint()..color = Colors.white);
        final strings = Paint()
          ..color = YbColors.line
          ..strokeWidth = s * 0.008;
        for (var i = -2; i <= 2; i++) {
          canvas.drawLine(
            Offset(i * s * 0.05, head.top + s * 0.04),
            Offset(i * s * 0.05, head.bottom - s * 0.04),
            strings,
          );
        }
        canvas.drawOval(head, ink..color = accent);
        canvas.drawLine(
          Offset(0, head.bottom),
          Offset(0, s * 0.3),
          ink..color = YbColors.ink,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(-s * 0.025, s * 0.2, s * 0.05, s * 0.16),
            Radius.circular(s * 0.02),
          ),
          Paint()..color = YbColors.ink,
        );
        canvas.restore();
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
        final roll = Rect.fromCenter(
          center: c,
          width: s * 0.5,
          height: s * 0.26,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(roll, Radius.circular(s * 0.13)),
          Paint()..color = YbColors.ink,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(roll.right - s * 0.06, c.dy),
            width: s * 0.12,
            height: s * 0.26,
          ),
          fill,
        );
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
