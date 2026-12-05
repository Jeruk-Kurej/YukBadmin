import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart';
import '../../competition/state/competition_providers.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;

/// Kelompok lomba di tab Lomba admin.
enum AdminCompetitionGroup {
  tayang('Tayang'),
  menunggu('Menunggu'),
  turun('Turun'),
  selesai('Selesai');

  const AdminCompetitionGroup(this.label);
  final String label;

  static AdminCompetitionGroup of(Competition c, DateTime now) {
    if (c.isFinished(now)) return selesai;
    return switch (c.status) {
      CompetitionStatus.tayang => tayang,
      CompetitionStatus.menungguBayar => menunggu,
      CompetitionStatus.diturunkan => turun,
    };
  }
}

/// Tab Lomba mode Admin: semua lomba per status, dan tambah lomba gratis.
class AdminCompetitionsPage extends ConsumerStatefulWidget {
  const AdminCompetitionsPage({super.key});

  @override
  ConsumerState<AdminCompetitionsPage> createState() =>
      _AdminCompetitionsPageState();
}

class _AdminCompetitionsPageState extends ConsumerState<AdminCompetitionsPage> {
  AdminCompetitionGroup _group = AdminCompetitionGroup.tayang;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(competitionsProvider);
    final now = ref.watch(nowProvider)();
    final all = async.value ?? const <Competition>[];
    int count(AdminCompetitionGroup g) =>
        all.where((c) => AdminCompetitionGroup.of(c, now) == g).length;
    final shown =
        all.where((c) => AdminCompetitionGroup.of(c, now) == _group).toList()
          ..sort((a, b) => a.startDate.compareTo(b.startDate));

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Lomba',
        back: false,
        trailing: YbNightPill(
          icon: Icons.add_rounded,
          label: 'Tambah',
          onPressed: () => context.push('/admin/lomba/baru'),
        ),
        bottom: async.hasValue
            ? Text(
                '${count(AdminCompetitionGroup.tayang)} tayang · '
                '${count(AdminCompetitionGroup.menunggu)} menunggu bayar',
              )
            : null,
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
          children: [
            YbSegmented<AdminCompetitionGroup>(
              options: [
                for (final g in AdminCompetitionGroup.values)
                  (g, g.label, null),
              ],
              selected: _group,
              onChanged: (g) => setState(() => _group = g),
            ),
            const SizedBox(height: 16),
            if (async.isLoading && !async.hasValue)
              const Center(child: YbLoading())
            else if (async.hasError && !async.hasValue)
              YbEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Lomba gagal dimuat',
                message: 'Periksa koneksi internet, lalu coba lagi.',
                actionLabel: 'Coba lagi',
                onAction: () => ref.invalidate(competitionsProvider),
              )
            else if (shown.isEmpty)
              YbEmptyState(
                icon: Icons.emoji_events_outlined,
                title: 'Tidak ada lomba ${_group.label.toLowerCase()}',
                message: _group == AdminCompetitionGroup.tayang
                    ? 'Tambah lomba dari info resmi penyelenggara, atau '
                          'tunggu penyelenggara mempromosikannya.'
                    : 'Lomba dengan status ini akan muncul di sini.',
              )
            else
              YbGroup(
                children: [
                  for (final c in shown)
                    YbListRow(
                      icon: Icons.emoji_events_outlined,
                      title: c.title,
                      subtitle:
                          '${competitionDateRange(c.startDate, c.endDate)} · '
                          '${c.organizer}',
                      trailing: c.promoted
                          ? const YbTag('Promosi', tone: YbTagTone.primarySoft)
                          : null,
                      chevron: true,
                      onTap: () => context.push('/admin/lomba/${c.id}'),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            Text(
              'Lomba "Menunggu" belum dibayar penyelenggaranya. Lomba yang '
              'diturunkan tidak tampil ke pemain dan bisa ditayangkan lagi.',
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
