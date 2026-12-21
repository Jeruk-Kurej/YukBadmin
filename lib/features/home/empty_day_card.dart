import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../pb/data/pb_models.dart';

/// Hari yang belum punya sesi di Beranda. Gayanya mengikuti keadaan kosong
/// lain (tepi tegas, lencana miring, net samar), sengaja beda dari tiket
/// sesi. Seluruh kartu ditekan untuk mencari PB yang main hari itu.
class EmptyDayCard extends StatelessWidget {
  const EmptyDayCard({super.key, required this.date, required this.onTap});

  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dayName = dayNames[date.weekday]!;
    return Semantics(
      button: true,
      label: '$dayName masih kosong. Cari PB yang main hari $dayName',
      excludeSemantics: true,
      onTap: onTap,
      child: YbCard(
        look: YbCardLook.edged,
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 170,
              // Net memudar ke kanan, jadi tidak ada tepi potong yang keras.
              child: ExcludeSemantics(
                child: CustomPaint(
                  painter: _FadingNet(YbColors.ink.withValues(alpha: 0.12)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Transform.rotate(
                    angle: -4 * math.pi / 180,
                    child: Container(
                      width: 56,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: YbDepth.pop(
                        YbColors.accentSoft,
                        radius: YbRadius.md,
                        offset: Offset.zero,
                      ),
                      child: YbLogoMark(width: 36, onDark: YbColors.isDark),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$dayName masih kosong',
                          style: YbText.display(size: 18),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Cari PB yang main hari itu',
                          style: YbText.body(size: 14, color: YbColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.chevron_right, color: YbColors.ink),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Jaring miring yang warnanya memudar dari kiri ke kanan. Gradien dipasang
/// langsung pada goresan, tanpa lapisan topeng.
class _FadingNet extends CustomPainter {
  const _FadingNet(this.color);

  final Color color;
  static const _cell = 10.0;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..strokeWidth = 1
      ..shader = LinearGradient(colors: [color, color.withValues(alpha: 0)])
          .createShader(Offset.zero & size);
    for (var d = -size.height; d < size.width; d += _cell) {
      canvas.drawLine(Offset(d, 0), Offset(d + size.height, size.height), p);
      canvas.drawLine(Offset(d, size.height), Offset(d + size.height, 0), p);
    }
  }

  @override
  bool shouldRepaint(_FadingNet old) => old.color != color;
}
