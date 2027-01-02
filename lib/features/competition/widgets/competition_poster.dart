import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/photo.dart' show YbPhoto;
import '../../manage/data/manage_models.dart' show monthNames;
import '../data/competition_models.dart';

/// Poster lomba: gambarnya, atau poster bawaan kalau belum ada. Memenuhi
/// tempatnya.
class CompetitionPoster extends StatelessWidget {
  const CompetitionPoster(this.competition, {super.key, this.thumb = false});

  final Competition competition;
  final bool thumb;

  /// Tinggi poster bawaan di kepala halaman, bagian dari lebarnya.
  static const artRatio = 0.92;

  @override
  Widget build(BuildContext context) {
    final c = competition;
    final art = CompetitionArt(
      title: c.title,
      start: c.startDate,
      end: c.endDate,
    );
    return ExcludeSemantics(
      child: YbPhoto(
        path: c.posterPath,
        alignment: Alignment.topCenter,
        thumb: thumb,
        fallback: art,
      ),
    );
  }
}

/// Poster bawaan: nama dan tanggal lomba di atas biru dengan panah emas.
class CompetitionArt extends StatelessWidget {
  const CompetitionArt({
    super.key,
    required this.title,
    required this.start,
    required this.end,
  });

  final String title;
  final DateTime start;
  final DateTime end;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: const _ArtPainter(),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          final pad = (w * 0.11).clamp(8.0, 22.0);
          final wide = w - pad * 2;
          final same = DateUtils.isSameDay(start, end);
          final month = DateUtils.isSameMonth(start, end);
          // Panahnya di kanan, jadi namanya cukup di dua pertiga kiri.
          final titleWide = w > 240 ? wide * 0.68 : wide;
          final style = YbText.display(
            size: w > 240 ? 36 : 10 + w * 0.08,
            color: Colors.white,
            height: 1.02,
          );
          // Kata terpanjang tetap utuh: "Kejuaraan", bukan "Kejuara/an".
          final painter = TextPainter(
            text: TextSpan(text: title, style: style),
            textDirection: TextDirection.ltr,
          )..layout();
          final longest = math.max(1.0, painter.minIntrinsicWidth);
          painter.dispose();
          return Padding(
            padding: EdgeInsets.all(pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: titleWide),
                      child: Text(
                        title,
                        textScaler: TextScaler.noScaling,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        style: style.copyWith(
                          fontSize: math.min(
                            style.fontSize!,
                            style.fontSize! * (titleWide - 1) / longest,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        month
                            ? same
                                  ? '${start.day}'
                                  : '${start.day}–${end.day}'
                            : competitionDays(start, end),
                        textScaler: TextScaler.noScaling,
                        style: YbText.score(
                          size: 18 + math.min(w, 390) * 0.118,
                          color: YbBrand.posterGold,
                        ),
                      ),
                      if (month)
                        Text(
                          '${monthNames[start.month - 1]} ${start.year}',
                          textScaler: TextScaler.noScaling,
                          style: YbText.body(
                            size: 14,
                            weight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _ArtPainter extends CustomPainter {
  const _ArtPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(box)
      ..drawRect(box, Paint()..color = YbBrand.poster);
    // Panah menempel di kanan atas, ukurannya dari gambar setinggi 178.
    final scale = math.min(1.0, size.height / 178);
    Path arrow(List<(double, double)> points) => Path()
      ..addPolygon([
        for (final (x, y) in points)
          Offset(size.width - (390 - x) * scale, y * scale),
      ], true);
    canvas
      ..drawPath(
        arrow([
          (390, -10),
          (250, 96),
          (390, 202),
          (390, 150),
          (318, 96),
          (390, 42),
        ]),
        Paint()..color = YbBrand.posterLight,
      )
      ..drawPath(
        arrow([
          (390, 24),
          (294, 96),
          (390, 168),
          (390, 156),
          (310, 96),
          (390, 36),
        ]),
        Paint()..color = YbBrand.posterGold,
      );
    // Tekstur cetak, sekali jalan supaya HP lama tidak kewalahan.
    const gap = 7.0;
    canvas.drawPoints(
      PointMode.points,
      [
        for (var y = 2.0, r = 0; y < size.height; y += gap / 2, r++)
          for (var x = r.isOdd ? 5.5 : 2.0; x < size.width; x += gap)
            Offset(x, y),
      ],
      Paint()
        ..color = Colors.black.withValues(alpha: 0.2)
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.8,
    );
    canvas
      ..drawRect(
        box,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.45, 1],
            colors: [
              Colors.white.withValues(alpha: 0.1),
              Colors.black.withValues(alpha: 0),
              Colors.black.withValues(alpha: 0.66),
            ],
          ).createShader(box),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ArtPainter old) => false;
}
