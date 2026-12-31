import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/photo.dart'
    show PhotoPlace, YbPhoto, showPhotoViewer;
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/yb_brand.dart' show YbNightBar, YbSheetHeader;
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart' show monthNames;
import '../../pb/data/pb_models.dart' show dayNames;
import '../data/competition_models.dart';

/// Kepala detail lomba: judul, penyelenggara, dan papan skor tanggalnya.
/// Poster (kalau ada) tampil utuh di samping judul; ditekan untuk
/// memperbesarnya.
class CompetitionHeader extends StatelessWidget {
  const CompetitionHeader({
    super.key,
    required this.competition,
    required this.now,
    required this.title,
    this.tag,
  });

  final Competition competition;
  final DateTime now;

  /// Judul bilah teratas.
  final String title;

  /// Penanda kartu yang dibuka. Yang berpindah dari kartunya: posternya, atau
  /// lembar tanggalnya kalau tidak ada poster.
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final c = competition;
    final poster = c.posterPath;
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            c.title,
            style: YbText.hero(
              size: poster == null ? 28 : 24,
              color: YbColors.onNight,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'oleh ${c.organizer}',
          style: YbText.body(
            size: 14,
            color: YbColors.onNight.withValues(alpha: 0.78),
          ),
        ),
        if (c.promoted) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: YbColors.onNight.withValues(alpha: 0.5),
              ),
            ),
            child: Text(
              'Promosi',
              style: YbText.body(
                size: 12,
                weight: FontWeight.w600,
                color: YbColors.onNight,
              ),
            ),
          ),
        ],
      ],
    );
    return YbSheetHeader(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          YbNightBar(title: title),
          const SizedBox(height: 16),
          if (poster == null)
            name
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Poster(poster, tag: tag),
                const SizedBox(width: 16),
                Expanded(child: name),
              ],
            ),
          const SizedBox(height: 22),
          CompetitionScoreboard(
            competition: c,
            now: now,
            tag: poster == null ? tag : null,
          ),
        ],
      ),
    );
  }
}

class _Poster extends StatelessWidget {
  const _Poster(this.path, {this.tag});

  final String path;
  final String? tag;

  static final _radius = BorderRadius.circular(YbRadius.md);

