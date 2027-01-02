import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/shared.dart';
import '../../manage/data/manage_models.dart' show formatLongDate;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/competition_models.dart';
import '../state/competition_providers.dart';
import 'competition_poster.dart';

/// Seksi Info lomba di Beranda: panel biru malam selebar layar berisi lomba
/// terdekat. Tetap tampil walau belum ada lomba, supaya orang tahu tempat
/// mencarinya dan bahwa lombanya sendiri bisa dipromosikan.
class CompetitionSection extends ConsumerWidget {
  const CompetitionSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(publicCompetitionsProvider);
    // Selama belum diketahui, jangan menyebut belum ada lomba.
    final known = async.hasValue;
    if (!known && !async.hasError) return const SizedBox.shrink();
    final next = async.value?.firstOrNull;
    final link = TextButton.styleFrom(
      foregroundColor: YbColors.accent,
      padding: const EdgeInsets.symmetric(vertical: 10),
      minimumSize: const Size(48, 48),
      textStyle: YbText.body(size: 14, weight: FontWeight.w600),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Material(
        color: YbColors.night,
        child: Padding(
          padding: next == null
              ? const EdgeInsets.fromLTRB(20, 24, 20, 14)
              : const EdgeInsets.fromLTRB(20, 12, 20, 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Kalau tidak muat sebaris, tautannya turun ke bawah judul.
              OverflowBar(
                alignment: MainAxisAlignment.spaceBetween,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Info lomba',
                      style: YbText.display(size: 20, color: YbColors.onNight),
                    ),
                  ),
                  if (next != null)
                    TextButton(
                      style: link,
                      onPressed: () => context.push('/info-lomba'),
                      child: const Text('Lihat semua'),
                    ),
                ],
              ),
              if (next != null) ...[
                const SizedBox(height: 4),
                _NextCompetition(next),
              ] else ...[
                const SizedBox(height: 10),
                Text(
                  known ? 'Belum ada lomba' : 'Info lomba gagal dimuat',
                  style: YbText.body(
                    weight: FontWeight.w600,
                    color: YbColors.onNight,
                  ),
                ),
                Text(
                  known
                      ? 'Lomba baru muncul di sini.'
                      : 'Periksa koneksi internetmu.',
                  style: YbText.body(size: 14, color: YbBrand.nightMuted),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: link,
                    onPressed: known
                        ? () => context.push('/lombaku')
                        : () => ref.invalidate(competitionsProvider),
                    child: known
                        ? Wrap(
                            spacing: 4,
                            children: [
                              Text(
                                'Punya lomba?',
                                style: YbText.body(
                                  size: 14,
                                  color: YbBrand.nightMuted,
                                ),
                              ),
                              const Text('Promosikan di sini'),
                            ],
                          )
                        : const Text('Coba lagi'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Kata bersambung ("Antar-PB") dan tanggal pindah baris utuh, tidak terbelah.
String _kept(String text, {bool spaces = true}) {
  final joined = text.replaceAll('-', '\u2060-\u2060');
  return spaces ? joined.replaceAll(' ', '\u00A0') : joined;
}

/// Lomba terdekat: posternya di kiri, sisa harinya besar di kanan, lalu
/// tombol ke halamannya.
class _NextCompetition extends ConsumerWidget {
  const _NextCompetition(this.competition);

  final Competition competition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = competition;
    final now = ref.watch(nowProvider)();
    final left = competitionCountdown(c, now);
    final days = RegExp(r'^(\d+) (.+)$').firstMatch(left);
    final strong = YbText.body(
      size: 15,
      weight: FontWeight.w600,
      color: YbColors.onNight,
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (days != null)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 6,
            children: [
              Text(
                days[1]!,
                textScaler: TextScaler.noScaling,
                style: YbText.score(size: 54, color: YbColors.accent),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Text(days[2]!, style: strong),
              ),
            ],
          )
        else
          Text(left, style: YbText.score(size: 28, color: YbColors.accent)),
        const SizedBox(height: 6),
        Text(
          _kept(c.title, spaces: false),
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: YbText.display(size: 20, color: YbColors.onNight, height: 1.2),
        ),
        const SizedBox(height: 6),
        Text(
          '${c.venue}\n'
          '${c.registrationOpen(now) ? 'Daftar sampai ${_kept(formatLongDate(c.registrationDeadline))}' : 'Pendaftaran ditutup'}',
          style: YbText.body(size: 13, color: YbBrand.nightMuted),
        ),
      ],
    );
    final narrow = ybNarrow(context);
    final size = narrow ? const Size(104, 150) : const Size(148, 214);
    return YbSharedSource(
      builder: (context, tag) {
        void open() => context.push('/info-lomba/${c.id}', extra: tag);
        final poster = Semantics(
          button: true,
          label: 'Lihat lomba ${c.title}',
          excludeSemantics: true,
          onTap: open,
          child: GestureDetector(
            onTap: open,
            child: ClipRRect(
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
          ),
        );
        final button = FilledButton(
          onPressed: open,
          child: const YbFitLabel('Lihat lomba'),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                poster,
                SizedBox(width: narrow ? 14 : 18),
                Expanded(
                  child: narrow
                      ? text
                      : ConstrainedBox(
                          constraints: BoxConstraints(minHeight: size.height),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              text,
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: button,
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
            if (narrow) ...[const SizedBox(height: 14), button],
          ],
        );
      },
    );
  }
}
