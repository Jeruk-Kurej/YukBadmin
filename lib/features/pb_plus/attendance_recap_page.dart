import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/bar_chart.dart';
import '../../core/widgets/yb_widgets.dart';
import '../manage/data/manage_models.dart';
import '../manage/pages/manage_widgets.dart' show ScoreBoard;
import '../manage/state/manage_providers.dart';
import 'pb_plus_paywall.dart';
import 'pb_plus_report_pages.dart';
import 'pb_plus_reports.dart';

/// Rekap kehadiran 90 hari terakhir: rata-ratanya paling atas, ramainya tiap
/// sesi di grafik, lalu siapa yang mulai jarang datang.
class AttendanceRecapPage extends ConsumerStatefulWidget {
  const AttendanceRecapPage({super.key});

  @override
  ConsumerState<AttendanceRecapPage> createState() =>
      _AttendanceRecapPageState();
}

class _AttendanceRecapPageState extends ConsumerState<AttendanceRecapPage> {
  /// Sesi paling banyak di grafik, supaya batangnya tidak terlalu tipis.
  static const _shown = 7;

  /// Kolom yang dipilih. Null: sesi terakhir yang sudah dicatat.
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final now = ref.watch(nowProvider)();
    final summary = attendanceSummary(state.events, now);
    List<AttendanceRow> rows() =>
        attendanceRecap(members: state.members, events: state.events, now: now);
    return PlusFeatureScaffold(
      title: 'Rekap kehadiran',
      scene: PlusScene.kehadiran,
      bar: summary == null
          ? null
          : ReportBar(
              title: 'Rekap kehadiran',
              sheets: () => attendanceSheets(rows(), summary),
            ),
      content: (context) => summary == null
          ? const YbEmptyState(
              look: YbCardLook.edged,
              icon: Icons.fact_check_outlined,
              title: 'Belum ada kehadiran tercatat',
              message:
                  'Rekap muncul setelah kehadiran satu sesi disimpan. Yang '
                  'dihitung hanya $reportDays hari terakhir.',
            )
          : _recap(state, summary, rows(), now),
    );
  }

  Widget _recap(
    ManageState state,
    AttendanceSummary summary,
    List<AttendanceRow> rows,
    DateTime now,
  ) {
    final all = summary.sessions;
    final past = all.sublist(all.length > _shown ? all.length - _shown : 0);
    final next = summary.next;
    final selected = (_picked ?? past.length - 1).clamp(
      0,
      past.length + next.length - 1,
    );
    final quiet = goneQuiet(
      members: state.members,
      events: state.events,
      now: now,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScoreBoard(
          label: 'Rata-rata yang hadir per sesi',
          value: '${summary.average} orang',
          parts: [
            ('Paling ramai', '${summary.busiest.attendees.length} orang'),
            ('Sesi dicatat', '${all.length}'),
          ],
          notes: [
            if (next.firstOrNull case final n?)
              (
                'Perkiraan ${formatLongDate(n.event.start)}',
                '${n.expected} orang',
              ),
          ],
        ),
        const SizedBox(height: 24),
        const YbSectionTitle('Yang hadir per sesi'),
        const SizedBox(height: 10),
        YbCard(
          look: YbCardLook.edged,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YbBarChart(
                label: 'Grafik jumlah yang hadir per sesi',
                series: [(name: 'Hadir', color: YbChart.first)],
                columns: _columns(past, next),
                selected: selected,
                onSelect: (i) => setState(() => _picked = i),
                tickText: (v) => '$v',
                average: ('Rata-rata ${summary.average}', summary.average),
              ),
              const SizedBox(height: 14),
              _selection(past, next, selected),
            ],
          ),
        ),
        const SizedBox(height: 28),
        const YbSectionTitle('Mulai jarang datang'),
        const SizedBox(height: 10),
        if (quiet.isEmpty)
          const YbGroup(
            children: [
              YbListRow(
                icon: Icons.check_rounded,
                title: 'Tidak ada. Semua masih rutin datang.',
              ),
            ],
          )
        else
          YbPagedGroup(
            items: quiet,
            pageSize: 5,
            itemBuilder: (q) => YbListRow(
              title: q.member.name,
              subtitle: 'Terakhir hadir ${formatLongDate(q.last.start)}',
              tag: YbStatusText(
                '${q.missed} sesi absen',
                tone: YbTagTone.warning,
              ),
              onTap: () => context.push('/member/${q.member.id}'),
            ),
          ),
        const SizedBox(height: 28),
        const YbSectionTitle('Semua member'),
        const SizedBox(height: 10),
        YbPagedGroup(
          items: rows,
          itemBuilder: (r) => YbMeterRow(
            title: r.member.name,
            subtitle: 'Hadir ${r.attended} dari ${r.sessions} sesi',
            value: '${r.percent}%',
            ratio: r.percent / 100,
          ),
        ),
      ],
    );
  }

  /// Sesi yang dipilih di grafik, dengan tahunnya.
  Widget _selection(
    List<SessionEvent> past,
    List<ExpectedSession> next,
    int selected,
  ) {
    final done = selected < past.length;
    final event = done ? past[selected] : next[selected - past.length].event;
    final count = done
        ? '${event.attendees.length} orang hadir'
        : 'Perkiraan ${next[selected - past.length].expected} orang';
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(YbRadius.md),
        onTap: done ? () => context.push('/sesi/${event.id}/kehadiran') : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatFullDate(event.start),
                      style: YbText.body(weight: FontWeight.w600),
                    ),
                    Text(
                      count,
                      style: YbText.body(size: 14, color: YbColors.muted),
                    ),
                  ],
                ),
              ),
              if (done)
                Icon(Icons.chevron_right_rounded, color: YbColors.muted),
            ],
          ),
        ),
      ),
    );
  }

  List<ChartColumn> _columns(
    List<SessionEvent> past,
    List<ExpectedSession> next,
  ) {
    final starts = [
      for (final e in past) e.start,
      for (final n in next) n.event.start,
    ];
    // Bulannya ditulis di kolom pertama dan saat berganti.
    String? month(int i) => i == 0 || starts[i].month != starts[i - 1].month
        ? monthNames[starts[i].month - 1].substring(0, 3)
        : null;
    return [
      for (final (i, e) in past.indexed)
        ChartColumn(
          label: '${e.start.day}',
          note: month(i),
          values: [e.attendees.length],
          spoken: '${formatFullDate(e.start)}, ${e.attendees.length} hadir',
        ),
      for (final (i, n) in next.indexed)
        ChartColumn(
          label: '${n.event.start.day}',
          note: month(past.length + i),
          values: const [0],
          expected: [n.expected],
          spoken:
              '${formatFullDate(n.event.start)}, perkiraan ${n.expected} hadir',
        ),
    ];
  }
}
