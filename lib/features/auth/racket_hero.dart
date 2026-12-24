import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/widgets/batch_paint.dart';
import '../../core/widgets/comic.dart' show YbLoop;
import '../../core/widgets/yb_brand.dart' show paintShuttle;

/// Bagian atas layar Masuk: raket dengan nama app di senarnya, dan kok yang
/// memantul pelan. Mengisi seluruh kotaknya; susunannya dibuat untuk bidang
/// 390×490 lalu diperbesar atau diperkecil.
class RacketHero extends StatelessWidget {
  const RacketHero({super.key, required this.bottomInset});

  /// Bagian bawah yang terpotong busur hero.
  final double bottomInset;

  static const _design = Size(390, 490);

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: YbColors.night,
    child: LayoutBuilder(
      builder: (context, box) {
        final scale = math.min(
          box.maxWidth / _design.width,
          box.maxHeight / _design.height,
        );
        final left = (box.maxWidth - _design.width * scale) / 2;
        // Gagang raket lewat di kanan kalimat, jadi lebarnya dibatasi.
        final room = left + 300 * scale - 24 - 12;
        return Stack(
          children: [
            Positioned.fill(
              child: ExcludeSemantics(
                child: YbLoop(
                  duration: const Duration(milliseconds: 1600),
                  rest: 0.5,
                  builder: (_, bounce) => RepaintBoundary(
                    child: CustomPaint(
                      painter: _RacketPainter(
                        bounce,
                        scale: scale,
                        left: left,
                        name: _name,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(child: Semantics(header: true, label: 'YukBadmin')),
            Positioned(
              left: 24,
              bottom: bottomInset + 6,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: room),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Your badminton buddy',
                    style: YbText.body(
                      size: 18,
                      weight: FontWeight.w600,
                      color: YbColors.onNight,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  /// Nama app sebagai bagian gambar (seperti cetakan di senar), jadi
  /// ukurannya mengikuti raket, bukan ukuran teks HP.
  static TextPainter _name(Paint? stroke) {
    final base = YbText.hero(
      size: 69,
      color: YbColors.onNight,
    ).copyWith(height: 0.9);
    return TextPainter(
      text: TextSpan(
        text: 'Yuk\nBadmin',
        style: stroke == null
            ? base
            : base.merge(TextStyle(foreground: stroke)),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
  }
}

class _RacketPainter extends CustomPainter {
  _RacketPainter(
    this.bounce, {
    required this.scale,
    required this.left,
    required this.name,
  }) : super(repaint: bounce);

  /// Satu pantulan kok: 0 menyentuh senar, 0,5 di titik tertinggi.
  final Animation<double> bounce;
  final double scale;
  final double left;
  final TextPainter Function(Paint? stroke) name;

  late final TextPainter _fill = name(null);
  late final TextPainter _stroke = name(
    Paint()
      ..color = YbColors.night
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeJoin = StrokeJoin.round,
  );

  static const _tilt = -32 * math.pi / 180;
  static final _head = Rect.fromCenter(
    center: Offset.zero,
    width: 292,
    height: 356,
  );

  /// Anyaman senar.
  static final _strings = () {
    final color = YbPalette.dark.muted.withValues(alpha: 0.42);
    return <YbLine>[
      for (var x = -360.0; x <= 360; x += 15)
        for (final side in [-190.0, 190.0])
          (
            a: Offset(x + side, -190),
            b: Offset(x - side, 190),
            width: 1.5,
            from: color,
            to: color,
          ),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final u = bounce.value;
    final lift = 4 * u * (1 - u);
    // Senar melesak sebentar saat kok mendarat.
    final recoil = u < 0.35
        ? math.sin(u / 0.35 * math.pi) * (1 - u / 0.35)
        : 0.0;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(left, 0);
    canvas.scale(scale);

    final court = Paint()
      ..color = Colors.white.withValues(alpha: 0.1)
      ..strokeWidth = 2;
    canvas.drawLine(const Offset(175, 500), const Offset(242, 175), court);
    canvas.drawLine(const Offset(410, 500), const Offset(343, 175), court);
    canvas.drawLine(const Offset(226, 250), const Offset(520, 250), court);
    canvas.drawLine(const Offset(190, 400), const Offset(560, 400), court);

    canvas.save();
    canvas.translate(372, 480);
    canvas.rotate(-1.1 * recoil * math.pi / 180);
    canvas.translate(-372, -480 + 3 * recoil);
    canvas.save();
    canvas.translate(190, 206);
    canvas.rotate(_tilt);
    canvas.scale(0.94);
    _racket(canvas);
    canvas.restore();
    _ripple(canvas, u);
    canvas.restore();

    for (final p in [_stroke, _fill]) {
      p.paint(
        canvas,
        Offset(190 - p.width / 2, 200 - p.height / 2 + 2 * recoil),
      );
    }

    // Kok naik searah tegak lurus senar.
    final d = 11 + 66 * lift;
    const width = 84.0;
    canvas.translate(250 + 0.85 * d, 119 - 0.53 * d);
    canvas.rotate(
      1.6 * math.sin(4 * math.pi * u) * (1 - lift * 0.5) * math.pi / 180,
    );
    canvas.translate(-width * 0.29, -width * 0.64);
    paintShuttle(canvas, width);
    canvas.restore();
  }

  void _racket(Canvas canvas) {
    final lime = Paint()..color = YbPalette.light.accent;
    final light = Paint()..color = YbColors.onNight;
    final edge = Paint()
      ..color = YbPalette.dark.bg
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round;
    void solid(Path path, Paint paint) {
      canvas.drawPath(path, paint);
      canvas.drawPath(path, edge);
    }

    // Batang, leher, lalu gagang.
    solid(Path()..addRect(const Rect.fromLTRB(-7, 184, 7, 330)), light);
    solid(
      Path()
        ..moveTo(-26, 176)
        ..lineTo(-7, 216)
        ..lineTo(7, 216)
        ..lineTo(26, 176)
        ..close(),
      lime,
    );
    solid(Path()..addRect(const Rect.fromLTRB(-13, 300, 13, 640)), lime);

    canvas.drawOval(
      _head,
      Paint()..color = YbPalette.dark.bg.withValues(alpha: 0.55),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(_head));
    paintLines(canvas, _strings);
    canvas.restore();

    Paint rim(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    canvas.drawOval(_head, rim(YbPalette.dark.bg, 19));
    canvas.drawOval(_head, rim(lime.color, 13));
    // Dua potong bingkai putih.
    canvas.drawArc(
      _head,
      209 * math.pi / 180,
      45 * math.pi / 180,
      false,
      rim(light.color, 13),
    );
    canvas.drawArc(
      _head,
      29 * math.pi / 180,
      45 * math.pi / 180,
      false,
      rim(light.color, 13),
    );
  }

  /// Riak kecil di senar, tepat setelah kok mendarat.
  void _ripple(Canvas canvas, double u) {
    if (u >= 0.3) return;
    final z = u / 0.3;
    canvas.save();
    canvas.translate(250, 119);
    canvas.rotate(_tilt);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: 12 + 40 * z,
        height: 10 + 30 * z,
      ),
      Paint()
        ..color = YbColors.onNight.withValues(alpha: 0.8 * (1 - z))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RacketPainter old) =>
      old.bounce != bounce || old.scale != scale || old.left != left;
}
