import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart';
import '../../competition/pages/competition_pages.dart'
    show CompetitionStatusTag;
import '../../competition/state/competition_providers.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;

/// Kelompok lomba di tab Lomba admin.
enum AdminCompetitionGroup {
  tinjau('Tinjau'),
  tayang('Tayang'),
  bayar('Bayar'),
  lainnya('Lainnya');

  const AdminCompetitionGroup(this.label);
  final String label;

  static AdminCompetitionGroup of(Competition c, DateTime now) {
    if (c.status == CompetitionStatus.menungguTinjauan && !c.isFinished(now)) {
      return tinjau;
    }
    if (c.isFinished(now) || c.isExpired(now)) return lainnya;
    return switch (c.status) {
      CompetitionStatus.tayang => tayang,
      CompetitionStatus.menungguBayar => bayar,
      _ => lainnya,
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
  AdminCompetitionGroup _group = AdminCompetitionGroup.tinjau;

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
                '${count(AdminCompetitionGroup.tinjau)} perlu ditinjau · '
                '${count(AdminCompetitionGroup.tayang)} tayang',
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
              const YbListSkeleton(itemHeight: 88)
            else if (async.hasError && !async.hasValue)
              YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.cloud_off_outlined,
                title: 'Lomba gagal dimuat',
                message: 'Periksa koneksi internet, lalu coba lagi.',
                actionLabel: 'Coba lagi',
                onAction: () => ref.invalidate(competitionsProvider),
              )
            else if (shown.isEmpty)
              YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.emoji_events_outlined,
                title: switch (_group) {
                  AdminCompetitionGroup.tinjau =>
                    'Tidak ada yang perlu ditinjau',
                  AdminCompetitionGroup.bayar =>
                    'Tidak ada yang menunggu dibayar',
                  AdminCompetitionGroup.tayang => 'Belum ada lomba tayang',
                  AdminCompetitionGroup.lainnya => 'Belum ada lomba lainnya',
                },
                message: _group == AdminCompetitionGroup.tinjau
                    ? 'Pengajuan lomba dari penyelenggara muncul di sini.'
                    : _group == AdminCompetitionGroup.tayang
                    ? 'Tambah lomba dari info resmi penyelenggara, atau '
                          'tunggu penyelenggara mempromosikannya.'
                    : 'Lomba dengan status ini akan muncul di sini.',
              )
            else
              YbPagedGroup(
                // Ganti kelompok mulai lagi dari halaman pertama.
                key: ValueKey(_group),
                items: shown,
                itemBuilder: (c) => YbListRow(
                  icon: Icons.emoji_events_outlined,
                  title: c.title,
                  subtitle:
                      '${competitionDateRange(c.startDate, c.endDate)} · '
                      '${c.organizer}',
                  trailing: _group == AdminCompetitionGroup.lainnya
                      ? CompetitionStatusTag(competition: c)
                      : c.promoted
                      ? const YbTag('Promosi', tone: YbTagTone.primarySoft)
                      : null,
                  chevron: true,
                  // Pengajuan dibuka di detail lomba (poster + tinjauan).
                  onTap: () => context.push(
                    _group == AdminCompetitionGroup.tinjau
                        ? '/info-lomba/${c.id}'
                        : '/admin/lomba/${c.id}',
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              '"Tinjau": pengajuan baru, belum ada yang dibayar. "Bayar": sudah '
              'disetujui, menunggu penyelenggara membayar (batas 7 hari). '
              '"Lainnya": ditolak, dibatalkan, kedaluwarsa, diturunkan, atau selesai.',
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
