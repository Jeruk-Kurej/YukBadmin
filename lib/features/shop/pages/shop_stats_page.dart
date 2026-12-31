import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/load_state.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/bar_chart.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/yb_brand.dart' show YbNightHeader, YbNightLayout;
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart' show shortDate;
import '../../gear/state/gear_providers.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/stats_models.dart';
import '../state/stats_providers.dart';
import 'shop_plan_page.dart' show ShopUnavailable;

/// Baris "Statistik pengunjung" yang membuka halaman statistik toko.
class ShopStatsRow extends StatelessWidget {
  const ShopStatsRow({super.key});

  @override
  Widget build(BuildContext context) {
    return YbListRow(
      icon: Icons.insights_outlined,
      title: 'Statistik pengunjung',
      subtitle: 'Berapa kali produkmu dilihat, dibuka, dan ditanyakan',
      onTap: () => context.push('/toko-saya/statistik'),
    );
  }
}

/// Statistik Pengunjung toko: berapa kali produk terlihat, dibuka, dan
/// berapa kali tombol WhatsApp ditekan dalam 30 hari terakhir.
class ShopStatsPage extends ConsumerWidget {
  const ShopStatsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shop = ref.watch(ownShopProvider.select((s) => s.shop));
    final repo = ref.watch(statsRepositoryProvider);
    final stats = shop == null || repo == null
        ? null
        : ref.watch(shopStatsProvider(shop.id)).value;
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Statistik pengunjung',
          bottom: stats == null || stats.isEmpty
              ? const Text('30 hari terakhir')
              : _Funnel(stats: stats),
        ),
        body: Builder(
          builder: (context) => ListView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
            children: [
              if (shop == null)
                const ShopUnavailable()
              else if (repo == null)
                const YbEmptyState(
                  look: YbCardLook.edged,
                  icon: Icons.cloud_off_outlined,
                  title: 'Statistik butuh server',
                  message:
                      'Statistik butuh koneksi ke server dan tidak tersedia '
                      'di mode lokal.',
                )
              else
                _StatsBody(shopId: shop.id),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatsBody extends ConsumerWidget {
  const _StatsBody({required this.shopId});

  final String shopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(shopStatsProvider(shopId));
    return stats.orFailed.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: YbLoading()),
      ),
      error: (_, _) => YbEmptyState(
        look: YbCardLook.edged,
        icon: Icons.cloud_off_outlined,
        title: 'Statistik belum termuat',
        message: 'Periksa koneksi internetmu, lalu coba lagi.',
        actionLabel: 'Coba lagi',
        onAction: () => ref.invalidate(shopStatsProvider(shopId)),
      ),
      data: (s) => s.isEmpty
          ? const YbEmptyState(
              look: YbCardLook.edged,
              icon: Icons.insights_outlined,
              title: 'Belum ada kunjungan',
              message:
                  'Angka muncul setelah pemain melihat atau membuka produkmu '
                  'di YukBadmin.',
            )
          : _StatsContent(shopId: shopId, stats: s),
    );
  }
}

class _StatsContent extends ConsumerWidget {
  const _StatsContent({required this.shopId, required this.stats});

  final String shopId;
  final ShopStats stats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stats.weekly.isNotEmpty) ...[
          _Weeks(weekly: stats.weekly, now: ref.watch(nowProvider)()),
          const SizedBox(height: 28),
        ],
        if (stats.topProducts.isNotEmpty) ...[
          const YbSectionTitle('Produk paling sering dibuka'),
          const SizedBox(height: 10),
          _CountTable(
            head: 'Produk',
            rows: [
              for (final p in stats.topProducts)
                (name: p.name, taps: p.taps, contacts: p.contacts),
            ],
          ),
          const SizedBox(height: 28),
        ],
        if (stats.sources.isNotEmpty) ...[
          const YbSectionTitle('Produk dibuka dari'),
          const SizedBox(height: 10),
          _Sources(stats.sources),
          const SizedBox(height: 28),
        ],
        switch (stats.level) {
          StatsLevel.basic => _MoreStats(
            title: 'Statistik lengkap ada di Plus',
            points: const [
              'Produk yang paling sering dibuka',
              'Grafik per minggu dan perkiraannya',
              'Pengunjung datang dari mana',
            ],
          ),
          StatsLevel.plus => _MoreStats(
            title: 'Nama peminat ada di Pro',
            points: const ['Pemain yang mengizinkan namanya dilihat toko'],
          ),
          StatsLevel.pro => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const YbSectionTitle('Peminat'),
              const SizedBox(height: 4),
              _Interested(shopId: shopId),
            ],
          ),
        },
      ],
    );
  }
}

