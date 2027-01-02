import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../data/manage_models.dart' show ExpenseKind;

/// Gambar di layar kosong pengurus: papan skor, struk, kalender, dan
/// jam. Ukuran
/// aslinya 160 × 130.
enum ManageArt { score, receipt, calendar, clock }

/// [art] untuk `YbCourtEmpty.art`. Mengecil kalau lapangannya pendek.
class ManageArtwork extends StatelessWidget {
  const ManageArtwork(this.art, {super.key});

  final ManageArt art;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 264,
      height: 215,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: CustomPaint(size: const Size(264, 215), painter: _Art(art)),
      ),
    ),
  );
}

final _paper = YbPalette.light.bg;
final _night = YbPalette.light.night;
final _lime = YbPalette.light.accent;
final _blue = YbPalette.light.primary;
const _steel = Color(0xFFB5C0CA);

Paint _fill(Color color) => Paint()..color = color;

Paint _line(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

void _fit(Canvas canvas, Size size, double width, double height) {
  final scale = math.min(size.width / width, size.height / height);
  canvas
    ..translate(
      (size.width - width * scale) / 2,
      (size.height - height * scale) / 2,
    )
    ..scale(scale);
}

class _Art extends CustomPainter {
  const _Art(this.art);

  final ManageArt art;

  @override
  void paint(Canvas canvas, Size size) {
    _fit(canvas, size, 160, 130);
    switch (art) {
      case ManageArt.score:
        _score(canvas);
      case ManageArt.receipt:
        _receipt(canvas);
      case ManageArt.calendar:
        _calendar(canvas);
      case ManageArt.clock:
        _clock(canvas);
    }
  }

  void _score(Canvas canvas) {
    final leg = _line(const Color(0xFF8A96A3), 8);
    for (final x in const [34.0, 126.0]) {
      canvas.drawLine(Offset(x, 126), Offset(x, 108), leg);
    }
    canvas.drawRRect(
      RRect.fromLTRBR(10, 26, 150, 112, const Radius.circular(12)),
      _fill(const Color(0xFF1F3A54)),
    );
    for (final (x, color) in [(22.0, _lime), (86.0, _paper)]) {
      canvas
        ..drawRRect(
          RRect.fromLTRBR(x, 38, x + 52, 100, const Radius.circular(7)),
          _fill(color),
        )
        ..drawLine(
          Offset(x, 69),
          Offset(x + 52, 69),
          Paint()
            ..color = _night.withValues(alpha: 0.18)
            ..strokeWidth = 2,
        );
      final zero = TextPainter(
        text: TextSpan(
          text: '0',
          style: YbText.score(size: 54, color: _night),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      zero
        ..paint(canvas, Offset(x + 26 - zero.width / 2, 69 - zero.height / 2))
        ..dispose();
    }
    final ring = _line(_steel, 4);
    for (final x in const [40.0, 56.0, 104.0, 120.0]) {
      canvas.drawLine(Offset(x, 20), Offset(x, 34), ring);
    }
  }

  void _receipt(Canvas canvas) {
    final paper = Path()
      ..moveTo(42, 10)
      ..lineTo(118, 10)
      ..lineTo(118, 126);
    for (var i = 1; i <= 6; i++) {
      paper.lineTo(118 - 76 / 6 * i, i.isOdd ? 117 : 126);
    }
    canvas.drawPath(paper..close(), _fill(_paper));
    final text = _line(_steel, 6);
    canvas
      ..drawLine(const Offset(56, 34), const Offset(90, 34), text)
      ..drawLine(const Offset(56, 52), const Offset(104, 52), text)
      ..drawLine(const Offset(56, 70), const Offset(104, 70), text)
      ..drawLine(const Offset(56, 92), const Offset(76, 92), _line(_night, 7))
      ..drawCircle(const Offset(118, 94), 24, _fill(_lime))
      ..drawLine(const Offset(107, 94), const Offset(129, 94), _line(_night, 6))
      ..drawLine(
        const Offset(118, 83),
        const Offset(118, 105),
        _line(_night, 6),
      );
  }

  void _calendar(Canvas canvas) {
    const round = Radius.circular(12);
    canvas
      ..drawRRect(RRect.fromLTRBR(26, 22, 134, 126, round), _fill(_paper))
      ..drawRRect(
        RRect.fromLTRBAndCorners(
          26,
          22,
          134,
          52,
          topLeft: round,
          topRight: round,
        ),
        _fill(_lime),
      );
    for (final x in const [54.0, 106.0]) {
      canvas.drawLine(Offset(x, 12), Offset(x, 34), _line(_paper, 8));
    }
    canvas.drawPath(
      Path()
        ..moveTo(58, 90)
        ..relativeLineTo(15, 15)
        ..relativeLineTo(30, -32),
      _line(YbBrand.court, 11),
    );
  }

  void _clock(Canvas canvas) => canvas
    ..drawCircle(const Offset(76, 70), 56, _fill(_paper))
    ..drawCircle(const Offset(76, 70), 44, _line(YbBrand.sky, 7))
    ..drawPath(
      Path()
        ..moveTo(76, 42)
        ..lineTo(76, 72)
        ..lineTo(94, 84),
      _line(_night, 8),
    )
    ..drawCircle(const Offset(122, 106), 23, _fill(_lime))
    ..drawPath(
      Path()
        ..moveTo(111, 107)
        ..lineTo(119, 115)
        ..lineTo(133, 99),
      _line(_night, 7),
    );

  @override
  bool shouldRepaint(_Art old) => old.art != art;
}

/// Gambar kecil jenis pengeluaran, di pilihan "Untuk apa" dan di daftarnya.
class ExpenseArt extends StatelessWidget {
  const ExpenseArt(this.kind, {super.key, this.size = 46});

  final ExpenseKind kind;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _ExpenseArt(kind)),
  );
}

class _ExpenseArt extends CustomPainter {
  const _ExpenseArt(this.kind);

  final ExpenseKind kind;

  static const _green = YbBrand.court;

  @override
  void paint(Canvas canvas, Size size) {
    _fit(canvas, size, 44, 44);
    switch (kind) {
      case ExpenseKind.lapangan:
        final line = _line(Colors.white, 1.5)..strokeCap = StrokeCap.butt;
        canvas
          ..drawRRect(
            RRect.fromLTRBR(3, 8, 41, 36, const Radius.circular(3)),
            _fill(_green),
          )
          ..drawRect(const Rect.fromLTRB(6.5, 11.5, 37.5, 32.5), line)
          ..drawLine(const Offset(6.5, 22), const Offset(16, 22), line)
          ..drawLine(const Offset(28, 22), const Offset(37.5, 22), line)
          ..drawLine(const Offset(16, 11.5), const Offset(16, 32.5), line)
          ..drawLine(const Offset(28, 11.5), const Offset(28, 32.5), line)
          ..drawLine(
            const Offset(22, 6),
            const Offset(22, 38),
            _line(_lime, 2.6),
          );
      case ExpenseKind.shuttlecock:
        final feathers = Path()
          ..addPolygon(const [
            Offset(6, 7),
            Offset(17, 29),
            Offset(27, 29),
            Offset(38, 7),
            Offset(30.5, 9.5),
            Offset(26, 5),
            Offset(22, 9),
            Offset(18, 5),
            Offset(13.5, 9.5),
          ], true);
        final rib = _line(_blue, 1.5);
        canvas
          ..drawPath(feathers, _fill(Colors.white))
          ..drawPath(feathers, _line(_blue, 1.6))
          ..drawLine(const Offset(13.5, 9.5), const Offset(19.5, 29), rib)
          ..drawLine(const Offset(22, 9), const Offset(22, 29), rib)
          ..drawLine(const Offset(30.5, 9.5), const Offset(24.5, 29), rib)
          ..drawLine(const Offset(11.5, 18), const Offset(32.5, 18), rib)
          ..drawPath(
            Path()
              ..moveTo(16, 28.5)
              ..lineTo(28, 28.5)
              ..lineTo(28, 32)
              ..arcToPoint(
                const Offset(16, 32),
                radius: const Radius.elliptical(6, 7),
              )
              ..close(),
            _fill(_green),
          )
          ..drawLine(
            const Offset(15.5, 28.5),
            const Offset(28.5, 28.5),
            _line(_lime, 2.8),
          );
      case ExpenseKind.pelatih:
        canvas
          ..drawPath(
            Path()
              ..moveTo(6, 40)
              ..cubicTo(6, 30, 13, 26, 22, 26)
              ..cubicTo(31, 26, 38, 30, 38, 40)
              ..close(),
            _fill(_green),
          )
          ..drawPath(
            Path()
              ..moveTo(16.5, 26.5)
              ..lineTo(22, 34)
              ..lineTo(27.5, 26.5),
            _line(_lime, 2.2),
          )
          ..drawCircle(const Offset(22, 35.5), 2.8, _fill(_lime))
          ..drawCircle(
            const Offset(22, 16),
            8.5,
            _fill(const Color(0xFFF2C9A5)),
          )
          ..drawPath(
            Path()
              ..moveTo(12.5, 15)
              ..arcToPoint(
                const Offset(31.5, 15),
                radius: const Radius.circular(9.5),
              )
              ..lineTo(36, 16.5)
              ..lineTo(12.5, 16.5)
              ..close(),
            _fill(_blue),
          );
      case ExpenseKind.konsumsi:
        // Gelas bersedotan, segaya dengan gambar yang lain.
        canvas
          ..drawLine(
            const Offset(24, 12),
            const Offset(28, 3),
            _line(_blue, 2.4),
          )
          ..drawPath(
            Path()..addPolygon(const [
              Offset(10, 12),
              Offset(34, 12),
              Offset(31, 40),
              Offset(13, 40),
            ], true),
            _fill(_green),
          )
          ..drawLine(
            const Offset(9, 12),
            const Offset(35, 12),
            _line(_lime, 2.8),
          )
          ..drawCircle(const Offset(22, 26), 4.5, _fill(Colors.white));
      case ExpenseKind.lainnya:
        final plus = _line(_lime, 3.6);
        canvas
          ..drawRRect(
            RRect.fromLTRBR(6, 6, 38, 38, const Radius.circular(9)),
            _fill(_green),
          )
          ..drawLine(const Offset(22, 14), const Offset(22, 30), plus)
          ..drawLine(const Offset(14, 22), const Offset(30, 22), plus);
    }
  }

  @override
  bool shouldRepaint(_ExpenseArt old) => old.kind != kind;
}

/// Lapangan atau shuttlecock bergaris, di kepala kolom Catat pemakaian.
class UsageIcon extends StatelessWidget {
  const UsageIcon({super.key, required this.shuttle});

  final bool shuttle;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(24),
    painter: _UsageIcon(shuttle, YbColors.primary),
  );
}

