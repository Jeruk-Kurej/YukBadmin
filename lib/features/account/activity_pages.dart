import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../core/widgets/date_chip.dart';
import '../../core/widgets/fit_text.dart' show ybCompact, ybWordWidth;
import '../../core/widgets/mascot.dart' show MascotPose;
import '../../core/widgets/money.dart';
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../club/pages/membership_empty.dart';
import '../club/state/club_providers.dart';
import '../manage/data/manage_models.dart';
import '../manage/state/manage_providers.dart' show nowProvider;
import '../pb/data/pb_models.dart' show Pb;
import '../pb/state/providers.dart';
import 'data/activity_feed.dart';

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

    const title = 'Riwayat transaksi';
    final tabs = Align(
      alignment: Alignment.centerLeft,
      child: YbNightSegmented<_TxFilter>(
        options: const [
          (_TxFilter.all, 'Semua'),
          (_TxFilter.open, 'Belum lunas'),
          (_TxFilter.paid, 'Lunas'),
        ],
        selected: _filter,
        onChanged: (f) => setState(() => _filter = f),
      ),
    );

    if (entries.isEmpty) {
      return Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            YbNightHeader(title: title, bottom: tabs),
            Expanded(
              child: MembershipEmpty(
                child: YbCourtEmpty(
                  title: 'Belum ada transaksi',
                  message: 'Iuranmu muncul setelah kamu ikut sesi.',
                  pose: MascotPose.tunjukBawah,
                  flip: true,
                  actionLabel: 'Cari PB',
                  actionIcon: Icons.search_rounded,
                  onAction: () => context.go('/cari'),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: YbCollapsingTitle(
        title: title,
        back: true,
        child: ListView(
          padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
          children: [
            YbNightHeader(
              title: title,
              bottom: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Total(entries: entries),
                  const SizedBox(height: 10),
                  tabs,
                ],
              ),
            ),
            if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                child: Text(
                  _filter == _TxFilter.open
                      ? 'Semua iuranmu sudah lunas.'
                      : 'Belum ada iuran yang lunas.',
                  style: YbText.body(color: YbColors.muted),
                ),
              ),
            // Tiap baris langsung jadi isi ListView, supaya yang dibangun
            // hanya yang terlihat.
            for (final MapEntry(key: month, value: items)
                in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(month, style: YbText.display(size: 20)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${items.length} sesi',
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                  ],
                ),
              ),
              for (final e in items)
                _DueRow(entry: e, pbName: names[e.pbId] ?? 'PB', now: now),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Text(
                'Belanja di toko tidak tercatat di sini.',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Yang masih harus dibayar, besar di kepala. Kalau tidak ada lagi, jumlah
/// yang sudah lunas.
class _Total extends StatelessWidget {
  const _Total({required this.entries});

  final List<DueEntry> entries;

  @override
  Widget build(BuildContext context) {
    final open = entries.where((e) => e.state.open && e.due.billable).toList();
    final paid = entries.where((e) => e.state == DueState.paid).toList();
    final amount = open.isNotEmpty
        ? open.fold(0, (sum, e) => sum + e.due.remaining)
        : paid.fold(0, (sum, e) => sum + e.due.moneyIn);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          open.isNotEmpty
              ? 'Belum lunas, ${open.length} sesi'
              : 'Sudah lunas, ${paid.length} sesi',
        ),
        const SizedBox(height: 2),
        YbBigMoney(amount, size: 58, color: YbColors.onNight),
        if (open.isNotEmpty && paid.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            '${paid.length} sesi lain sudah lunas',
            style: YbText.body(size: 13, color: YbBrand.nightMuted),
          ),
        ],
      ],
    );
  }
}

/// Iuran satu sesi, selebar layar: tanggalnya, PB-nya, nominal, dan statusnya.
class _DueRow extends StatelessWidget {
  const _DueRow({required this.entry, required this.pbName, required this.now});

  final DueEntry entry;
  final String pbName;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final state = entry.state;
    final late = entry.lateDays(now);
    final money = formatRupiahShort(switch (state) {
      DueState.short ||
      DueState.checking ||
      DueState.rejected => entry.due.remaining,
      DueState.refund => entry.due.moneyIn,
      _ => entry.due.amount,
    });
    final amount = Text(
      money.replaceFirst('Rp', ''),
      semanticsLabel: money,
      style: YbText.score(size: 30),
    );
    final status = YbTag(
      state == DueState.unpaid && late != null ? lateTitle(late) : state.label,
      icon: switch (state) {
        DueState.paid => Icons.check_rounded,
        DueState.unpaid || DueState.short => Icons.calendar_month_outlined,
        DueState.checking => Icons.schedule_rounded,
        _ => null,
      },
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
    // Nominal dan statusnya di kanan, selebar statusnya. Kalau nama PB jadi
    // patah di tengah kata, keduanya turun ke bawah nama.
    final wide = MediaQuery.sizeOf(context).width;
    final label = ybWordWidth(context, [
      (status.text).replaceAll(' ', '\u00A0'),
    ], YbText.body(size: 12, weight: FontWeight.w600));
    final side = math.min(label + 34, wide * 0.44);
    final room = wide - 40 - 52 - 14 - 10 - side - 28;
    final below =
        ybCompact(context) ||
        ybWordWidth(context, [pbName], YbText.display(size: 16)) > room;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: YbColors.line)),
      ),
      child: InkWell(
        onTap: () => context.push('/pb-ku/${entry.pbId}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              YbDateChip(entry.event.start),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pbName,
                      style: YbText.display(size: 16),
                      maxLines: 5,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      entry.event.title,
                      style: YbText.body(size: 13, color: YbColors.muted),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                    // Layar kecil berhuruf besar: nominal dan statusnya turun
                    // ke bawah nama PB, supaya nama itu tidak terjepit.
                    if (below) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [amount, status],
                      ),
                    ],
                  ],
                ),
              ),
              if (!below) ...[
                const SizedBox(width: 10),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.44,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [amount, const SizedBox(height: 2), status],
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: YbColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