/// Statistik yang ada di paket berikutnya, dengan jalan ke halaman Paket toko.
class _MoreStats extends StatelessWidget {
  const _MoreStats({required this.title, required this.points});

  final String title;
  final List<String> points;

  @override
  Widget build(BuildContext context) => YbCard(
    look: YbCardLook.edged,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: YbText.display(size: 18)),
        for (final p in points)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_outline_rounded,
                  size: 18,
                  color: YbColors.muted,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(p, style: YbText.body(size: 14))),
              ],
            ),
          ),
        const SizedBox(height: 14),
        OutlinedButton(
          onPressed: () => context.push('/toko-saya/paket'),
          child: const Text('Lihat paket toko'),
        ),
      ],
    ),
  );
}

/// "1.280"
String _count(int n) => formatRupiah(n).substring(2);

/// Tiga angka utama sebagai corong: dari sekian kali tampil, sekian dibuka,
/// lalu sekian yang menghubungi. Panjang batangnya sebanding dengan angkanya.
class _Funnel extends StatelessWidget {
  const _Funnel({required this.stats});

  final ShopStats stats;

  @override
  Widget build(BuildContext context) {
    final steps = [
      (stats.impressions, 'kali produkmu tampil di layar'),
      (stats.taps, 'kali halaman produk dibuka'),
      (stats.contacts, 'kali tombol WhatsApp ditekan'),
    ];
    final top = steps.fold(1, (m, s) => s.$1 > m ? s.$1 : m);
    final number = ybWithText(context, 76).clamp(76.0, 104.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('30 hari terakhir', textAlign: TextAlign.center),
        const SizedBox(height: 14),
        for (final (value, label) in steps)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: number,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _count(value),
                        style: YbText.score(size: 36, color: YbColors.onNight),
                        softWrap: false,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          label,
                          textAlign: TextAlign.start,
                          style: YbText.body(
                            size: 14,
                            color: YbColors.onNight.withValues(alpha: 0.85),
                          ),
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: value / top,
                          minHeight: 8,
                          color: YbColors.accent,
                          backgroundColor: YbColors.onNight.withValues(
                            alpha: 0.14,
                          ),
                          borderRadius: BorderRadius.circular(YbRadius.pill),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Tabel kecil: nama, berapa kali dibuka, dan berapa kali berlanjut ke
/// WhatsApp. Untuk produk teratas dan untuk tiap minggu.
class _CountTable extends StatelessWidget {
  const _CountTable({required this.head, required this.rows});

  /// Kepala kolom nama.
  final String head;
  final List<({String name, int taps, int contacts})> rows;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final column = math.max(66.0, box.maxWidth * 0.21);
      final headStyle = YbText.body(size: 13, color: YbColors.muted);
      // Kepala kolom sama besar, walau "WhatsApp" lebih panjang.
      final headSize = ybFitSize(
        context,
        const ['Dibuka', 'WhatsApp'],
        headStyle,
        column - 8,
        min: 10,
      );
      Widget cell(Widget child) => Container(
        width: column,
        padding: const EdgeInsets.only(left: 8),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: child,
        ),
      );
      Widget row(Widget name, Widget taps, Widget contacts, double pad) =>
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: pad),
            child: Row(
              children: [
                Expanded(child: name),
                cell(taps),
                cell(contacts),
              ],
            ),
          );
      Text title(String text) => Text(
        text,
        style: headStyle.copyWith(fontSize: headSize),
        textScaler: TextScaler.noScaling,
        softWrap: false,
      );
      return YbCard(
        look: YbCardLook.edged,
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            ExcludeSemantics(
              child: row(title(head), title('Dibuka'), title('WhatsApp'), 10),
            ),
            for (final p in rows) ...[
              Divider(height: 1, color: YbColors.line),
              Semantics(
                label:
                    '${p.name}, dibuka ${p.taps} kali, '
                    'WhatsApp ${p.contacts} kali',
                excludeSemantics: true,
                child: row(
                  Text(p.name, style: YbText.body(weight: FontWeight.w600)),
                  Text(
                    _count(p.taps),
                    style: YbText.score(size: 20),
                    softWrap: false,
                  ),
                  Text(
                    _count(p.contacts),
                    style: YbText.score(size: 20),
                    softWrap: false,
                  ),
                  12,
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}

/// Grafik per minggu dengan perkiraan minggu depan. Angka minggu yang dipilih
/// ditulis di bawah grafik, lalu semua minggu dalam tabel.
class _Weeks extends StatefulWidget {
  const _Weeks({required this.weekly, required this.now});

  final List<WeekStat> weekly;
  final DateTime now;

  @override
  State<_Weeks> createState() => _WeeksState();
}

class _WeeksState extends State<_Weeks> {
  /// Kolom yang dipilih. Null: minggu ini.
  int? _picked;

  static String _short(DateTime start) {
    final end = DateTime(start.year, start.month, start.day + 6);
    return start.month == end.month
        ? '${start.day}–${shortDate(end)}'
        : '${shortDate(start)}–${shortDate(end)}';
  }

  static String _spoken(WeekStat w) =>
      'dibuka ${w.taps} kali, WhatsApp ${w.contacts} kali';

  List<ChartColumn> _columns(List<WeekStat> weeks, WeekForecast? forecast) {
    final all = [...weeks, ?forecast?.next];
    // Bulannya ditulis di kolom pertama dan saat berganti.
    String? month(int i) =>
        i == 0 || all[i].weekStart.month != all[i - 1].weekStart.month
        ? shortDate(all[i].weekStart).split(' ').last
        : null;
    return [
      for (final (i, w) in all.indexed)
        if (i == weeks.length)
          ChartColumn(
            label: '${w.weekStart.day}',
            note: month(i),
            values: const [0, 0],
            expected: [w.taps, w.contacts],
            spoken: '${weekRange(w.weekStart)}, perkiraan ${_spoken(w)}',
          )
        else
          ChartColumn(
            label: '${w.weekStart.day}',
            note: month(i),
            values: [w.taps, w.contacts],
            expected: [
              if (forecast?.rest case final rest?
                  when i == weeks.length - 1) ...[
                rest.taps,
                rest.contacts,
              ],
            ],
            spoken: '${weekRange(w.weekStart)}, ${_spoken(w)}',
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final weeks = weekTimeline(widget.weekly, widget.now);
    final forecast = weekForecast(widget.weekly, widget.now);
    final columns = _columns(weeks, forecast);
    final selected = (_picked ?? weeks.length - 1).clamp(0, columns.length - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const YbSectionTitle('Per minggu'),
        const SizedBox(height: 10),
        YbCard(
          look: YbCardLook.edged,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YbBarChart(
                label: 'Grafik pengunjung per minggu',
                series: [
                  (name: 'Dibuka', color: YbChart.first),
                  (name: 'WhatsApp', color: YbChart.second),
                ],
                columns: columns,
                selected: selected,
                onSelect: (i) => setState(() => _picked = i),
                tickText: _count,
              ),
              const SizedBox(height: 16),
              ..._details(weeks, forecast, selected),
            ],
          ),
        ),
        if (weeks.length > 1) ...[
          const SizedBox(height: 28),
          const YbSectionTitle('Semua minggu'),
          const SizedBox(height: 10),
          _CountTable(
            head: 'Minggu',
            rows: [
              for (final w in weeks.reversed)
                (name: _short(w.weekStart), taps: w.taps, contacts: w.contacts),
            ],
          ),
        ],
      ],
    );
  }

  /// Angka minggu yang dipilih, lalu satu kalimat artinya.
  List<Widget> _details(
    List<WeekStat> weeks,
    WeekForecast? forecast,
    int selected,
  ) {
    final guess = selected == weeks.length;
    final week = guess ? forecast!.next : weeks[selected];
    final range = weekRange(week.weekStart);
    final change = guess || selected == 0
        ? 0
        : week.taps - weeks[selected - 1].taps;
    final current = selected == weeks.length - 1;
    return [
      Text(
        guess
            ? 'Perkiraan $range'
            : current
            ? 'Minggu ini, $range'
            : range,
        style: YbText.body(weight: FontWeight.w600),
      ),
      const SizedBox(height: 10),
      YbStatRow([
        for (final (value, label) in [
          (week.impressions, 'Tampil'),
          (week.taps, 'Dibuka'),
          (week.contacts, 'WhatsApp'),
        ])
          (Text(_count(value), style: YbText.score(size: 26)), label),
      ], line: YbColors.line),
      const SizedBox(height: 10),
      Text(
        guess
            ? 'Dari rata-rata ${forecast!.sample} minggu terakhir.'
            : current && forecast == null
            ? 'Perkiraan muncul setelah $minForecastWeeks minggu penuh.'
            : current
            ? 'Perkiraan akhir minggu: dibuka '
                  '${_count(week.taps + forecast!.rest.taps)} kali.'
            : change == 0
            ? selected == 0
                  ? 'Minggu paling awal di grafik ini.'
                  : 'Sama dengan minggu sebelumnya.'
            : 'Dibuka ${_count(change.abs())} kali lebih '
                  '${change > 0 ? 'banyak' : 'sedikit'} dari minggu '
                  'sebelumnya.',
        style: YbText.body(size: 13, color: YbColors.muted),
      ),
    ];
  }
}

/// Dari layar mana pemain membuka produk, dengan bagiannya dari semuanya.
class _Sources extends StatelessWidget {
  const _Sources(this.sources);

  final Map<StatSource, int> sources;

  @override
  Widget build(BuildContext context) {
    final all = sources.values.fold(0, (sum, v) => sum + v);
    return YbGroup(
      children: [
        for (final MapEntry(key: source, value: count) in sources.entries)
          YbMeterRow(
            title: source.label,
            subtitle: '${_count(count)} kali',
            value: '${(count * 100 / all).round()}%',
            ratio: count / all,
          ),
      ],
    );
  }
}

class _Interested extends ConsumerWidget {
  const _Interested({required this.shopId});

  final String shopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final interested = ref.watch(shopInterestedProvider(shopId));
    return interested.orFailed.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: YbLoading()),
      ),
      error: (_, _) => YbEmptyState(
        look: YbCardLook.edged,
        icon: Icons.cloud_off_outlined,
        title: 'Daftar peminat belum termuat',
        message: 'Periksa koneksi internetmu, lalu coba lagi.',
        actionLabel: 'Coba lagi',
        onAction: () => ref.invalidate(shopInterestedProvider(shopId)),
      ),
      data: (list) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Hanya pemain yang mengizinkan yang tampil di sini, jadi '
            'jumlahnya bisa lebih sedikit dari angka di atas.',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
          const SizedBox(height: 10),
          if (list.isEmpty)
            const YbEmptyState(
              look: YbCardLook.edged,
              icon: Icons.people_outline_rounded,
              title: 'Belum ada peminat yang terlihat',
              message:
                  'Belum ada pemain yang mengizinkan namanya dilihat toko.',
            )
          else
            YbPagedGroup<Interested>(
              items: list,
              itemBuilder: (i) => YbListRow(
                title: i.name,
                subtitle: 'Membuka produkmu ${_count(i.taps)} kali',
              ),
            ),
        ],
      ),
    );
  }
}
