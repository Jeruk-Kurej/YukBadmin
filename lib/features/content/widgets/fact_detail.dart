import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/mascot.dart';
import '../../../core/widgets/photo.dart' show YbPhoto, ZoomablePhoto;
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/yb_brand.dart'
    show YbNightBar, YbSheetHeader, ybNightFade;
import '../data/content_models.dart';
import 'article_art.dart' show TopicTile;
import 'fact_card.dart';
import 'fact_items.dart' show FactNumber;
import 'legend_card.dart' show YbPhotoBack;

/// Kepala Detail Tahukah Kamu?: pertanyaannya di biru malam, lalu jawabannya
/// langsung di panel limau di bawahnya. Lanjutan [FactCard], dengan foto yang
/// sama.
class FactHeader extends StatelessWidget {
  const FactHeader({super.key, required this.article, this.tag});

  final Article article;

  /// Penanda kartu yang dibuka (lihat [YbShared]).
  final String? tag;

  /// Tinggi fotonya di bawah status bar.
  static double _photo(BuildContext context) =>
      math.min(396, MediaQuery.sizeOf(context).height * 0.5);
  static const _padding = EdgeInsets.fromLTRB(20, YbSheetHeader.topGap, 20, 0);

  @override
  Widget build(BuildContext context) {
    final a = article;
    final photo = _photo(context);
    return YbSheetHeader(
      padding: _padding,
      coverHeight: photo,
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
      child: a.cardPhoto == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                YbNightBar(title: a.kind.label),
                const SizedBox(height: 16),
                _Question(article: a),
              ],
            )
          : ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: photo - YbSheetHeader.topGap,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const YbPhotoBack(),
                  Padding(
                    padding: const EdgeInsets.only(top: 60),
                    child: _Question(article: a),
                  ),
                ],
              ),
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
            padding: const EdgeInsets.only(bottom: 20),
            child: Semantics(
              header: true,
              child: Text(
                article.title,
                style: YbText.display(
                  size: 28,
                  color: YbColors.onNight,
                  height: 1.12,
                ),
              ),
            ),
          ),
        ),
        if (mascot)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: still
                ? Transform.translate(
                    offset: const Offset(4, 0),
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

/// [FactCard] yang membuka menjadi [FactHeader]: sekat miringnya berputar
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
    final top = MediaQuery.paddingOf(context).top;
    final photoHeight = FactHeader._photo(context) + top;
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
        child: hasPhoto
            ? const YbPhotoBack()
            : YbNightBar(title: article.kind.label),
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
    final closed = FactCardShape.card;
    final open = BoxDecoration(color: YbColors.night);
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final t = progress.value;
        // Bayangannya hilang di awal.
        final early = (t / 0.4).clamp(0.0, 1.0);
        final late = ((t - 0.4) / 0.6).clamp(0.0, 1.0);
        final size = Size.lerp(card, page, t)!;
        final height = size.height;
        final from = Offset.lerp(Offset(shape.top, 0), band.topLeft, t)!;
        final to = Offset.lerp(
          Offset(shape.foot, card.height),
          band.topRight,
          t,
        )!;
        final low = band.top;
        return Container(
          // Setelah kartunya terbuka, birunya hanya di belakang gambar: di
          // belakang semuanya ia terlihat sebagai garis tipis di tepi.
          decoration: early < 1
              ? BoxDecoration.lerp(closed, open, early)
              : null,
          child: ClipRRect(
            borderRadius: BorderRadius.circular((1 - t) * FactCardShape.radius),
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
                  left: shape.foot * (1 - Curves.easeOut.transform(early)),
                  top: 0,
                  right: 0,
                  height: lerpDouble(
                    height,
                    hasPhoto ? photoHeight : band.top,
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
                    child: ColoredBox(
                      color: YbPalette.light.accent,
                      child: Stack(
                        children: [
                          YbFlyingText(
                            size: card,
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

/// Panel limau berisi jawabannya. Yang jawabannya sebuah angka tampil besar
/// seperti papan skor; selebihnya kalimat jawabannya.
class _AnswerBand extends StatelessWidget {
  const _AnswerBand({required this.article});

  final Article article;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: YbPalette.light.accent,
    child: _Answer(article: article),
  );
}

class _Answer extends StatelessWidget {
  const _Answer({required this.article});

  final Article article;

  @override
  Widget build(BuildContext context) {
    final big = FactNumber.of(article);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (big == null)
            Text(
              article.summary,
              style: YbText.display(
                size: 21,
                color: YbColors.onAccent,
                height: 1.25,
              ),
            )
          else ...[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: big.number),
                    TextSpan(
                      text: ' ${big.unit}',
                      style: YbText.score(size: 38, color: YbColors.onAccent),
                    ),
                  ],
                ),
                style: YbText.score(size: 96, color: YbColors.onAccent),
              ),
            ),
            if (big.line.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                big.line,
                style: YbText.body(
                  size: 16,
                  weight: FontWeight.w600,
                  color: YbColors.onAccent,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
