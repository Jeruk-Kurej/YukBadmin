import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/photo.dart' show YbPhoto;
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/competition_models.dart';
import '../state/competition_providers.dart';

/// Kotak tanggal lomba: bulan singkat kapital kecil dan tanggal papan skor,
/// sama dengan kotak tanggal di Jadwal pengurus.
class CompetitionDateBox extends StatelessWidget {
  const CompetitionDateBox({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    // Cap tanggal bergaya stiker: tepi dan bayangan tegas, sedikit miring.
    return Transform.rotate(
      angle: -0.05,
      child: Container(
        width: 56,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: YbColors.accent,
          borderRadius: BorderRadius.circular(YbRadius.md),
          border: Border.all(color: YbDepth.popEdge, width: 1.5),
          boxShadow: [
            BoxShadow(color: YbDepth.popEdge, offset: const Offset(2, 3)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              monthAbbr(date),
              style: YbText.body(
                size: 11,
                weight: FontWeight.w700,
                color: YbColors.onAccent,
              ),
            ),
            Text(
              '${date.day}',
              style: YbText.score(size: 22, color: YbColors.onAccent),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu lomba. Seluruh kartu ditekan untuk membuka detail. Bertepi tegas
/// tanpa bayangan; sorotannya cap tanggal stiker.
class CompetitionCard extends ConsumerWidget {
  const CompetitionCard({super.key, required this.competition, this.width});

  final Competition competition;

  /// Lebar tetap untuk baris yang digeser. Null berarti selebar induknya.
  final double? width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = competition;
    final now = ref.watch(nowProvider)();
    final open = c.registrationOpen(now);
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (c.promoted) ...[
          Text(
            'Promosi',
            style: YbText.body(
              size: 12,
              weight: FontWeight.w600,
              color: YbColors.muted,
            ),
          ),
          const SizedBox(height: 2),
        ],
        Text(
          c.title,
          style: YbText.display(size: 17),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        Text(
          '${c.city} · ${c.venue}',
          style: YbText.body(size: 13, color: YbColors.muted),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        // Di baris yang digeser, batas daftar rata bawah.
        if (width != null) const Spacer(),
        const SizedBox(height: 8),
        Text(
          open
              ? 'Daftar sampai ${shortDate(c.registrationDeadline)}'
              : 'Pendaftaran ditutup',
          style: YbText.body(
            size: 13,
            weight: FontWeight.w600,
            color: open ? YbColors.primary : YbColors.muted,
          ),
        ),
      ],
    );
    final detailsPadded = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: details,
    );
    final poster = c.posterPath;
    final card = poster == null
        ? YbCard(
            look: YbCardLook.edged,
            onTap: () => context.push('/info-lomba/${c.id}'),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CompetitionDateBox(date: c.startDate),
                const SizedBox(width: 12),
                Expanded(child: details),
              ],
            ),
          )
        // Dengan poster: poster di atas (bagian atasnya, tempat judul poster
        // biasanya berada), kotak tanggal menempel di pojoknya.
        : YbCard(
            look: YbCardLook.edged,
            onTap: () => context.push('/info-lomba/${c.id}'),
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 160,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ExcludeSemantics(
                        child: YbPhoto(
                          path: poster,
                          alignment: Alignment.topCenter,
                          fallback: ColoredBox(color: YbColors.primarySoft),
                        ),
                      ),
                      Positioned(
                        left: 12,
                        top: 12,
                        child: CompetitionDateBox(date: c.startDate),
                      ),
                    ],
                  ),
                ),
                if (width == null)
                  detailsPadded
                else
                  Expanded(child: detailsPadded),
              ],
            ),
          );
    return width == null ? card : SizedBox(width: width, child: card);
  }
}

/// Seksi Info lomba di Beranda. Tidak tampil kalau belum ada lomba.
class CompetitionSection extends ConsumerWidget {
  const CompetitionSection({super.key});

  static const _max = 6;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(publicCompetitionsProvider).value ?? const [];
    if (list.isEmpty) return const SizedBox.shrink();
    final cardWidth = (MediaQuery.sizeOf(context).width * 0.78).clamp(
      240.0,
      320.0,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: YbSectionTitle(
              'Info lomba',
              action: 'Lihat semua',
              onAction: () => context.push('/info-lomba'),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, c) in list.take(_max).indexed) ...[
                    if (i > 0) const SizedBox(width: 12),
                    CompetitionCard(competition: c, width: cardWidth),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
