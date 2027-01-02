import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/bar_chart.dart';
import '../../core/widgets/court_scene.dart';
import '../../core/widgets/fit_text.dart' show ybCompact, ybWordWidth;
import '../../core/widgets/money.dart';
import '../../core/widgets/yb_widgets.dart';
import '../manage/data/manage_models.dart';
import '../manage/pages/manage_art.dart';
import '../manage/state/manage_providers.dart';
import 'pb_plus_paywall.dart';
import 'pb_plus_report_pages.dart';
import 'pb_plus_reports.dart';

/// Laporan kas PB. Satu bulan dipilih di grafik, dan seluruh halaman bercerita
/// tentang bulan itu: angkanya paling atas, rinciannya di bawah grafik. Bulan
/// yang belum datang berisi perkiraan.
class CashReportPage extends ConsumerStatefulWidget {
  const CashReportPage({super.key});

  @override
  ConsumerState<CashReportPage> createState() => _CashReportPageState();
}

class _CashReportPageState extends ConsumerState<CashReportPage> {
  /// Kolom yang dipilih. Null: bulan terakhir yang punya sesi.
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final now = ref.watch(nowProvider)();
    final months = cashReport(state.events);
    final forecast = cashForecast(
      state.events,
      state.pb?.sessions ?? const [],
      now,
    );
    if (months.isEmpty) {
      return PlusFeatureScaffold(
        title: 'Laporan kas',
        scene: PlusScene.kas,
        fill: true,
        content: (context) => YbCourtEmpty(
          art: const ManageArtwork(ManageArt.receipt),
          title: 'Belum ada iuran tercatat',
          message:
              'Laporan muncul setelah sesi pertama punya iuran atau '
              'pengeluaran.',
          actionLabel: 'Buka Iuran',
          onAction: () => context.go('/kelola/iuran'),
        ),
      );
    }
    final past = cashTimeline(months, now);
    // Sisa bulan ini, lalu bulan-bulan yang belum datang.
    final rest = forecast?.months.first;
    final ahead = forecast?.months.skip(1).toList() ?? const <ForecastMonth>[];
    final latest = past.lastIndexWhere((m) => m.sessions > 0);
    final selected = (_picked ?? (latest < 0 ? past.length - 1 : latest)).clamp(
      0,
      past.length + ahead.length - 1,
    );
    final month = selected < past.length ? past[selected] : null;
    final guess = month == null ? ahead[selected - past.length] : null;
    final ends = selected == past.length - 1 && (rest?.sessions ?? 0) > 0
        ? month!.balance + rest!.balance
        : null;
    return PlusFeatureScaffold(
      title: 'Laporan kas',
      scene: PlusScene.kas,
      summary: month != null
          ? _CashBoard(
              label: month.balance < 0
                  ? 'Kas kurang, ${month.label}'
                  : 'Sisa kas, ${month.label}',
              balance: month.balance,
              collected: month.collected,
              spent: month.spent,
              outstanding: month.outstanding,
              note: ends == null
                  ? null
                  : 'Perkiraan akhir bulan '
                        '${ends < 0 ? 'kurang' : 'sisa'} '
                        '${formatRupiah(ends.abs())}',
            )
          : _CashBoard(
              label: guess!.balance < 0
                  ? 'Perkiraan kurang, ${guess.label}'
                  : 'Perkiraan sisa kas, ${guess.label}',
              balance: guess.balance,
              collected: guess.income,
              spent: guess.spent,
            ),
      bar: ReportBar(
        title: 'Laporan kas',
        sheets: () =>
            cashSheets(months, nameOf: _nameIn(state), forecast: forecast),
      ),
      content: (context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChartBand(
            title: 'Masuk dan keluar per bulan',
            children: [
              YbBarChart(
                label: 'Grafik uang masuk dan keluar per bulan',
                series: [
                  (name: 'Masuk', color: YbChart.first),
                  (name: 'Keluar', color: YbChart.second),
                ],
                columns: _columns(past, rest, ahead),
                selected: selected,
                onSelect: (i) => setState(() => _picked = i),
              ),
              if (forecast == null) ...[
                const SizedBox(height: 10),
                Text(
                  'Perkiraan muncul setelah $minForecastSessions sesi '
                  'tercatat.',
                  style: YbText.label(),
                ),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: month != null
                  ? _monthDetails(state, month)
                  : _forecastDetails(guess!, forecast!),
            ),
          ),
        ],
      ),
    );
  }

  List<ChartColumn> _columns(
    List<CashMonth> past,
    ForecastMonth? rest,
    List<ForecastMonth> ahead,
  ) {
    String label(int month) => monthNames[month - 1].substring(0, 3);
    String money(int income, int spent) =>
        'masuk ${formatRupiah(income)}, keluar ${formatRupiah(spent)}';
    return [
      for (final (i, m) in past.indexed)
        if (i == past.length - 1 ? rest : null case final rest?
            when rest.sessions > 0)
          ChartColumn(
            label: label(m.month),
            values: [m.collected, m.spent],
            expected: [rest.income, rest.spent],
            spoken:
                '${m.label}, ${money(m.collected, m.spent)}, perkiraan '
                'tambahan ${money(rest.income, rest.spent)}',
          )
        else
          ChartColumn(
            label: label(m.month),
            values: [m.collected, m.spent],
            spoken: '${m.label}, ${money(m.collected, m.spent)}',
          ),
      for (final m in ahead)
        ChartColumn(
          label: label(m.month),
          values: const [0, 0],
          expected: [m.income, m.spent],
          spoken: '${m.label}, perkiraan ${money(m.income, m.spent)}',
        ),
    ];
  }

  List<Widget> _monthDetails(ManageState state, CashMonth month) {
    final members = {for (final m in state.members) m.id: m};
    final nameOf = _nameIn(state);
    return [
      const YbSectionTitle('Belum bayar'),
      if (month.debtors.isEmpty)
        const _Quiet('Semua sudah lunas.')
      else
        YbPagedGroup(
          key: ValueKey(month.label),
          flat: true,
          items: month.debtors,
          itemBuilder: (d) {
            final member = members[d.memberId];
            final amount = _Amount(d.amount);
            // Di layar kecil nominalnya di bawah, supaya namanya tidak terjepit.
            final below = ybCompact(context);
            return YbListRow(
              flat: true,
              leading: YbAvatar(
                member?.initials ?? 'M',
                photoPath: member?.photoPath,
                size: 36,
              ),
              title: nameOf(d.memberId),
              subtitle: '${d.sessions} sesi',
              trailing: below ? null : amount,
              footer: below ? amount : null,
              onTap: member == null
                  ? null
                  : () => context.push('/member/${member.id}'),
              chevron: false,
            );
          },
        ),
      const SizedBox(height: 24),
      const YbSectionTitle('Per sesi'),
      if (month.events.isEmpty)
        const _Quiet('Tidak ada sesi yang punya iuran.')
      else
        YbPagedGroup(
          key: ValueKey('sesi ${month.label}'),
          flat: true,
          items: month.events,
          itemBuilder: (e) {
            final amount = _Amount(e.collected - e.spent);
            final below = ybCompact(context);
            return YbListRow(
              flat: true,
              leading: SizedBox(
                width: 32,
                child: Text(
                  '${e.start.day}',
                  textScaler: TextScaler.noScaling,
                  style: YbText.score(size: 26),
                ),
              ),
              title: '${monthNames[e.start.month - 1]} ${e.start.year}',
              subtitle:
                  'Masuk ${formatRupiah(e.collected)}, '
                  'keluar ${formatRupiah(e.spent)}',
              subtitleMaxLines: null,
              trailing: below ? null : amount,
              footer: below ? amount : null,
              onTap: () => context.push('/sesi/${e.id}/iuran'),
              chevron: false,
            );
          },
        ),
    ];
  }

  List<Widget> _forecastDetails(ForecastMonth guess, CashForecast forecast) => [
    const YbSectionTitle('Cara menghitungnya'),
    YbFlatList(
      children: [
        for (final (title, value) in [
          ('Jadwal ${guess.label}', '${guess.sessions} sesi'),
          ('Rata-rata masuk per sesi', formatRupiah(forecast.incomePerSession)),
          ('Rata-rata keluar per sesi', formatRupiah(forecast.spentPerSession)),
        ])
          YbListRow(
            flat: true,
            title: title,
            trailing: Text(
              value,
              style: YbText.score(size: 20),
              softWrap: false,
            ),
          ),
      ],
    ),
    const SizedBox(height: 10),
    Text(
      'Rata-rata dari ${forecast.sample} sesi dalam $reportDays hari terakhir. '
      'Angkanya bisa berubah.',
      style: YbText.body(size: 13, color: YbColors.muted),
    ),
  ];
}

