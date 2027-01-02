import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/bar_chart.dart';
import '../../core/widgets/court_scene.dart';
import '../../core/widgets/fit_text.dart' show ybStacked;
import '../../core/widgets/money.dart';
import '../../core/widgets/people.dart';
import '../../core/widgets/yb_widgets.dart';
import '../manage/data/manage_models.dart';
import '../manage/pages/manage_art.dart';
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
  static const _shown = 6;

  /// Kolom yang dipilih. Null: sesi terakhir yang sudah dicatat.
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final now = ref.watch(nowProvider)();
    final summary = attendanceSummary(state.events, now);
    List<AttendanceRow> rows() =>
        attendanceRecap(members: state.members, events: state.events, now: now);
    if (summary == null) {
      return PlusFeatureScaffold(
        title: 'Rekap kehadiran',
        scene: PlusScene.kehadiran,
        fill: true,
        content: (context) => YbCourtEmpty(
          art: const ManageArtwork(ManageArt.calendar),
          title: 'Belum ada kehadiran tercatat',
          message: 'Rekap muncul setelah kehadiran satu sesi disimpan.',
          actionLabel: 'Buka Jadwal',
          onAction: () => context.go('/kelola/jadwal'),
        ),
      );
    }
    return PlusFeatureScaffold(
      title: 'Rekap kehadiran',
      scene: PlusScene.kehadiran,
      summary: _Average(summary, rows()),
      bar: ReportBar(
        title: 'Rekap kehadiran',
        sheets: () => attendanceSheets(rows(), summary),
      ),
      content: (context) => _recap(state, summary, rows(), now),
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
    final next = summary.next.take(1).toList();
    final selected = (_picked ?? past.length - 1).clamp(
      0,
      past.length + next.length - 1,
    );
    final quiet = goneQuiet(
      members: state.members,
      events: state.events,
      now: now,
    );
    final rare = {for (final q in quiet) q.member.id};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChartBand(
          title: 'Yang hadir per sesi',
          children: [
            YbBarChart(
              label: 'Grafik jumlah yang hadir per sesi',
              series: [(name: 'Hadir', color: YbChart.first)],
              columns: _columns(past, next),
              selected: selected,
              onSelect: (i) => setState(() => _picked = i),
              plotHeight: 130,
            ),
            if (_picked != null) ...[
              const SizedBox(height: 10),
              _selection(past, next, selected),
            ],
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const YbSectionTitle('Mulai jarang datang'),
              if (quiet.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Semua masih rutin datang.',
                    style: YbText.body(color: YbColors.muted),
                  ),
                )
              else
                YbPagedGroup(
                  flat: true,
                  items: quiet,
                  pageSize: 5,
                  itemBuilder: (q) => YbListRow(
                    flat: true,
                    leading: YbAvatar(
                      q.member.initials,
                      photoPath: q.member.photoPath,
                      size: 36,
                    ),
                    title: q.member.name,
                    subtitle: 'Terakhir hadir ${formatLongDate(q.last.start)}',
                    tag: YbStatusText(
                      '${q.missed} sesi absen',
                      tone: YbTagTone.warning,
                    ),
                    onTap: () => context.push('/member/${q.member.id}'),
                  ),
                ),
              const SizedBox(height: 24),
              const YbSectionTitle('Semua member'),
              YbPagedGroup(
                flat: true,
                items: rows,
                itemBuilder: (r) => Semantics(
                  label: 'hadir ${r.attended} dari ${r.sessions} sesi',
                  child: YbMeterRow(
                    title: r.member.name,
                    value: '${r.percent}%',
                    ratio: r.percent / 100,
                    color: rare.contains(r.member.id) ? YbChart.second : null,
                    onTap: () => context.push('/member/${r.member.id}'),
                  ),
                ),
              ),
            ],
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
    String label(DateTime d) =>
        '${d.day} ${monthNames[d.month - 1].substring(0, 3)}';
    return [
      for (final e in past)
        ChartColumn(
          label: label(e.start),
          values: [e.attendees.length],
          spoken: '${formatFullDate(e.start)}, ${e.attendees.length} hadir',
        ),
      for (final n in next)
        ChartColumn(
          label: label(n.event.start),
          values: const [0],
          expected: [n.expected],
          spoken:
              '${formatFullDate(n.event.start)}, perkiraan ${n.expected} hadir',
        ),
    ];
  }
}

/// Kepala rekap: rata-rata yang hadir, yang paling rajin, lalu ringkasannya.
class _Average extends StatelessWidget {
  const _Average(this.summary, this.rows);

  final AttendanceSummary summary;
  final List<AttendanceRow> rows;

  @override
  Widget build(BuildContext context) {
    final best = rows.fold(0, (m, r) => r.percent > m ? r.percent : m);
    final diligent = [
      for (final r in rows)
        if (best > 0 && r.percent == best) r.member,
    ].take(3).toList();
    final next = summary.next.firstOrNull;
    final small = YbText.body(size: 13, color: YbBrand.nightMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Rata-rata yang hadir per sesi',
          textAlign: TextAlign.start,
          style: YbText.body(color: YbBrand.nightMuted),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: YbBigCount(
                summary.average,
                'orang',
                size: 72,
                color: YbColors.accent,
              ),
            ),
            // Huruf HP besar: yang paling rajin tetap terbaca di daftarnya.
            if (diligent.isNotEmpty && !ybStacked(context)) ...[
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.42,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    YbFaces(
                      initials: [for (final m in diligent) m.initials],
                      photos: [for (final m in diligent) m.photoPath],
                      size: 44,
                      ring: YbColors.night,
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        text: 'Paling rajin ',
                        style: small.copyWith(
                          fontWeight: FontWeight.w700,
                          color: YbColors.onNight,
                        ),
                        children: [TextSpan(text: '$best%', style: small)],
                      ),
                      textAlign: TextAlign.end,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          [
            'Paling ramai ${summary.busiest.attendees.length} orang',
            '${summary.sessions.length} sesi dicatat',
            if (next != null)
              'perkiraan ${formatLongDate(next.event.start)}: '
                  '${next.expected} orang',
          ].join(' · '),
          textAlign: TextAlign.start,
          style: small,
        ),
      ],
    );
  }
}
