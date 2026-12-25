import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/comic.dart' show paintPrintDots;
import '../../../core/widgets/mascot.dart';
import '../../../core/widgets/photo.dart' show YbPhoto, ZoomablePhoto;
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/yb_brand.dart'
    show YbNightBar, YbSheetHeader, ybNightFade;
import '../data/content_models.dart';
import 'article_art.dart' show TopicTile;
import 'fact_card.dart';

/// Kepala Detail Tahukah Kamu?: pertanyaannya di biru malam, lalu jawabannya
/// langsung di pita limau di bawahnya. Lanjutan [FactCard], dengan foto yang
/// sama.
class FactHeader extends StatelessWidget {
  const FactHeader({super.key, required this.article, this.tag});

  final Article article;

  /// Penanda kartu yang dibuka (lihat [YbShared]).
  final String? tag;

  static const _photo = 236.0;
  static const _padding = EdgeInsets.fromLTRB(16, YbSheetHeader.topGap, 16, 0);

  @override
  Widget build(BuildContext context) {
    final a = article;
    return YbSheetHeader(
      padding: _padding,
      coverHeight: _photo,
      cover: a.cardPhoto == null
          ? null
          : ZoomablePhoto(
              paths: [a.cardPhoto],
              label: 'Perbesar gambar ${a.title}',
              child: YbPhoto(
                path: a.cardPhoto,
                fallback: TopicTile(topic: a.topic, size: 72),
              ),
            ),
      foot: _AnswerBand(article: a),
      wrap: (header) => YbShared.custom(
        tag: tag,
        flight: (flight) => _FactFlight(flight, article: a),
        child: header,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          YbNightBar(title: a.kind.label),
          SizedBox(height: a.cardPhoto == null ? 16 : _photo - 92),
          _Question(article: a),
        ],
      ),
    );
  }
}

/// Pertanyaannya, dengan maskot kalau belum ada gambar.
class _Question extends StatelessWidget {
  const _Question({required this.article, this.still = true});

  final Article article;

  /// False selama kartunya membuka: maskot baru masuk sesudahnya.
  final bool still;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final photo = article.cardPhoto != null;
    // Maskot muncul dari balik pita jawaban dan menunjuknya, hanya kalau
    // artikelnya belum punya foto sama sekali. Di layar sempit atau huruf
    // besar, ruangnya untuk pertanyaan.
    final mascot = !photo && MediaQuery.sizeOf(context).width / scale > 300;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Semantics(
              header: true,
              child: Text(
                article.title,
                style: YbText.hero(size: 28, color: YbColors.onNight),
              ),
            ),
          ),
        ),
        if (mascot)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: still
                ? Transform.translate(
                    offset: const Offset(4, 16),
                    child: const Mascot(
                      pose: MascotPose.tunjukBawah,
                      height: _mascot,
                      flip: true,
                      outline: true,
                    ),
                  )
                : const SizedBox(
                    width: _mascot * mascotAspect,
                    height: _mascot,
                  ),
          ),
      ],
    );
  }

  static const _mascot = 136.0;
}

/// [FactCard] yang membuka menjadi [FactHeader]: sekat putihnya berputar
/// rebah, panel pertanyaan di kirinya menjadi pita jawaban di bawah, dan
/// fotonya memenuhi bagian di atasnya.
class _FactFlight extends StatelessWidget {
  factory _FactFlight(YbFlight flight, {required Article article}) {
    final page = flight.page.size;
    return _FactFlight._(
      flight.progress,
      article: article,
      card: flight.card.size,
      page: page,
      band:
          flight.page.find<_AnswerBand>()?.$2 ??
          Rect.fromLTRB(0, page.height, page.width, page.height),
    );
  }

  const _FactFlight._(
    this.progress, {
    required this.article,
    required this.card,
    required this.page,
    required this.band,
  });

  final Animation<double> progress;
  final Article article;
  final Size card;
  final Size page;

  /// Letak pita jawaban di halaman.
  final Rect band;

