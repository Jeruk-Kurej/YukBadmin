import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/data/load_state.dart';
import '../../../core/widgets/court_scene.dart';
import '../../../core/widgets/fit_text.dart' show ybCompact;
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart';
import '../../competition/state/competition_providers.dart';
import '../../manage/data/manage_models.dart' show formatLongDate;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../payment/payment.dart';
import '../../payment/payment_log.dart';
import '../state/admin_seen.dart';
import '../widgets/admin_widgets.dart';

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

/// Tab Lomba mode Admin: pengajuan yang perlu ditinjau, semua lomba per status,
/// dan tambah lomba gratis.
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
    final seen = ref.watch(adminSeenProvider);
    final paidAt = {
      for (final p
          in ref.watch(paymentLogProvider).value ?? const <PaymentRecord>[])
        if (p.kind == PaymentKind.promosiLomba &&
            p.status == PaymentStatus.lunas)
          p.refId: p.paidAt ?? p.createdAt,
    };
    final all = async.value ?? const <Competition>[];
    List<Competition> of(AdminCompetitionGroup g) =>
        all.where((c) => AdminCompetitionGroup.of(c, now) == g).toList()
          ..sort((a, b) => a.startDate.compareTo(b.startDate));
    final shown = of(_group);
    if (_group == AdminCompetitionGroup.tinjau) {
      shown.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    if (_group == AdminCompetitionGroup.lainnya) {
      shown.sort((a, b) => b.startDate.compareTo(a.startDate));
    }

    // Yang baru dibayar tayang sendiri tanpa lewat admin.
    bool justPaid(Competition c) => switch (paidAt[c.id]) {
      final at? => isRecent(at, now),
      null => false,
    };
    bool fresh(Competition c) =>
        isAdminNews(seen, AdminSeen.competition(c.id), paidAt[c.id], now);
    final changed = of(AdminCompetitionGroup.tayang).where(justPaid).toList()
      ..sort((a, b) => paidAt[b.id]!.compareTo(paidAt[a.id]!));
    final review = of(AdminCompetitionGroup.tinjau).length;
    final live = of(AdminCompetitionGroup.tayang);
    final news = live.any(fresh);

    String label(AdminCompetitionGroup g) => switch (g) {
      AdminCompetitionGroup.tinjau when async.hasValue && review == 0 =>
        '${g.label} 0',
      AdminCompetitionGroup.tayang when async.hasValue && !news =>
        '${g.label} ${live.length}',
      _ => g.label,
    };

    void open(Competition c) {
      ref.read(adminSeenProvider.notifier).mark(AdminSeen.competition(c.id));
      // Pengajuan dibuka di detail lomba (poster + tinjauan).
      context.push(
        AdminCompetitionGroup.of(c, now) == AdminCompetitionGroup.tinjau
            ? '/info-lomba/${c.id}'
            : '/admin/lomba/${c.id}',
      );
    }

    AdminRow row(Competition c, {bool changes = false}) {
      final (status, tone) = changes
          ? ('Sudah bayar dan tayang', YbTagTone.success)
          : _status(c, now);
      return AdminRow(
        name: c.title,
        subtitle: competitionDays(
          c.startDate,
          c.endDate,
          year: true,
          long: true,
        ),
        pill: false,
        status: status,
        tone: tone,
        news: fresh(c),
        time: changes
            ? agoText(paidAt[c.id]!, now)
            : _group == AdminCompetitionGroup.tinjau
            ? agoText(c.createdAt, now)
            : null,
        onTap: () => open(c),
      );
    }

    Widget group(List<Competition> items, {bool changes = false}) =>
        YbPagedGroup(
          // Ganti kelompok mulai lagi dari halaman pertama.
          key: ValueKey((_group, changes)),
          items: items,
          itemBuilder: (c) => row(c, changes: changes),
        );

    final withChanges =
        _group == AdminCompetitionGroup.tinjau && changed.isNotEmpty;
    return YbNightLayout(
      header: YbNightHeader(
        title: 'Lomba',
        back: false,
        flush: true,
        trailing: YbNightPill(
          icon: Icons.add_rounded,
          label: 'Tambah',
          onPressed: () => context.push('/admin/lomba/baru'),
        ),
        bottom: YbNightSegmented<AdminCompetitionGroup>(
          options: [
            for (final g in AdminCompetitionGroup.values) (g, label(g)),
          ],
          badges: {AdminCompetitionGroup.tinjau: review},
          news: {if (news) AdminCompetitionGroup.tayang},
          selected: _group,
          onChanged: (g) => setState(() => _group = g),
        ),
      ),
      body: loadFailed(async) && !async.hasValue
          ? YbOffline(
              title: 'Lomba gagal dimuat',
              onRetry: () => ref.invalidate(competitionsProvider),
            )
          : async.hasValue && shown.isEmpty && !withChanges
          ? _empty(_group)
          : ListView(
              padding: EdgeInsets.fromLTRB(20, 20, 20, ybScrollBottom(context)),
              children: [
                if (!async.hasValue)
                  const YbListSkeleton(itemHeight: 88)
                else ...[
                  if (_group == AdminCompetitionGroup.tinjau)
                    const AdminSectionTitle('Pengajuan baru'),
                  if (shown.isEmpty)
                    Text(
                      'Tidak ada yang perlu ditinjau.',
                      style: YbText.body(size: 14, color: YbColors.muted),
                    )
                  else
                    group(shown),
                  if (withChanges) ...[
                    const SizedBox(height: 26),
                    const AdminSectionTitle('Baru berubah'),
                    group(changed, changes: true),
                  ],
                ],
              ],
            ),
    );
  }

  static (String, YbTagTone) _status(Competition c, DateTime now) {
    if (c.isFinished(now)) return ('Selesai', YbTagTone.neutral);
    if (c.isExpired(now)) return ('Lewat batas bayar', YbTagTone.neutral);
    return switch (c.status) {
      CompetitionStatus.menungguTinjauan => ('Belum ditinjau', YbTagTone.error),
      CompetitionStatus.tayang => (
        c.promoted ? 'Promosi berbayar' : 'Tayang',
        YbTagTone.success,
      ),
      CompetitionStatus.menungguBayar => (
        switch (c.payDeadline()) {
          final d? => 'Batas bayar ${formatLongDate(d)}',
          null => 'Menunggu bayar',
        },
        YbTagTone.warning,
      ),
      CompetitionStatus.ditolak => ('Ditolak', YbTagTone.neutral),
      CompetitionStatus.dibatalkan => ('Dibatalkan', YbTagTone.neutral),
      CompetitionStatus.diturunkan => ('Diturunkan', YbTagTone.neutral),
    };
  }

  static Widget _empty(AdminCompetitionGroup group) => YbCourtEmpty(
    art: const AdminEmptyArt(AdminArt.trophy),
    title: switch (group) {
      AdminCompetitionGroup.tinjau => 'Tidak ada yang perlu ditinjau',
      AdminCompetitionGroup.bayar => 'Tidak ada yang menunggu dibayar',
      AdminCompetitionGroup.tayang => 'Belum ada lomba tayang',
      AdminCompetitionGroup.lainnya => 'Belum ada lomba lainnya',
    },
    message: switch (group) {
      AdminCompetitionGroup.tinjau => 'Pengajuan baru muncul di sini.',
      AdminCompetitionGroup.bayar =>
        'Yang kamu setujui menunggu dibayar di sini.',
      AdminCompetitionGroup.tayang =>
        'Tekan Tambah untuk lomba dari info resmi penyelenggara.',
      AdminCompetitionGroup.lainnya =>
        'Yang ditolak, diturunkan, atau selesai muncul di sini.',
    },
    children: [
      if (group == AdminCompetitionGroup.tinjau) ...[
        const SizedBox(height: 12),
        const YbFlatList(
          children: [
            _Meaning('Tinjau', 'Pengajuan baru, belum ada yang dibayar'),
            _Meaning('Bayar', 'Disetujui, batas bayar 7 hari'),
            _Meaning(
              'Lainnya',
              'Ditolak, batal, lewat waktu, diturunkan, atau selesai',
            ),
          ],
        ),
      ],
    ],
  );
}

/// Arti satu kelompok. Tanpa [YbFacts], karena layar kosong perlu mengukur
/// tinggi isinya lebih dulu.
class _Meaning extends StatelessWidget {
  const _Meaning(this.name, this.text);

  final String name;
  final String text;

  @override
  Widget build(BuildContext context) {
    final label = Text(name, style: YbText.body(color: YbColors.muted));
    final meaning = Text(text, style: YbText.body(weight: FontWeight.w600));
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: ybCompact(context)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [label, meaning],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 104, child: label),
                  const SizedBox(width: 14),
                  Expanded(child: meaning),
                ],
              ),
      ),
    );
  }
}
