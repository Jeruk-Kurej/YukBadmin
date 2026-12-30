import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart' show ybMinTap;
import '../../../app/theme.dart';
import '../../../core/widgets/photo.dart' show YbPhoto;
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/competition_models.dart';
import '../state/competition_providers.dart';
import 'competition_board.dart' show FlipDigits;

/// Kartu lomba. Seluruh kartu ditekan untuk membuka detail. Tanggalnya
/// lembar papan skor yang sama dengan di halaman detailnya.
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
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        Text(
          '${c.venue}, ${c.city}',
          style: YbText.body(size: 13, color: YbColors.muted),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        // Di baris yang digeser, batas daftar rata bawah.
        if (width != null) const Spacer(),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          children: [
            Text(
              c.entryFee == 0 ? 'Gratis' : 'Biaya ${formatRupiah(c.entryFee)}',
              style: YbText.body(size: 14, weight: FontWeight.w700),
            ),
            Text(
              open
                  ? 'Daftar sampai ${shortDate(c.registrationDeadline)}'
                  : 'Pendaftaran ditutup',
              style: YbText.body(
                size: 14,
                weight: FontWeight.w600,
                color: open ? YbColors.primary : YbColors.muted,
              ),
            ),
          ],
        ),
      ],
    );
    final detailsPadded = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: details,
    );
    final poster = c.posterPath;
    final date = FlipDigits(
      '${c.startDate.day}',
      width: 54,
      caption: monthAbbr(c.startDate),
    );
    Widget card(BuildContext context, String tag) => poster == null
        ? YbCard(
            look: YbCardLook.edged,
            onTap: () => context.push('/info-lomba/${c.id}', extra: tag),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                YbShared.custom(tag: tag, child: date),
                const SizedBox(width: 12),
                Expanded(child: details),
              ],
            ),
          )
        // Dengan poster: poster di atas (bagian atasnya, tempat judul poster
        // biasanya berada), kotak tanggal menempel di pojoknya.
        : YbCard(
            look: YbCardLook.edged,
            onTap: () => context.push('/info-lomba/${c.id}', extra: tag),
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 160,
                  child: YbShared(
                    tag: tag,
                    radius: const BorderRadius.vertical(
                      top: Radius.circular(YbRadius.lg),
                    ),
                    picture: ExcludeSemantics(
                      child: YbPhoto(
                        path: poster,
                        alignment: Alignment.topCenter,
                        fallback: ColoredBox(color: YbColors.primarySoft),
                      ),
                    ),
                    over: Stack(
                      children: [Positioned(left: 12, top: 12, child: date)],
                    ),
                  ),
                ),
                if (width == null)
                  detailsPadded
                else
                  Expanded(child: detailsPadded),
              ],
            ),
          );
    return SizedBox(
      width: width,
      child: YbSharedSource(builder: card),
    );
  }
}

/// Seksi Info lomba di Beranda. Tetap tampil walau belum ada lomba, supaya
/// orang tahu tempat mencarinya dan bahwa lombanya sendiri bisa dipromosikan.
class CompetitionSection extends ConsumerWidget {
  const CompetitionSection({super.key});

  static const _max = 6;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(publicCompetitionsProvider);
    // Selama belum diketahui, jangan menyebut belum ada lomba.
    final known = async.hasValue;
    if (!known && !async.hasError) return const SizedBox.shrink();
    final list = async.value ?? const <Competition>[];
    final cardWidth = (MediaQuery.sizeOf(context).width * 0.78).clamp(
      240.0,
      320.0,
    );
    const side = EdgeInsets.symmetric(horizontal: 16);
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: side,
            child: YbSectionTitle(
              'Info lomba',
              action: list.isEmpty ? null : 'Lihat semua',
              onAction: () => context.push('/info-lomba'),
            ),
          ),
          const SizedBox(height: 10),
          if (list.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: side,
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
            )
          else
            Padding(
              padding: side,
              child: YbEmptyCard(
                badge: Icon(
                  known
                      ? Icons.emoji_events_outlined
                      : Icons.cloud_off_outlined,
                  size: 28,
                  color: YbColors.ink,
                ),
                title: known ? 'Belum ada lomba' : 'Info lomba gagal dimuat',
                message: known
                    ? 'Lomba baru muncul di sini.'
                    : 'Periksa koneksi internetmu.',
              ),
            ),
          if (known)
            _SectionLink(
              lead: 'Punya lomba?',
              label: 'Promosikan di sini',
              onPressed: () => context.push('/lombaku'),
            )
          else
            _SectionLink(
              label: 'Coba lagi',
              onPressed: () => ref.invalidate(competitionsProvider),
            ),
        ],
      ),
    );
  }
}

/// Tautan di bawah isi seksi, sejajar dengan kartunya.
class _SectionLink extends StatelessWidget {
  const _SectionLink({this.lead, required this.label, required this.onPressed});

  /// Pembuka yang tidak bergaris bawah.
  final String? lead;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          minimumSize: Size(48, ybMinTap),
        ),
        // Kalau tidak muat sebaris, tautannya turun utuh.
        child: Wrap(
          spacing: 4,
          children: [
            if (lead case final lead?)
              Text(lead, style: YbText.body(size: 15, color: YbColors.muted)),
            Text(
              label,
              style: YbText.body(
                size: 15,
                weight: FontWeight.w700,
                color: YbColors.primary,
              ).copyWith(decoration: TextDecoration.underline),
            ),
          ],
        ),
      ),
    ),
  );
}
