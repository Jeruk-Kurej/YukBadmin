import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/fit_text.dart' show ybFitSize, ybWithText;
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../club/pages/membership_empty.dart';
import '../club/state/club_providers.dart';
import '../manage/data/manage_models.dart';
import '../manage/state/manage_providers.dart' show nowProvider;
import '../pb/data/pb_models.dart' show Pb, dayShort;
import 'data/activity_feed.dart';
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
    final now = ref.watch(nowProvider)();
    final names = {
      for (final pb in ref.watch(pbListProvider).value ?? const <Pb>[])
        pb.id: pb.name,
    };
    final paidTotal = entries
        .where((e) => e.state == DueState.paid || e.state.open)
        .fold(0, (sum, e) => sum + e.due.moneyIn);
    final openTotal = entries
        .where((e) => e.state.open && e.due.billable)
        .fold(0, (sum, e) => sum + e.due.remaining);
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
                bottom: YbNightSegmented<_TxFilter>(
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
                      hasOpen: openTotal > 0,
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
                              _DueRow(
                                entry: e,
                                pbName: names[e.pbId] ?? 'PB',
                                now: now,
                              ),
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

/// Papan ringkasan iuran. Yang belum lunas ditulis dulu dan berwarna limau
/// selama masih ada tagihan, karena itu yang perlu ditindak.
class _DuesBoard extends StatelessWidget {
  const _DuesBoard({
    required this.paid,
    required this.open,
    required this.hasOpen,
  });

  final String paid;
  final String open;
  final bool hasOpen;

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
          sum(
            'Belum lunas',
            open,
            hasOpen ? YbColors.accent : YbColors.onNight,
          ),
          const SizedBox(width: 12),
          sum('Sudah dibayar', paid, YbColors.onNight),
        ],
      ),
    );
  }
}

class _DueRow extends StatelessWidget {
  const _DueRow({required this.entry, required this.pbName, required this.now});

  final DueEntry entry;
  final String pbName;
  final DateTime now;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => context.push('/pb-ku/${entry.pbId}'),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: LayoutBuilder(builder: _content),
    ),
  );

  Widget _content(BuildContext context, BoxConstraints box) {
    // Layar kecil berhuruf besar: nominal dan statusnya turun ke bawah nama
    // PB, supaya nama itu tidak terjepit.
    final stacked = box.maxWidth < ybWithText(context, 270);
    final state = entry.state;
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          pbName,
          style: YbText.body(size: 14, weight: FontWeight.w700),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          entry.event.title,
          style: YbText.body(size: 13, color: YbColors.muted),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
    final amount = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        formatRupiahShort(switch (state) {
          DueState.short ||
          DueState.checking ||
          DueState.rejected => entry.due.remaining,
          DueState.refund => entry.due.moneyIn,
          _ => entry.due.amount,
        }),
        style: YbText.score(size: 20),
      ),
    );
    final late = entry.lateDays(now);
    final status = YbStatusText(
      state == DueState.unpaid && late != null ? lateTitle(late) : state.label,
      textAlign: TextAlign.end,
      tone: switch (state) {
        DueState.paid => YbTagTone.success,
        DueState.unpaid || DueState.short =>
          DueStage.of(late) == DueStage.veryLate
              ? YbTagTone.error
              : YbTagTone.warning,
        DueState.rejected => YbTagTone.error,
        DueState.checking ||
        DueState.cancelled ||
        DueState.refund => YbTagTone.neutral,
      },
    );
    return Row(
      children: [
        _DateBlock(entry.event.start),
        const SizedBox(width: 12),
        if (stacked)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                name,
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [amount, status],
                ),
              ],
            ),
          )
        else ...[
          Expanded(child: name),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 124),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [amount, status],
            ),
          ),
        ],
      ],
    );
  }
}

/// Tanggal sesi di kiri baris; bulannya sudah ada di judul kelompok.
class _DateBlock extends StatelessWidget {
  const _DateBlock(this.date);

  final DateTime date;

  static const _width = 48.0;

  @override
  Widget build(BuildContext context) {
    final day = YbText.body(
      size: 11,
      weight: FontWeight.w700,
      color: YbColors.primaryDark,
    );
    // Kotaknya selebar itu saja, jadi harinya mengecil kalau huruf HP besar.
    // Dihitung dari semua hari supaya sama besar di setiap baris.
    final daySize = ybFitSize(
      context,
      dayShort.values.map((d) => d.toUpperCase()),
      day,
      _width - 6,
      min: 11,
    );
    return Semantics(
      label: formatDate(date),
      excludeSemantics: true,
      child: Container(
        width: _width,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: YbColors.primarySoft,
          borderRadius: BorderRadius.circular(YbRadius.sm),
        ),
        child: Column(
          children: [
            Text(
              dayShort[date.weekday]!.toUpperCase(),
              style: day.copyWith(fontSize: daySize),
              textScaler: TextScaler.noScaling,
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