  @override
  Widget build(BuildContext context) {
    final shape = FactCardShape.of(context, card.width);
    final inside = Size(shape.width, card.height - FactCardShape.edge * 2);
    final top = MediaQuery.paddingOf(context).top;
    final lean = _AnswerBand._lean(page.width);
    final hasPhoto = article.cardPhoto != null;
    final photo = FactCardPhoto(article: article);
    final question = FactQuestion(article: article, shape: shape);
    final padding = FactHeader._padding.copyWith(
      top: YbSheetHeader.topGap + top,
    );
    final bar = Padding(
      padding: padding,
      child: Align(
        alignment: Alignment.topCenter,
        child: YbNightBar(title: article.kind.label),
      ),
    );
    final title = Padding(
      padding: padding,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: _Question(article: article, still: false),
      ),
    );
    final answer = _Answer(article: article);
    final closed = YbDepth.pop(YbColors.night);
    final open = BoxDecoration(color: YbColors.night);
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final t = progress.value;
        // Tepi dan bayangannya hilang di awal, lembar halaman di bawah pita
        // baru terbuka sesudahnya.
        final early = (t / 0.4).clamp(0.0, 1.0);
        final late = ((t - 0.4) / 0.6).clamp(0.0, 1.0);
        final size = Size.lerp(card, page, t)!;
        final edge = (1 - early) * FactCardShape.edge;
        final height = size.height - edge * 2;
        final from = Offset.lerp(
          Offset(shape.top, 0),
          band.topLeft + Offset(0, lean),
          t,
        )!;
        final to = Offset.lerp(
          Offset(shape.foot, inside.height),
          band.topRight,
          t,
        )!;
        final low = band.top + lean;
        return Container(
          // Setelah kartunya terbuka, birunya hanya di belakang gambar: di
          // belakang semuanya ia terlihat sebagai garis tipis di tepi.
          decoration: early < 1
              ? BoxDecoration.lerp(closed, open, early)
              : null,
          padding: EdgeInsets.all(edge / 2),
          child: ClipRRect(
            borderRadius: BorderRadius.circular((1 - t) * (YbRadius.lg - 1.5)),
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  right: 0,
                  height: lerpDouble(height, low, late),
                  child: ColoredBox(color: YbColors.night),
                ),
                Positioned(
                  left: shape.photoLeft * (1 - Curves.easeOut.transform(early)),
                  top: 0,
                  right: 0,
                  height: lerpDouble(
                    height,
                    hasPhoto ? FactHeader._photo + top : band.top,
                    late,
                  ),
                  child: hasPhoto
                      ? YbShaded(
                          shades: [ybNightFade().scale(t)],
                          spill: 1,
                          child: photo,
                        )
                      : Opacity(opacity: ybCardText(t), child: photo),
                ),
                // Pertanyaannya turun bersama sekat, tepat di atasnya, jadi
                // tidak pernah terpotong panel.
                YbFlyingText(
                  size: Size(page.width, band.top),
                  offset: Offset(0, from.dy - low),
                  opacity: ((t - 0.5) / 0.4).clamp(0, 1),
                  child: title,
                ),
                YbFlyingText(
                  size: Size(page.width, band.top),
                  opacity: ((t - 0.65) / 0.3).clamp(0, 1),
                  child: bar,
                ),
                Positioned.fill(
                  child: ClipPath(
                    clipper: _BelowLine(from, to),
                    child: CustomPaint(
                      painter: _LimePainter(
                        top: band.top * t,
                        dotsFrom: lerpDouble(0.45, _AnswerBand._dotsFrom, t)!,
                      ),
                      child: Stack(
                        children: [
                          YbFlyingText(
                            size: inside,
                            opacity: ybCardText(t),
                            child: question,
                          ),
                          YbFlyingText(
                            size: band.size,
                            offset: Offset(0, height - band.height),
                            opacity: ((t - 0.5) / 0.4).clamp(0, 1),
                            child: answer,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: CustomPaint(
                    painter: _LinePainter(
                      from,
                      to,
                      sheet: lean * late,
                      below: YbColors.bg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Bagian kotaknya di sisi limau sekat [from]–[to]: di kirinya saat sekatnya
/// tegak, di bawahnya saat sudah rebah.
class _BelowLine extends CustomClipper<Path> {
  const _BelowLine(this.from, this.to);

  final Offset from;
  final Offset to;

  @override
  Path getClip(Size size) {
    final along = to - from;
    double side(Offset p) =>
        along.dx * (p.dy - from.dy) - along.dy * (p.dx - from.dx);
    final box = Offset.zero & size;
    final corners = [
      box.topLeft,
      box.topRight,
      box.bottomRight,
      box.bottomLeft,
    ];
    return Path()..addPolygon([
      for (final (i, a) in corners.indexed) ...[
        if (side(a) >= 0) a,
        if (corners[(i + 1) % 4] case final b when side(a) * side(b) < 0)
          Offset.lerp(a, b, side(a) / (side(a) - side(b)))!,
      ],
    ], true);
  }

  @override
  bool shouldReclip(_BelowLine old) => old.from != from || old.to != to;
}

/// Isi panel limau: warnanya dan titik cetaknya.
class _LimePainter extends CustomPainter {
  const _LimePainter({required this.top, required this.dotsFrom});

  final double top;
  final double dotsFrom;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(YbPalette.light.accent, BlendMode.srcOver);
    canvas.translate(0, top);
    paintPrintDots(canvas, Size(size.width, size.height - top), from: dotsFrom);
  }

  @override
  bool shouldRepaint(_LimePainter old) =>
      old.top != top || old.dotsFrom != dotsFrom;
}

/// Sekat putih, dan lembar halaman yang mulai terlihat miring di bawah pita.
class _LinePainter extends CustomPainter {
  const _LinePainter(
    this.from,
    this.to, {
    required this.sheet,
    required this.below,
  });

  final Offset from;
  final Offset to;
  final double sheet;
  final Color below;

  @override
  void paint(Canvas canvas, Size size) {
    if (sheet > 0) {
      canvas.drawPath(
        Path()
          ..moveTo(0, size.height)
          ..lineTo(size.width, size.height - sheet)
          ..lineTo(size.width, size.height)
          ..close(),
        Paint()..color = below,
      );
    }
    // Lewat jauh dari tepi, supaya ujungnya tidak pernah terlihat.
    final past = (to - from) * 4;
    canvas.drawLine(
      from - past,
      to + past,
      Paint()
        ..color = YbColors.onNight
        ..strokeWidth = _AnswerBand._line,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.from != from || old.to != to || old.sheet != sheet;
}

/// Pita limau miring berisi jawabannya, dengan sekat putih dan titik cetak
/// yang sama dengan kartunya.
class _AnswerBand extends StatelessWidget {
  const _AnswerBand({required this.article});

  final Article article;

  static const _dotsFrom = 0.74;
  static const _line = 5.0;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _BandPainter(below: YbColors.bg),
    child: _Answer(article: article),
  );

  /// Selisih tinggi sisi kiri dan kanan pita.
  static double _lean(double width) => (width * 0.06).clamp(18.0, 40.0);
}

class _Answer extends StatelessWidget {
  const _Answer({required this.article});

  final Article article;

  @override
  Widget build(BuildContext context) {
    final lean = _AnswerBand._lean(MediaQuery.sizeOf(context).width);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, lean + 14, 16, lean + 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (article.isQuestion) ...[
            Text(
              'Jawabannya',
              style: YbText.display(size: 18, color: YbColors.onAccent),
            ),
            const SizedBox(height: 4),
          ],
          Text(
            article.summary,
            style: YbText.body(
              size: 17,
              weight: FontWeight.w600,
              color: YbColors.onAccent,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _BandPainter extends CustomPainter {
  const _BandPainter({required this.below});

  /// Warna halaman di bawah pita.
  final Color below;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final lean = _AnswerBand._lean(w);
    canvas.drawPath(
      Path()
        ..moveTo(0, h)
        ..lineTo(w, h - lean)
        ..lineTo(w, h + 1)
        ..lineTo(0, h + 1)
        ..close(),
      Paint()..color = below,
    );
    final band = Path()
      ..moveTo(0, lean)
      ..lineTo(w, 0)
      ..lineTo(w, h - lean)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(band, Paint()..color = YbPalette.light.accent);
    canvas.save();
    canvas.clipPath(band);
    paintPrintDots(canvas, size, from: _AnswerBand._dotsFrom);
    canvas.restore();
    // Sekatnya sedikit lewat tepi layar supaya ujungnya tidak terlihat.
    canvas.drawLine(
      Offset(-8, lean + 8 * lean / w),
      Offset(w + 8, -8 * lean / w),
      Paint()
        ..color = YbColors.onNight
        ..strokeWidth = _AnswerBand._line,
    );
  }

  @override
  bool shouldRepaint(_BandPainter old) => old.below != below;
}
