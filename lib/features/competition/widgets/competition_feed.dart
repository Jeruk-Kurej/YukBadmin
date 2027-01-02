import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show ybNarrow;
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart' show formatLongDate, monthNames;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/competition_models.dart';
import 'competition_poster.dart';

String _fee(Competition c) =>
    c.entryFee == 0 ? 'Gratis' : formatRupiah(c.entryFee);

void _open(BuildContext context, Competition c, String tag) =>
    context.push('/info-lomba/${c.id}', extra: tag);

/// Lomba terdekat, paling atas di Info lomba: posternya selebar layar, lalu
/// tanggal, batas daftar, dan biayanya di biru malam.
class CompetitionLead extends ConsumerWidget {
  const CompetitionLead({super.key, required this.competition});

  final Competition competition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = competition;
    final now = ref.watch(nowProvider)();
    final screen = MediaQuery.sizeOf(context);
    final height = math.min(
      screen.width * (c.posterPath == null ? CompetitionPoster.artRatio : 1.2),
      screen.height * 0.7,
    );
    final days = competitionDays(c.startDate, c.endDate);
    final soft = YbText.body(size: 14, color: YbBrand.nightMuted);
    final when = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          competitionCountdown(c, now),
          style: YbText.body(
            size: 14,
            weight: FontWeight.w600,
            color: YbColors.accent,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            days,
            style: YbText.score(size: 46, color: YbColors.onNight),
          ),
        ),
      ],
    );
    final until = YbText.body(
      size: 13,
      weight: FontWeight.w600,
      color: YbColors.onNight,
    );
    final deadline = c.registrationOpen(now)
        ? 'Daftar sampai ${formatLongDate(c.registrationDeadline)}'
        : 'Pendaftaran ditutup';
    final place = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(c.title, style: YbText.display(size: 20, color: YbColors.onNight)),
        const SizedBox(height: 2),
        Text('${c.venue}, ${c.city}', style: soft),
      ],
    );
    final fee = Text(
      _fee(c),
      style: YbText.score(size: 25, color: YbColors.onNight),
    );
    final narrow = ybNarrow(context);
    return Semantics(
      container: true,
      button: true,
      label:
          '${c.title}. ${competitionCountdown(c, now)}, '
          '${competitionDays(c.startDate, c.endDate, year: true)}. '
          '${c.venue}, ${c.city}. $deadline. ${_fee(c)}',
      excludeSemantics: true,
      child: YbSharedSource(
        builder: (context, tag) => Material(
          color: YbColors.night,
          child: InkWell(
            onTap: () => _open(context, c, tag),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: height,
                  child: YbShared(tag: tag, picture: CompetitionPoster(c)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                  child: narrow
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            when,
                            const SizedBox(height: 8),
                            place,
                            const SizedBox(height: 10),
                            Text(deadline, style: until),
                            const SizedBox(height: 4),
                            fee,
                          ],
                        )
                      : Column(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Expanded(child: when),
                                const SizedBox(width: 12),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 96,
                                  ),
                                  child: Text(
                                    deadline,
                                    style: until,
                                    textAlign: TextAlign.end,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: place),
                                const SizedBox(width: 12),
                                fee,
                              ],
                            ),
                          ],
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

/// Lomba berikutnya di Info lomba: poster kecil di kiri, tanpa kotak.
class CompetitionRow extends ConsumerWidget {
  const CompetitionRow({super.key, required this.competition});

  final Competition competition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = competition;
    final now = ref.watch(nowProvider)();
    final narrow = ybNarrow(context);
    final size = narrow ? const Size(96, 136) : const Size(126, 178);
    final note = YbText.body(size: 13, color: YbColors.muted);
    final month = DateUtils.isSameMonth(c.startDate, c.endDate);
    final open = c.registrationOpen(now);
    return Semantics(
      container: true,
      button: true,
      child: YbSharedSource(
        builder: (context, tag) => InkWell(
          onTap: () => _open(context, c, tag),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.fromSize(
                    size: size,
                    child: YbShared(
                      tag: tag,
                      radius: BorderRadius.circular(12),
                      picture: CompetitionPoster(c),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: size.height),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                !month
                                    ? competitionDays(c.startDate, c.endDate)
                                    : DateUtils.isSameDay(
                                        c.startDate,
                                        c.endDate,
                                      )
                                    ? '${c.startDate.day}'
                                    : '${c.startDate.day}–${c.endDate.day}',
                                style: YbText.score(size: 32),
                              ),
                            ),
                            if (month)
                              Text(
                                '${monthNames[c.startDate.month - 1]} '
                                '${c.startDate.year}',
                                style: note,
                              ),
                            const SizedBox(height: 8),
                            Text(c.title, style: YbText.display(size: 18)),
                            const SizedBox(height: 3),
                            Text(c.venue, style: note),
                            const SizedBox(height: 12),
                          ],
                        ),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.end,
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            Text(_fee(c), style: YbText.score(size: 23)),
                            Text(
                              open
                                  ? 'Sampai ${shortDate(c.registrationDeadline)}'
                                  : 'Ditutup',
                              style: YbText.body(
                                size: 13,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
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

/// Lomba yang sudah selesai: poster kecil, nama, tanggal, dan tempatnya.
class FinishedCompetitionRow extends StatelessWidget {
  const FinishedCompetitionRow({super.key, required this.competition});

  final Competition competition;

  @override
  Widget build(BuildContext context) {
    final c = competition;
    return Semantics(
      container: true,
      button: true,
      child: YbSharedSource(
        builder: (context, tag) => InkWell(
          onTap: () => _open(context, c, tag),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 16, 10, 14),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 72,
                    height: 100,
                    child: YbShared(
                      tag: tag,
                      radius: BorderRadius.circular(8),
                      picture: CompetitionPoster(c, thumb: true),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(c.title, style: YbText.display(size: 17)),
                      const SizedBox(height: 3),
                      Text(
                        competitionDays(
                          c.startDate,
                          c.endDate,
                          year: true,
                          long: true,
                        ),
                        style: YbText.label(),
                      ),
                      Text(c.venue, style: YbText.label()),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: YbColors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