  @override
  Widget build(BuildContext context) {
    final edge = BorderSide(color: YbColors.onNight.withValues(alpha: 0.4));
    final picture = YbPhoto(
      path: path,
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      fallback: ColoredBox(color: YbBrand.nightRaised),
    );
    void open(BuildContext context) => showPhotoViewer(
      context,
      [path],
      place: const PhotoPlace(
        alignment: Alignment.topCenter,
        corner: YbRadius.md,
      ),
    );
    return Semantics(
      // Berdiri sendiri, supaya judul lomba tidak terbaca sebagai nama tombolnya.
      container: true,
      button: true,
      label: 'Perbesar poster',
      excludeSemantics: true,
      onTap: () => open(context),
      child: SizedBox(
        width: 126,
        height: 168,
        child: YbShared(
          tag: tag,
          radius: _radius,
          edge: edge,
          picture: picture,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: _radius,
              border: Border.fromBorderSide(edge),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                picture,
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: YbColors.night.withValues(alpha: 0.75),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.zoom_out_map_rounded,
                      size: 18,
                      color: YbColors.onNight,
                    ),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: Builder(
                    builder: (context) => InkWell(
                      key: const Key('poster-lomba'),
                      onTap: () => open(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tanggal lomba di papan skor balik: satu angka untuk lomba sehari, dua
/// angka (mulai dan selesai) untuk lomba beberapa hari.
class CompetitionScoreboard extends StatelessWidget {
  const CompetitionScoreboard({
    super.key,
    required this.competition,
    required this.now,
    this.tag,
  });

  final Competition competition;
  final DateTime now;

  /// Penanda lembar tanggal di kartunya.
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final start = competition.startDate;
    final end = competition.endDate;
    final oneDay = DateUtils.isSameDay(start, end);
    final sameMonth = DateUtils.isSameMonth(start, end);
    final finished = competition.isFinished(now);
    final days = oneDay
        ? dayNames[start.weekday]!
        : '${dayNames[start.weekday]}–${dayNames[end.weekday]}';
    final range = competitionDateRange(start, end);
    final countdown = competitionCountdown(competition, now);
    final soft = YbColors.onNight.withValues(alpha: 0.78);
    // Satu kalimat utuh untuk pembaca layar, bukan angka dan tulisan lepas.
    return Semantics(
      container: true,
      label: '$days, $range. $countdown',
      excludeSemantics: true,
      child: Row(
        children: [
          YbShared.custom(
            tag: tag,
            flight: (flight) => _SheetFlight(
              flight.progress,
              front: (shade) => FlipDigits(
                '${start.day}',
                width: 54,
                caption: monthAbbr(start),
                shade: shade,
              ),
              next: FlipDigits('${start.day}'),
            ),
            child: FlipDigits('${start.day}'),
          ),
          if (!oneDay) ...[
            Container(
              width: 10,
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              color: YbColors.onNight,
            ),
            FlipDigits('${end.day}'),
          ],
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                YbFitText(
                  days,
                  minSize: 13,
                  style: YbText.body(
                    size: 16,
                    weight: FontWeight.w600,
                    color: YbColors.onNight,
                  ),
                ),
                Text(
                  sameMonth
                      ? '${monthNames[start.month - 1]} ${start.year}'
                      : range,
                  style: YbText.body(size: 14, color: soft),
                ),
                const SizedBox(height: 4),
                Text(
                  countdown,
                  style: YbText.body(
                    size: 14,
                    weight: FontWeight.w700,
                    color: finished ? soft : YbColors.accent,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Lembar tanggal di kartu lomba yang berpindah ke papan skor. Di jalan,
/// lembarnya dibalik ke atas seperti papan skor sungguhan, dan lembar
/// berikutnya sudah ada di bawahnya.
class _SheetFlight extends StatelessWidget {
  const _SheetFlight(this.progress, {required this.front, required this.next});

  final Animation<double> progress;

  /// Lembar yang dibalik. Makin terangkat, makin gelap, supaya tepinya
  /// terlihat di atas lembar berikutnya.
  final Widget Function(double shade) front;
  final Widget next;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: progress,
    child: FittedBox(fit: BoxFit.fill, child: next),
    builder: (context, next) {
      final lift = ((progress.value - 0.15) / 0.6).clamp(0.0, 1.0);
      return Stack(
        fit: StackFit.expand,
        children: [
          if (lift > 0) next!,
          if (lift < 1)
            Transform(
              // Berputar di cincin penggantungnya.
              alignment: const Alignment(0, -0.88),
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.004)
                ..rotateX(lift * math.pi / 2),
              child: FittedBox(fit: BoxFit.fill, child: front(lift * 0.4)),
            ),
        ],
      );
    },
  );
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

/// Pendaftaran dan tempatnya: biaya dan batas daftar berdampingan, lalu
/// tempat lomba yang membuka peta.
class CompetitionEntryCard extends StatelessWidget {
  const CompetitionEntryCard({
    super.key,
    required this.competition,
    required this.now,
    required this.onMap,
  });

  final Competition competition;
  final DateTime now;
  final VoidCallback onMap;

  @override
  Widget build(BuildContext context) {
    final c = competition;
    final deadline = shortDate(c.registrationDeadline);
    final open = c.registrationOpen(now);
    final free = c.entryFee == 0;

    Widget cell(String label, String value, String? note) => MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: YbText.body(size: 13, color: YbColors.muted)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                softWrap: false,
                style: YbText.score(size: 30),
              ),
            ),
            if (note != null) ...[
              const SizedBox(height: 4),
              Text(note, style: YbText.body(size: 13, color: YbColors.muted)),
            ],
          ],
        ),
      ),
    );

    return YbGroup(
      look: YbCardLook.edged,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: cell(
                  'Biaya daftar',
                  free ? 'Gratis' : formatRupiah(c.entryFee),
                  free ? null : 'Dibayar ke panitia',
                ),
              ),
              VerticalDivider(
                width: 1,
                indent: 16,
                endIndent: 16,
                color: YbColors.line,
              ),
              Expanded(
                child: open
                    ? cell(
                        'Daftar terakhir',
                        deadline,
                        '${dayNames[c.registrationDeadline.weekday]}, '
                            '${registrationCountdown(c, now).toLowerCase()}',
                      )
                    : cell('Pendaftaran', 'Ditutup', 'Terakhir $deadline'),
              ),
            ],
          ),
        ),
        Semantics(
          container: true,
          button: true,
          label: '${c.venue}, ${c.city}. Buka di Google Maps',
          excludeSemantics: true,
          onTap: onMap,
          child: InkWell(
            onTap: onMap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.venue,
                          style: YbText.body(size: 16, weight: FontWeight.w600),
                        ),
                        Text(
                          '${c.city} · Buka di Google Maps',
                          style: YbText.body(size: 13, color: YbColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(Icons.map_outlined, size: 24, color: YbColors.primary),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Kategori yang dipertandingkan, masing-masing dengan lapangan kecil yang
/// menunjukkan jumlah pemainnya.
class CompetitionEvents extends StatelessWidget {
  const CompetitionEvents(this.categories, {super.key});

  final String categories;

  @override
  Widget build(BuildContext context) {
    final events = splitCompetitionCategories(categories);
    if (events.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const YbSectionTitle('Yang dipertandingkan'),
        const SizedBox(height: 6),
        for (final (i, event) in events.indexed) ...[
          if (i > 0) Divider(height: 1, indent: 72, color: YbColors.line),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                _MiniCourt(
                  players: playersPerSide(event.name),
                  mixed: event.name.toLowerCase().contains('campuran'),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(event.name, style: YbText.body(size: 16)),
                      if (event.limits case final limits when limits.isNotEmpty)
                        Text(
                          limits[0].toUpperCase() + limits.substring(1),
                          style: YbText.body(size: 14, color: YbColors.muted),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Lapangan kecil dilihat dari atas dengan pemainnya sebagai titik.
class _MiniCourt extends StatelessWidget {
  const _MiniCourt({required this.players, required this.mixed});

  final int? players;

  /// Ganda campuran: dua warna di tiap sisi.
  final bool mixed;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 56,
      height: 34,
      child: CustomPaint(painter: _MiniCourtPainter(players ?? 0, mixed)),
    ),
  );
}

class _MiniCourtPainter extends CustomPainter {
  const _MiniCourtPainter(this.players, this.mixed);

  final int players;
  final bool mixed;

  @override
  void paint(Canvas canvas, Size size) {
    final court = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(6),
    );
    canvas.drawRRect(court, Paint()..color = YbBrand.nightRaised);
    final line = Paint()
      ..color = YbColors.onNight.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    final inner = Rect.fromLTRB(3.5, 3.5, size.width - 3.5, size.height - 3.5);
    canvas
      ..drawRect(inner, line..style = PaintingStyle.stroke)
      ..drawLine(
        Offset(size.width / 2, 0),
        Offset(size.width / 2, size.height),
        Paint()
          ..color = YbColors.onNight
          ..strokeWidth = 1.5,
      );
    // Letak pemain di sisi kiri; sisi kanan bayangan cerminnya.
    final spots = switch (players) {
      1 => const [Offset(0.27, 0.5)],
      2 => const [Offset(0.2, 0.32), Offset(0.34, 0.68)],
      3 => const [Offset(0.16, 0.5), Offset(0.34, 0.28), Offset(0.34, 0.72)],
      _ => const <Offset>[],
    };
    for (final (i, spot) in spots.indexed) {
      final dot = Paint()
        ..color = mixed && i.isOdd ? YbColors.onNight : YbColors.accent;
      final at = Offset(spot.dx * size.width, spot.dy * size.height);
      canvas
        ..drawCircle(at, 3.4, dot)
        ..drawCircle(Offset(size.width - at.dx, size.height - at.dy), 3.4, dot);
    }
  }

  @override
  bool shouldRepaint(_MiniCourtPainter old) =>
      old.players != players || old.mixed != mixed;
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