String Function(String id) _nameIn(ManageState state) {
  final names = {for (final m in state.members) m.id: m.name};
  return (id) => names[id] ?? 'Member';
}

/// Angka satu bulan di kepala halaman: sisa atau kurangnya, lalu asalnya.
/// Panjang batangnya sebanding dengan yang paling besar.
class _CashBoard extends StatelessWidget {
  const _CashBoard({
    required this.label,
    required this.balance,
    required this.collected,
    required this.spent,
    this.outstanding = 0,
    this.note,
  });

  final String label;
  final int balance;
  final int collected;
  final int spent;
  final int outstanding;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final short = balance < 0;
    final rows = [
      ('Masuk', collected, YbBrand.sky),
      ('Keluar', spent, YbBrand.dueLate),
      if (outstanding > 0) ('Belum masuk', outstanding, YbBrand.nightOutInk),
    ];
    final top = rows.fold(1, (m, r) => r.$2 > m ? r.$2 : m);
    final muted = YbText.body(size: 13, color: YbBrand.nightMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          textAlign: TextAlign.start,
          style: YbText.body(color: YbBrand.nightMuted),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: YbBigMoney(
            balance.abs(),
            size: 64,
            color: short ? YbBrand.dueLate : YbColors.accent,
          ),
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, box) {
            final names = ybWordWidth(context, [
              for (final r in rows) r.$1.replaceAll(' ', '\u00A0'),
            ], muted);
            final amountStyle = YbText.score(size: 21, color: YbColors.onNight);
            final amounts = ybWordWidth(context, [
              for (final r in rows) formatRupiah(r.$2),
            ], amountStyle);
            final bar = box.maxWidth - names - amounts - 24;
            return Column(
              children: [
                for (final (name, amount, color) in rows)
                  MergeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          // Tanpa tempat yang cukup, batangnya mengalah.
                          if (bar < 40)
                            Expanded(
                              child: Text(
                                name,
                                textAlign: TextAlign.start,
                                style: muted,
                              ),
                            )
                          else ...[
                            SizedBox(
                              width: names + 1,
                              child: Text(
                                name,
                                textAlign: TextAlign.start,
                                style: muted,
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                ),
                                child: ExcludeSemantics(
                                  child: LinearProgressIndicator(
                                    value: amount / top,
                                    minHeight: 9,
                                    color: color,
                                    backgroundColor: YbBrand.nightRaised,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          SizedBox(
                            width: min(amounts + 1, box.maxWidth * 0.66),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                formatRupiah(amount),
                                textAlign: TextAlign.end,
                                softWrap: false,
                                style: amountStyle,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (note case final note?) ...[
          const SizedBox(height: 6),
          Text(note, textAlign: TextAlign.start, style: muted),
        ],
      ],
    );
  }
}

/// Nominal di ujung baris. Minus ditulis kuning tua.
class _Amount extends StatelessWidget {
  const _Amount(this.amount);

  final int amount;

  @override
  Widget build(BuildContext context) => Text(
    formatRupiah(amount),
    style: YbText.score(
      size: 21,
      color: amount < 0 ? YbColors.warning : YbColors.ink,
    ),
    softWrap: false,
  );
}

/// Seksi yang kosong: satu baris saja.
class _Quiet extends StatelessWidget {
  const _Quiet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(text, style: YbText.body(color: YbColors.muted)),
  );
}