class _UsageIcon extends CustomPainter {
  const _UsageIcon(this.shuttle, this.color);

  final bool shuttle;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    _fit(canvas, size, 24, 24);
    void lines(Paint paint, List<(double, double, double, double)> all) {
      for (final (a, b, c, d) in all) {
        canvas.drawLine(Offset(a, b), Offset(c, d), paint);
      }
    }

    if (shuttle) {
      lines(_line(color, 1.7), const [
        (5, 3, 9.5, 15),
        (9.7, 2, 10.8, 15),
        (14.3, 2, 13.2, 15),
        (19, 3, 14.5, 15),
        (6.8, 8.5, 17.2, 8.5),
      ]);
      canvas.drawPath(
        Path()
          ..moveTo(8.6, 15.5)
          ..lineTo(15.4, 15.5)
          ..lineTo(15.4, 17.5)
          ..arcToPoint(
            const Offset(8.6, 17.5),
            radius: const Radius.elliptical(3.4, 3.8),
          )
          ..close(),
        _fill(color),
      );
    } else {
      final paint = _line(color, 1.6)..strokeCap = StrokeCap.butt;
      canvas.drawRect(const Rect.fromLTRB(2.5, 5.5, 21.5, 18.5), paint);
      lines(paint, const [
        (12, 4, 12, 20),
        (2.5, 12, 8.5, 12),
        (15.5, 12, 21.5, 12),
        (8.5, 5.5, 8.5, 18.5),
        (15.5, 5.5, 15.5, 18.5),
      ]);
    }
  }

  @override
  bool shouldRepaint(_UsageIcon old) =>
      old.shuttle != shuttle || old.color != color;
}
