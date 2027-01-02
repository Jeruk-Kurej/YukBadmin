import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show ybNarrow;
import '../../../core/widgets/photo.dart'
    show PhotoPlace, YbPhoto, showPhotoViewer;
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/yb_brand.dart' show YbNightBar, YbSheetHeader;
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart' show formatLongDate;
import '../../manage/pages/manage_widgets.dart' show groupRupiah;
import '../../pb/data/pb_models.dart' show dayNames;
import '../data/competition_models.dart';
import 'competition_poster.dart';

/// Kepala detail lomba. Dengan poster: posternya selebar layar setinggi
/// aslinya, ditekan untuk memperbesar. Tanpa poster: bilah judul, lalu poster
/// bawaannya.
class CompetitionHeader extends StatelessWidget {
  const CompetitionHeader({
    super.key,
    required this.competition,
    required this.title,
    this.tag,
  });

  final Competition competition;

  /// Judul bilah teratas.
  final String title;

  /// Penanda kartu yang dibuka; posternya yang berpindah dari sana.
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final c = competition;
    final screen = MediaQuery.sizeOf(context);
    final tallest = screen.height * 0.85;
    if (c.posterPath == null) {
      return YbSheetHeader(
        foot: SizedBox(
          height: math.min(screen.width * CompetitionPoster.artRatio, tallest),
          child: YbShared(tag: tag, picture: CompetitionPoster(c)),
        ),
        child: YbNightBar(title: title),
      );
    }
    final back = Positioned(
      left: 16,
      top: MediaQuery.paddingOf(context).top + 8,
      child: const YbBackButton(onPhoto: true),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ybOverlay(lightStatus: true, lightNav: YbColors.isDark),
      child: Stack(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: screen.width,
              minHeight: math.min(screen.width * 1.2, tallest),
              maxHeight: math.min(screen.width * 1.8, tallest),
            ),
            child: YbShared(
              tag: tag,
              picture: CompetitionPoster(c),
              above: Stack(children: [back]),
              child: _ZoomPoster(c),
            ),
          ),
          back,
        ],
      ),
    );
  }
}

class _ZoomPoster extends StatelessWidget {
  const _ZoomPoster(this.competition);

  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final c = competition;
    void open() => showPhotoViewer(context, [
      c.posterPath!,
    ], place: const PhotoPlace(alignment: Alignment.topCenter));
    return Semantics(
      // Berdiri sendiri, supaya judul lomba tidak terbaca sebagai nama tombolnya.
      container: true,
      button: true,
      label: 'Perbesar poster',
      excludeSemantics: true,
      onTap: open,
      child: GestureDetector(
        key: const Key('poster-lomba'),
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            ColoredBox(
              color: YbBrand.poster,
              child: YbPhoto(
                path: c.posterPath,
                alignment: Alignment.topCenter,
                ownHeight: true,
                fallback: CompetitionArt(
                  title: c.title,
                  start: c.startDate,
                  end: c.endDate,
                ),
              ),
            ),
            Positioned(
              right: 16,
              bottom: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.67),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  'Tekan untuk perbesar',
                  style: YbText.body(
                    size: 13,
                    weight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pita di bawah poster lomba yang sudah lewat.
class CompetitionFinishedBand extends StatelessWidget {
  const CompetitionFinishedBand({super.key});

  @override
  Widget build(BuildContext context) => Container(
    color: YbColors.quiet,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    child: Row(
      children: [
        Icon(Icons.flag_outlined, size: 22, color: YbColors.muted),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Lomba ini sudah selesai',
            style: YbText.body(size: 15, weight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

/// Kapan mainnya, batas daftarnya, dan biayanya. Berdampingan, atau turun baris
/// kalau tidak muat.
class CompetitionFacts extends StatelessWidget {
  const CompetitionFacts({
    super.key,
    required this.competition,
    required this.now,
  });

  final Competition competition;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = competition;
    final finished = c.isFinished(now);
    final oneDay = DateUtils.isSameDay(c.startDate, c.endDate);
    final days = oneDay
        ? dayNames[c.startDate.weekday]!
        : '${dayNames[c.startDate.weekday]}–${dayNames[c.endDate.weekday]}';
    final deadline = c.registrationDeadline;
    final open = c.registrationOpen(now);
    final fee = c.entryFee == 0
        ? 'Gratis'
        : c.entryFee % 1000 == 0
        ? formatRupiahShort(c.entryFee).replaceFirst('Rp', '')
        : groupRupiah(c.entryFee);
    Widget fact(String label, String value, {required String spoken}) =>
        Semantics(
          container: true,
          label: '$label, $spoken',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: YbText.label()),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value, style: YbText.score(size: 27)),
              ),
            ],
          ),
        );
    final facts = [
      fact(
        'Main',
        competitionDays(c.startDate, c.endDate, year: finished),
        spoken:
            '$days, '
            '${competitionDays(c.startDate, c.endDate, year: true, long: true)}'
            '. ${competitionCountdown(c, now)}',
      ),
      if (!finished)
        open
            ? fact(
                'Daftar terakhir',
                competitionDays(deadline, deadline),
                spoken:
                    '${formatLongDate(deadline)}, '
                    '${registrationCountdown(c, now).toLowerCase()}',
              )
            : fact(
                'Pendaftaran',
                'Ditutup',
                spoken: 'ditutup sejak ${formatLongDate(deadline)}',
              ),
      fact(
        'Biaya',
        fee,
        spoken: c.entryFee == 0 ? 'gratis' : formatRupiah(c.entryFee),
      ),
    ];
    if (ybNarrow(context)) {
      return Wrap(spacing: 20, runSpacing: 10, children: facts);
    }
    // Sebaris; mengecil sedikit kalau tanggalnya panjang.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, fact) in facts.indexed) ...[
            if (i > 0) const SizedBox(width: 22),
            fact,
          ],
        ],
      ),
    );
  }
}

