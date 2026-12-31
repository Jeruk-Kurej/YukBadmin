import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/bar_chart.dart';
import '../../core/widgets/fit_text.dart' show ybCompact, ybFitSize;
import '../../core/widgets/yb_widgets.dart';
import '../manage/data/manage_models.dart';
import '../manage/pages/manage_widgets.dart' show MoneyBoard;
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
    return PlusFeatureScaffold(
      title: 'Laporan kas',
      scene: PlusScene.kas,
      bar: months.isEmpty
          ? null
          : ReportBar(
              title: 'Laporan kas',
              sheets: () => cashSheets(
                months,
                nameOf: _nameIn(state),
                forecast: forecast,
              ),
            ),
      content: (context) => months.isEmpty
          ? const YbEmptyState(
              look: YbCardLook.edged,
              icon: Icons.account_balance_wallet_outlined,
              title: 'Belum ada iuran tercatat',
              message:
                  'Laporan muncul setelah sesi pertama punya iuran atau '
                  'pengeluaran.',
            )
          : _report(state, months, forecast, now),
    );
  }

  Widget _report(
    ManageState state,
    List<CashMonth> months,
    CashForecast? forecast,
    DateTime now,
  ) {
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
    final thisMonth = selected == past.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (month != null)
          _MonthBoard(
            month: month,
            rest: thisMonth && (rest?.sessions ?? 0) > 0 ? rest : null,
          )
        else
          MoneyBoard(
            label: guess!.balance < 0
                ? 'Perkiraan kurang ${guess.label}'
                : 'Perkiraan sisa kas ${guess.label}',
            amount: guess.balance.abs(),
            short: guess.balance < 0,
            parts: [
              ('Perkiraan masuk', guess.income),
              ('Perkiraan keluar', guess.spent),
            ],
          ),
        const SizedBox(height: 24),
        const YbSectionTitle('Masuk dan keluar per bulan'),
        const SizedBox(height: 10),
        YbCard(
          look: YbCardLook.edged,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                tickText: compactRupiah,
              ),
              const SizedBox(height: 12),
              Text(
                forecast == null
                    ? 'Perkiraan muncul setelah $minForecastSessions sesi '
                          'tercatat.'
                    : 'Tekan satu bulan untuk rinciannya.',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        if (month != null)
          ..._monthDetails(state, month)
        else
          ..._forecastDetails(guess!, forecast!),
        if (months.length > 1) ...[
          const SizedBox(height: 28),
          const YbSectionTitle('Semua bulan'),
          const SizedBox(height: 10),
          YbPagedGroup(
            items: months,
            itemBuilder: (m) => _BalanceRow(
              title: m.label,
              collected: m.collected,
              spent: m.spent,
            ),
          ),
        ],
      ],
    );
  }

  List<ChartColumn> _columns(
    List<CashMonth> past,
    ForecastMonth? rest,
    List<ForecastMonth> ahead,
  ) {
    String label(int month) => monthNames[month - 1].substring(0, 3);
    // Tahunnya ditulis di kolom pertama dan saat berganti.
    String? year(int i, int year, int month) =>
        i == 0 || month == 1 ? '$year' : null;
    String money(int income, int spent) =>
        'masuk ${formatRupiah(income)}, keluar ${formatRupiah(spent)}';
    return [
      for (final (i, m) in past.indexed)
        if (i == past.length - 1 ? rest : null case final rest?
            when rest.sessions > 0)
          ChartColumn(
            label: label(m.month),
            note: year(i, m.year, m.month),
            values: [m.collected, m.spent],
            expected: [rest.income, rest.spent],
            spoken:
                '${m.label}, ${money(m.collected, m.spent)}, perkiraan '
                'tambahan ${money(rest.income, rest.spent)}',
          )
        else
          ChartColumn(
            label: label(m.month),
            note: year(i, m.year, m.month),
            values: [m.collected, m.spent],
            spoken: '${m.label}, ${money(m.collected, m.spent)}',
          ),
      for (final m in ahead)
        ChartColumn(
          label: label(m.month),
          note: year(1, m.year, m.month),
          values: const [0, 0],
          expected: [m.income, m.spent],
          spoken: '${m.label}, perkiraan ${money(m.income, m.spent)}',
        ),
    ];
  }

  List<Widget> _monthDetails(ManageState state, CashMonth month) {
    final nameOf = _nameIn(state);
    return [
      YbSectionTitle('Pengeluaran ${month.label}'),
      const SizedBox(height: 10),
      if (month.expenses.isEmpty)
        const _Quiet(
          'Belum ada. Catat lewat Pengeluaran di iuran sesi.',
          icon: Icons.shopping_bag_outlined,
        )
      else
        YbGroup(
          children: [
            for (final MapEntry(key: kind, value: amount)
                in month.expenses.entries)
              YbMeterRow(
                title: kind.label,
                value: formatRupiah(amount),
                ratio: amount / month.spent,
                color: YbChart.second,
              ),
          ],
        ),
      const SizedBox(height: 28),
      const YbSectionTitle('Belum bayar'),
      const SizedBox(height: 10),
      if (month.debtors.isEmpty)
        const _Quiet('Tidak ada. Semua lunas.', icon: Icons.check_rounded)
      else
        YbPagedGroup(
          key: ValueKey(month.label),
          items: month.debtors,
          pageSize: 5,
          itemBuilder: (d) {
            final amount = _Amount(d.amount);
            // Di layar kecil nominalnya di bawah, supaya namanya tidak terjepit.
            final below = ybCompact(context);
            return YbListRow(
              title: nameOf(d.memberId),
              subtitle: '${d.sessions} sesi',
              trailing: below ? null : amount,
              footer: below ? amount : null,
            );
          },
        ),
      const SizedBox(height: 28),
      const YbSectionTitle('Per sesi'),
      const SizedBox(height: 10),
      if (month.events.isEmpty)
        const _Quiet(
          'Tidak ada sesi yang punya iuran.',
          icon: Icons.event_outlined,
        )
      else
        YbPagedGroup(
          key: ValueKey('sesi ${month.label}'),
          items: month.events,
          pageSize: 5,
          itemBuilder: (e) => _BalanceRow(
            title: formatLongDate(e.start),
            collected: e.collected,
            spent: e.spent,
            onTap: () => context.push('/sesi/${e.id}/iuran'),
          ),
        ),
    ];
  }

  List<Widget> _forecastDetails(ForecastMonth guess, CashForecast forecast) => [
    const YbSectionTitle('Cara menghitungnya'),
    const SizedBox(height: 10),
    YbGroup(
      children: [
        for (final (title, value) in [
          ('Jadwal ${guess.label}', '${guess.sessions} sesi'),
          ('Rata-rata masuk per sesi', formatRupiah(forecast.incomePerSession)),
          ('Rata-rata keluar per sesi', formatRupiah(forecast.spentPerSession)),
        ])
          YbListRow(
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

/// Angka satu bulan, paling atas di halaman.
class _MonthBoard extends StatelessWidget {
  const _MonthBoard({required this.month, this.rest});

  final CashMonth month;

  /// Perkiraan sisa bulan ini.
  final ForecastMonth? rest;

  @override
  Widget build(BuildContext context) => MoneyBoard(
    label: month.balance < 0
        ? 'Kas kurang ${month.label}'
        : 'Sisa kas ${month.label}',
    amount: month.balance.abs(),
    short: month.balance < 0,
    parts: [('Masuk', month.collected), ('Keluar', month.spent)],
    notes: [
      if (month.outstanding > 0)
        ('Belum masuk dari ${month.debtors.length} orang', month.outstanding),
      if (rest case final rest?)
        ('Perkiraan akhir bulan', month.balance + rest.balance),
    ],
  );
}

/// Masuk, keluar, dan sisanya. Angkanya lurus antar baris.
class _BalanceRow extends StatelessWidget {
  const _BalanceRow({
    required this.title,
    required this.collected,
    required this.spent,
    this.onTap,
  });

  final String title;
  final int collected;
  final int spent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => YbListRow(
    title: title,
    footer: _Figures([
      ('Masuk', formatRupiah(collected)),
      ('Keluar', formatRupiah(spent)),
      ('Sisa', formatRupiah(collected - spent)),
    ]),
    onTap: onTap,
    chevron: onTap != null,
  );
}

/// Beberapa angka berdampingan dengan namanya di atas. Di layar kecil satu
/// angka per baris.
class _Figures extends StatelessWidget {
  const _Figures(this.items);

  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) {
    final label = YbText.body(size: 13, color: YbColors.muted);
    final value = YbText.score(size: 18);
    if (ybCompact(context)) {
      return Column(
        children: [
          for (final (name, amount) in items)
            Row(
              children: [
                Expanded(child: Text(name, style: label)),
                Text(amount, style: value, softWrap: false),
              ],
            ),
        ],
      );
    }
    const gap = 10.0;
    return LayoutBuilder(
      builder: (context, box) {
        final cell = (box.maxWidth - gap * (items.length - 1)) / items.length;
        final size = ybFitSize(
          context,
          [for (final (_, amount) in items) amount],
          value,
          cell,
          min: 12,
        );
        return Row(
          spacing: gap,
          children: [
            for (final (name, amount) in items)
              SizedBox(
                width: cell,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: label),
                    Text(
                      amount,
                      style: value.copyWith(fontSize: size),
                      textScaler: TextScaler.noScaling,
                      softWrap: false,
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Amount extends StatelessWidget {
  const _Amount(this.amount);

  final int amount;

  @override
  Widget build(BuildContext context) => Text(
    formatRupiah(amount),
    style: YbText.score(size: 20),
    softWrap: false,
  );
}

/// Seksi yang kosong: satu baris saja, supaya halamannya tidak penuh kartu.
class _Quiet extends StatelessWidget {
  const _Quiet(this.text, {required this.icon});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => YbGroup(
    children: [YbListRow(icon: icon, title: text)],
  );
}
