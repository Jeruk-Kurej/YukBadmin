import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Garis putus-putus selebar tempatnya, seperti sobekan nota.
class YbDashedLine extends StatelessWidget {
  const YbDashedLine({super.key});

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(double.infinity, 2),
    painter: _Dashes(YbColors.edge, null),
  );
}

/// Kotak bertepi putus-putus untuk tempat menaruh foto.
class YbDashedBox extends StatelessWidget {
  const YbDashedBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _Dashes(YbColors.control, YbRadius.lg),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: YbColors.primarySoft,
        borderRadius: BorderRadius.circular(YbRadius.lg),
      ),
      child: child,
    ),
  );
}

class _Dashes extends CustomPainter {
  const _Dashes(this.color, this.radius);

  final Color color;

  /// Null: satu garis mendatar.
  final double? radius;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final radius = this.radius;
    final path = radius == null
        ? (Path()
            ..moveTo(0, size.height / 2)
            ..lineTo(size.width, size.height / 2))
        : (Path()..addRRect(
            RRect.fromRectAndRadius(
              (Offset.zero & size).deflate(1),
              Radius.circular(radius - 1),
            ),
          ));
    for (final part in path.computeMetrics()) {
      for (var at = 0.0; at < part.length; at += 11) {
        canvas.drawPath(part.extractPath(at, at + 6), pen);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color || old.radius != radius;
}