/// Tempat lombanya; ditekan membuka Google Maps.
class CompetitionPlace extends StatelessWidget {
  const CompetitionPlace({
    super.key,
    required this.competition,
    required this.onMap,
  });

  final Competition competition;
  final VoidCallback onMap;

  @override
  Widget build(BuildContext context) {
    final c = competition;
    return Semantics(
      container: true,
      button: true,
      label: '${c.venue}, ${c.city}. Buka di Google Maps',
      excludeSemantics: true,
      onTap: onMap,
      child: YbCard(
        onTap: onMap,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(Icons.place_outlined, size: 23, color: YbColors.primary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.venue,
                    style: YbText.body(size: 15, weight: FontWeight.w600),
                  ),
                  Text(c.city, style: YbText.label()),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.map_outlined, size: 22, color: YbColors.primary),
          ],
        ),
      ),
    );
  }
}

/// Kategori yang dipertandingkan. Yang tanpa batas usia dan level diringkas per
/// jenis dengan lapangan kecilnya; selain itu ditulis satu per satu.
class CompetitionEvents extends StatelessWidget {
  const CompetitionEvents(this.categories, {super.key});

  final String categories;

  @override
  Widget build(BuildContext context) {
    final events = splitCompetitionCategories(categories);
    if (events.isEmpty) return const SizedBox.shrink();
    final groups = groupCompetitionCategories(events);
    Widget text(String name, String detail) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: YbText.body(size: 15, weight: FontWeight.w600)),
        if (detail.isNotEmpty)
          Text(
            detail[0].toUpperCase() + detail.substring(1),
            style: YbText.label(),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const YbSectionTitle('Yang dipertandingkan'),
        const SizedBox(height: 4),
        YbFlatList(
          children: groups == null
              ? [
                  for (final event in events)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: text(event.name, event.limits),
                    ),
                ]
              : [
                  for (final (kind, who, players) in groups)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          _MiniCourt(players),
                          const SizedBox(width: 16),
                          Expanded(child: text(kind, who)),
                        ],
                      ),
                    ),
                ],
        ),
      ],
    );
  }
}

/// Lapangan kecil dilihat dari atas dengan pemainnya sebagai titik.
class _MiniCourt extends StatelessWidget {
  const _MiniCourt(this.players);

  /// Jumlah pemain di tiap sisi.
  final int players;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size(86, 43.6),
      painter: _MiniCourtPainter(players),
    ),
  );
}

class _MiniCourtPainter extends CustomPainter {
  const _MiniCourtPainter(this.players);

  final int players;

