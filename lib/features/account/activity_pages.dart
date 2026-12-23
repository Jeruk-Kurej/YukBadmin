import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';
import '../../core/widgets/motion.dart';
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../club/pages/membership_empty.dart';
import '../club/state/club_providers.dart';
import '../manage/data/manage_models.dart';
import '../pb/data/pb_models.dart' show Pb, dayShort;
import 'data/activity_feed.dart';
import 'state/notices.dart';
import '../pb/state/providers.dart';

/// Riwayat transaksi pemain: iuran per sesi dari semua PB-ku.
class TransactionsPage extends ConsumerStatefulWidget {
  const TransactionsPage({super.key});

  @override
  ConsumerState<TransactionsPage> createState() => _TransactionsPageState();
}

enum _TxFilter { all, open, paid }

class _TransactionsPageState extends ConsumerState<TransactionsPage> {
  _TxFilter _filter = _TxFilter.all;

  @override
  Widget build(BuildContext context) {
    final entries = dueEntries(ref.watch(membershipProvider));
    final names = {
      for (final pb in ref.watch(pbListProvider).value ?? const <Pb>[])
        pb.id: pb.name,
    };
    final paidTotal = entries
        .where((e) => e.state == DueState.paid)
        .fold(0, (sum, e) => sum + e.due.amount);
    final openTotal = entries
        .where((e) => e.state.open && e.due.billable)
        .fold(0, (sum, e) => sum + e.due.amount);
    // Belum tahu isinya: jangan menulis "Rp0".
    final unknown =
        entries.isEmpty &&
        ref.watch(membershipLoadProvider) != MembershipLoad.ready;
    final shown = entries
        .where(
          (e) => switch (_filter) {
            _TxFilter.all => true,
            _TxFilter.open => e.state.open,
            _TxFilter.paid => e.state == DueState.paid,
          },
        )
        .toList();

    final groups = <String, List<DueEntry>>{};
    for (final e in shown) {
      final key =
          '${monthNames[e.event.start.month - 1]} ${e.event.start.year}';
      groups.putIfAbsent(key, () => []).add(e);
    }

    return Scaffold(
      body: MediaQuery.removePadding(
        context: context,
        removeBottom: true,
        child: YbCollapsingTitle(
          title: 'Riwayat transaksi',
          back: true,
          child: ListView(
            padding: EdgeInsets.only(
              bottom: 24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              YbNightHeader(
                title: 'Riwayat transaksi',
                bottom: _NightSegmented<_TxFilter>(
                  options: const [
                    (_TxFilter.all, 'Semua'),
                    (_TxFilter.open, 'Belum lunas'),
                    (_TxFilter.paid, 'Lunas'),
                  ],
                  selected: _filter,
                  onChanged: (f) => setState(() => _filter = f),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _DuesBoard(
                      paid: unknown ? '–' : formatRupiahShort(paidTotal),
                      open: unknown ? '–' : formatRupiahShort(openTotal),
                    ),
                    const SizedBox(height: 16),
                    if (entries.isEmpty)
                      MembershipEmpty(
                        child: YbEmptyState(
                          icon: Icons.receipt_long_outlined,
                          title: 'Belum ada transaksi',
                          message: 'Iuran dari PB-ku muncul di sini setelah kamu ikut sesi.',
                          actionLabel: 'Cari PB',
                          onAction: () => context.go('/cari'),
                        ),
                      )
                    else if (shown.isEmpty)
                      YbEmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: 'Tidak ada iuran di pilihan ini',
                        message: 'Pilih "Semua" untuk melihat seluruh iuranmu.',
                        actionLabel: 'Lihat semua',
                        onAction: () => setState(() => _filter = _TxFilter.all),
                      )
                    else
                      for (final MapEntry(key: month, value: items)
                          in groups.entries) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8, top: 4),
                          child: Text(
                            month,
                            style: YbText.body(
                              size: 13,
                              weight: FontWeight.w600,
                              color: YbColors.muted,
                            ),
                          ),
                        ),
                        YbGroup(
                          children: [
                            for (final e in items)
                              _DueRow(entry: e, pbName: names[e.pbId] ?? 'PB'),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],
                    _InfoNote(
                      icon: Icons.storefront_outlined,
                      text: 'Belanja perlengkapan dibayar langsung ke toko partner, jadi tidak tercatat di sini.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Papan ringkasan iuran, sama dengan ringkasan iuran pengurus.
class _DuesBoard extends StatelessWidget {
  const _DuesBoard({required this.paid, required this.open});

  final String paid;
  final String open;

  @override
  Widget build(BuildContext context) {
    Widget sum(String label, String value, Color color) => Expanded(
      child: Semantics(
        label: '$label $value',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: YbText.body(
                size: 13,
                color: YbColors.onNight.withValues(alpha: 0.8),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value, style: YbText.score(size: 28, color: color)),
            ),
          ],
        ),
      ),
    );
    return YbCard(
      look: YbCardLook.board,
      padding: const EdgeInsets.all(18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          sum('Sudah dibayar', paid, YbColors.accent),
          const SizedBox(width: 12),
          sum('Belum lunas', open, YbColors.onNight),
        ],
      ),
    );
  }
}

class _DueRow extends StatelessWidget {
  const _DueRow({required this.entry, required this.pbName});

  final DueEntry entry;
  final String pbName;

  @override
  Widget build(BuildContext context) {
    final state = entry.state;
    return InkWell(
      onTap: () => context.push('/pb-ku/${entry.pbId}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _DateBlock(entry.event.start),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pbName,
                    style: YbText.body(size: 14, weight: FontWeight.w700),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    entry.event.title,
                    style: YbText.body(size: 13, color: YbColors.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 124),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      formatRupiahShort(entry.due.amount),
                      style: YbText.score(size: 20),
                    ),
                  ),
                  YbStatusText(
                    state.label,
                    textAlign: TextAlign.end,
                    tone: switch (state) {
                      DueState.paid => YbTagTone.success,
                      DueState.unpaid => YbTagTone.warning,
                      DueState.rejected => YbTagTone.error,
                      DueState.checking ||
                      DueState.cancelled ||
                      DueState.refund => YbTagTone.neutral,
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tanggal sesi di kiri baris; bulannya sudah ada di judul kelompok.
class _DateBlock extends StatelessWidget {
  const _DateBlock(this.date);

  final DateTime date;

  @override
  Widget build(BuildContext context) => Semantics(
    label: formatDate(date),
    excludeSemantics: true,
    child: Container(
      width: 48,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: YbColors.primarySoft,
        borderRadius: BorderRadius.circular(YbRadius.sm),
      ),
      child: Column(
        children: [
          Text(
            dayShort[date.weekday]!.toUpperCase(),
            style: YbText.body(
              size: 11,
              weight: FontWeight.w700,
              color: YbColors.primaryDark,
            ),
          ),
          Text(
            '${date.day}',
            style: YbText.score(size: 20, color: YbColors.primaryDark),
          ),
        ],
      ),
    ),
  );
}

class _InfoNote extends StatelessWidget {
  const _InfoNote({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: YbColors.primarySoft,
        borderRadius: BorderRadius.circular(YbRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: YbColors.primaryDark),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: YbText.body(size: 13, color: YbColors.primaryDark),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pilihan segmen di atas kepala halaman biru malam.
class _NightSegmented<T> extends StatelessWidget {
  const _NightSegmented({
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(YbRadius.pill),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          for (final (value, label) in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == selected,
                label: label,
                excludeSemantics: true,
                onTap: () => onChanged(value),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(value),
                  child: AnimatedContainer(
                    duration: YbMotion.of(
                      context,
                      const Duration(milliseconds: 180),
                    ),
                    constraints: BoxConstraints(minHeight: ybMinTap),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: value == selected
                          ? YbColors.accent
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(YbRadius.pill),
                    ),
                    child: Text(
                      label,
                      style: YbText.body(
                        size: 13,
                        weight: value == selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: value == selected
                            ? YbColors.onAccent
                            : YbColors.onNight,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Notifikasi pemain. Notifikasi baru juga muncul di HP; mengetuknya
/// membuka halaman ini.
class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  bool _actionOnly = false;

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(playerNoticesProvider);
    final empty = YbEmptyState(
      icon: Icons.notifications_none_rounded,
      title: _actionOnly
          ? 'Tidak ada yang perlu ditindaklanjuti'
          : 'Belum ada notifikasi',
      message: 'Pengingat sesi dan kabar iuran dari PB-ku muncul di sini.',
    );
    final shown = _actionOnly ? all.where((n) => n.needsAction).toList() : all;
    final action = shown.where((n) => n.needsAction).toList();
    final info = shown.where((n) => !n.needsAction).toList();

    return Scaffold(
      body: MediaQuery.removePadding(
        context: context,
        removeBottom: true,
        child: YbCollapsingTitle(
          title: 'Notifikasi',
          back: true,
          child: ListView(
            padding: EdgeInsets.only(
              bottom: 24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              YbNightHeader(
                title: 'Notifikasi',
                bottom: _NightSegmented<bool>(
                  options: const [(false, 'Semua'), (true, 'Perlu tindakan')],
                  selected: _actionOnly,
                  onChanged: (v) => setState(() => _actionOnly = v),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (shown.isEmpty) MembershipEmpty(child: empty),
                    for (final (title, items) in [
                      ('Perlu tindakan', action),
                      ('Info', info),
                    ])
                      if (items.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8, top: 4),
                          child: Text(
                            title,
                            style: YbText.body(
                              size: 13,
                              weight: FontWeight.w600,
                              color: YbColors.muted,
                            ),
                          ),
                        ),
                        YbGroup(
                          children: [
                            for (final n in items) _NoticeRow(notice: n),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({required this.notice});

  final PlayerNotice notice;

  @override
  Widget build(BuildContext context) {
    final (icon, bg, fg) = switch (notice.kind) {
      NoticeKind.session => (
        Icons.event_outlined,
        YbColors.accentSoft,
        YbColors.ink,
      ),
      NoticeKind.rejected => (
        Icons.error_outline,
        YbColors.errorSoft,
        YbColors.error,
      ),
      NoticeKind.unpaid => (
        Icons.receipt_long_outlined,
        YbColors.warningSoft,
        YbColors.warning,
      ),
      NoticeKind.reminder => (
        Icons.notifications_active_outlined,
        YbColors.warningSoft,
        YbColors.warning,
      ),
      NoticeKind.followUp => (
        Icons.chat_outlined,
        YbColors.primarySoft,
        YbColors.primaryDark,
      ),
      NoticeKind.paid => (
        Icons.check_rounded,
        YbColors.successSoft,
        YbColors.success,
      ),
    };
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: fg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  notice.title,
                  style: YbText.body(size: 14, weight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  notice.message,
                  style: YbText.body(size: 13, color: YbColors.muted),
                ),
                if (notice.action != null) ...[
                  const SizedBox(height: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      // Biru malam tenggelam di kartu mode gelap.
                      backgroundColor: YbColors.isDark
                          ? YbColors.primary
                          : YbColors.night,
                      foregroundColor: YbColors.isDark
                          ? YbColors.onPrimary
                          : YbColors.onNight,
                      minimumSize: Size(0, ybMinTap),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      textStyle: YbText.body(size: 13, weight: FontWeight.w700),
                    ),
                    onPressed: () => context.push(notice.route),
                    child: Text(notice.action!),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