  @override
  void paint(Canvas canvas, Size size) {
    // Ukuran gambar aslinya 280 × 142, lapangannya mulai di (6, 6).
    canvas
      ..scale(size.width / 280, size.height / 142)
      ..translate(6, 6);
    const floor = Rect.fromLTRB(4, 4, 264, 126);
    canvas
      ..drawRRect(
        RRect.fromLTRBR(-6, -6, 274, 136, const Radius.circular(7)),
        Paint()..color = YbBrand.courtDeep,
      )
      ..drawRect(
        floor,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [YbBrand.courtBright, YbBrand.court],
          ).createShader(floor),
      );
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.78)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawRect(floor, line);
    for (final (x1, y1, x2, y2) in const [
      (4.0, 13.0, 264.0, 13.0),
      (4.0, 117.0, 264.0, 117.0),
      (19.0, 4.0, 19.0, 126.0),
      (249.0, 4.0, 249.0, 126.0),
      (94.0, 4.0, 94.0, 126.0),
      (174.0, 4.0, 174.0, 126.0),
      (4.0, 65.0, 94.0, 65.0),
      (174.0, 65.0, 264.0, 65.0),
    ]) {
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), line);
    }
    canvas.drawLine(
      const Offset(134, -2),
      const Offset(134, 132),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 3.4,
    );
    for (final at in [
      const Offset(56, 35),
      const Offset(212, 95),
      if (players > 1) ...const [Offset(56, 95), Offset(212, 35)],
      if (players > 2) ...const [Offset(106, 65), Offset(162, 65)],
    ]) {
      canvas
        ..drawCircle(
          at + const Offset(2, 3),
          11.5,
          Paint()..color = Colors.black.withValues(alpha: 0.22),
        )
        ..drawCircle(at, 11.5, Paint()..color = YbPalette.light.accent);
    }
  }

  @override
  bool shouldRepaint(_MiniCourtPainter old) => old.players != players;
}

/// Satu lembar angka papan skor: kartu limau dengan lipatan di tengah dan
/// dua cincin penggantung di atasnya.
class FlipDigits extends StatelessWidget {
  const FlipDigits(
    this.text, {
    super.key,
    this.width = 64,
    this.caption,
    this.shade = 0,
  });

  final String text;
  final double width;

  /// Tulisan kecil di atas angka, misalnya "JAN".
  final String? caption;

  /// Seberapa gelap lembarnya, dari 0 sampai 1.
  final double shade;

  @override
  Widget build(BuildContext context) {
    final height = width * 1.14;
    final ring = width * 0.075;
    return SizedBox(
      width: width,
      height: height + ring,
      child: Stack(
        children: [
          Positioned.fill(
            top: ring,
            child: Container(
              decoration: BoxDecoration(
                color: Color.lerp(YbColors.accent, YbColors.night, shade),
                borderRadius: BorderRadius.circular(width * 0.18),
              ),
              padding: EdgeInsets.fromLTRB(
                width * 0.08,
                width * 0.12,
                width * 0.08,
                width * 0.05,
              ),
              child: Column(
                children: [
                  if (caption != null)
                    Text(
                      caption!,
                      textScaler: TextScaler.noScaling,
                      style: YbText.body(
                        size: width * 0.21,
                        weight: FontWeight.w700,
                        color: YbColors.onAccent,
                        height: 1.1,
                      ),
                    ),
                  Expanded(
                    child: FittedBox(
                      child: Text(
                        text,
                        textScaler: TextScaler.noScaling,
                        style: YbText.score(
                          size: width * 0.8,
                          color: YbColors.onAccent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _FlipPainter(ring: ring, fold: caption == null),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlipPainter extends CustomPainter {
  const _FlipPainter({required this.ring, required this.fold});

  /// Tinggi cincin yang menonjol di atas kartunya.
  final double ring;

  /// Garis lipatan di tengah angka.
  final bool fold;

  @override
  void paint(Canvas canvas, Size size) {
    final dark = Paint()..color = YbColors.night;
    if (fold) {
      final y = ring + (size.height - ring) / 2;
      canvas.drawRect(
        Rect.fromLTWH(0, y - 0.75, size.width, 1.5),
        Paint()..color = YbColors.night.withValues(alpha: 0.55),
      );
      // Lekukan di kedua ujung lipatannya.
      final notch = size.width * 0.045;
      canvas
        ..drawCircle(Offset(0, y), notch, dark)
        ..drawCircle(Offset(size.width, y), notch, dark);
    }
    final metal = Paint()
      ..color = YbColors.onNight
      ..strokeWidth = size.width * 0.05
      ..strokeCap = StrokeCap.round;
    for (final x in [size.width * 0.3, size.width * 0.7]) {
      canvas
        ..drawCircle(Offset(x, ring * 2), size.width * 0.045, dark)
        ..drawLine(Offset(x, ring * 0.4), Offset(x, ring * 2), metal);
    }
  }

  @override
  bool shouldRepaint(_FlipPainter old) => old.ring != ring || old.fold != fold;
}

/// Tahap promosi lomba sebagai empat ruas; yang sudah dilewati terisi.
class PromoTrack extends StatelessWidget {
  const PromoTrack({super.key, required this.step});

  /// Urutan di [promoSteps].
  final int step;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Tahap ${step + 1} dari ${promoSteps.length}, ${promoSteps[step]}',
    excludeSemantics: true,
    child: Row(
      children: [
        for (var i = 0; i < promoSteps.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                color: i <= step ? YbBrand.limeDot : YbColors.line,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}
