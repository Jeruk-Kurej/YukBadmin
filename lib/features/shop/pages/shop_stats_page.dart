import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/data/load_state.dart';
import '../../../core/widgets/bar_chart.dart';
import '../../../core/widgets/court_scene.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/money.dart';
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/yb_brand.dart' show YbNightHeader, YbNightLayout;
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart' show shortDate;
import '../../gear/state/gear_providers.dart';
import '../../manage/data/manage_models.dart' show initialsOf;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/shop_advice.dart';
import '../data/shop_offer.dart' show ShopPlan;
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

/// Statistik Pengunjung toko: berapa kali produk terlihat, halaman toko dan
/// produknya dibuka, dan tombol WhatsApp ditekan dalam 30 hari terakhir.
class ShopStatsPage extends ConsumerWidget {
  const ShopStatsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shop = ref.watch(ownShopProvider.select((s) => s.shop));
    final repo = ref.watch(statsRepositoryProvider);
    final async = shop == null || repo == null
        ? null
        : ref.watch(shopStatsProvider(shop.id)).orFailed;
    final stats = async?.value;
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Statistik pengunjung',
          bottom: stats == null || stats.isEmpty ? null : _Visits(stats),
        ),
        body: shop == null
            ? ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: const [ShopUnavailable()],
              )
            : async == null
            ? const YbCourtEmpty(
                title: 'Statistik butuh server',
                message:
                    'Statistik butuh koneksi ke server dan tidak tersedia di '
                    'mode lokal.',
              )
            : async.when(
                loading: () => const Center(child: YbLoading()),
                error: (_, _) => YbOffline(
                  title: 'Statistik belum termuat',
                  onRetry: () => ref.invalidate(shopStatsProvider(shop.id)),
                ),
                data: (s) => s.isEmpty
                    ? const YbCourtEmpty(
                        title: 'Belum ada kunjungan',
                        message:
                            'Angka muncul setelah pemain melihat atau membuka '
                            'produkmu di YukBadmin.',
                      )
                    : Builder(
                        builder: (context) => ListView(
                          padding: EdgeInsets.fromLTRB(
                            20,
                            20,
                            20,
                            ybScrollBottom(context),
                          ),
                          children: [_StatsContent(shopId: shop.id, stats: s)],
                        ),
                      ),
              ),
      ),
    );
  }
}

/// Angka besar di kepala: berapa kali halaman toko dibuka. Server lama belum
/// mencatatnya, jadi dipakai kali produk dibuka.
class _Visits extends StatelessWidget {
  const _Visits(this.stats);

  final ShopStats stats;

  @override
  Widget build(BuildContext context) {
    final small = YbText.body(size: 14, color: YbBrand.nightMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${stats.visits == null ? 'Produk' : 'Halaman toko'} dibuka, 30 hari '
          'terakhir',
          textAlign: TextAlign.start,
          style: small,
        ),
        YbBigCount(stats.visits ?? stats.taps, 'kali', color: YbColors.accent),
        const SizedBox(height: 4),
        Text(
          'Kunjunganmu sendiri tidak dihitung.',
          textAlign: TextAlign.start,
          style: small.copyWith(fontSize: 13),
        ),
      ],
    );
  }
}

class _StatsContent extends ConsumerWidget {
  const _StatsContent({required this.shopId, required this.stats});

  final String shopId;
  final ShopStats stats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final products = ref.watch(ownShopProvider.select((s) => s.products));
    final basic = stats.level == StatsLevel.basic;
    final advice = basic ? const <ShopAdvice>[] : shopAdvice(stats, products);
    const gap = SizedBox(height: 28);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const YbSectionTitle('Dari dilihat sampai ditanya'),
        const SizedBox(height: 8),
        _Funnel(stats: stats),
        const SizedBox(height: 24),
        if (basic)
          const _PlusCard()
        else ...[
          YbSectionTitle(
            'Saran',
            action: advice.length > 1 ? 'Lihat ${advice.length} saran' : null,
            onAction: () => context.push('/toko-saya/saran'),
          ),
          const SizedBox(height: 10),
          if (advice.isEmpty)
            Text(
              stats.taps < minTapsForAdvice
                  ? 'Saran muncul setelah produk dibuka $minTapsForAdvice kali.'
                  : 'Belum ada yang perlu diubah.',
              style: YbText.body(size: 14, color: YbColors.muted),
            )
          else
            AdviceCard(advice.first, first: true),
          if (stats.weekly.isNotEmpty) ...[
            gap,
            _Weeks(weekly: stats.weekly, now: ref.watch(nowProvider)()),
          ],
          if (stats.topProducts.isNotEmpty) ...[
            gap,
            const YbSectionTitle('Produk paling sering dibuka'),
            const SizedBox(height: 4),
            YbFlatList(
              children: [
                for (final p in stats.topProducts)
                  _CountRow(
                    title: p.name,
                    subtitle: 'WhatsApp ${_count(p.contacts)} kali',
                    count: p.taps,
                  ),
              ],
            ),
          ],
          if (stats.sources.isNotEmpty) ...[
            gap,
            const YbSectionTitle('Produk dibuka dari'),
            const SizedBox(height: 4),
            YbFlatList(
              children: [
                for (final MapEntry(key: source, value: count)
                    in stats.sources.entries)
                  _CountRow(title: source.label, count: count),
              ],
            ),
          ],
          gap,
          _Interested(shopId: shopId),
        ],
      ],
    );
  }
}

/// Satu baris angka tanpa kotak: nama di kiri, berapa kali di kanan.
class _CountRow extends StatelessWidget {
  const _CountRow({required this.title, this.subtitle, required this.count});

  final String title;
  final String? subtitle;
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$title, dibuka $count kali${subtitle == null ? '' : ', $subtitle'}',
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: YbText.body(size: 15, weight: FontWeight.w600),
                ),
                if (subtitle case final subtitle?)
                  Text(
                    subtitle,
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(_count(count), style: YbText.score(size: 24)),
        ],
      ),
    ),
  );
}

/// Ajakan ke Plus di statistik paket Basic.
class _PlusCard extends StatelessWidget {
  const _PlusCard();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: YbBrand.chipNight,
      borderRadius: BorderRadius.circular(YbRadius.lg),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Mau tahu produk mana yang paling dicari?',
          style: YbText.display(size: 19, color: YbColors.onNight),
        ),
        const SizedBox(height: 6),
        for (final point in const [
          'Grafik per minggu dan perkiraannya',
          'Produk terlaris dan asal pengunjung',
          'Saran dan nama peminat',
        ])
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.check_rounded, size: 19, color: YbColors.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    point,
                    style: YbText.body(size: 14, color: YbColors.onNight),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: () => context.push('/toko-saya/paket'),
          child: const Text('Lihat paket Plus'),
        ),
        const SizedBox(height: 10),
        Text(
          '${formatRupiah(ShopPlan.plus.monthlyPrice)} per bulan',
          textAlign: TextAlign.center,
          style: YbText.body(size: 13, color: YbBrand.nightMuted),
        ),
      ],
    ),
  );
}

/// Satu saran: angkanya, sebabnya, dan tombol ke produknya.
class AdviceCard extends StatelessWidget {
  const AdviceCard(this.advice, {super.key, this.first = false});

  final ShopAdvice advice;

  /// Yang paling perlu ditindak: tepinya gelap dan tombolnya biru.
  final bool first;

  @override
  Widget build(BuildContext context) {
    final a = advice;
    final open = a.kind == AdviceKind.laris
        ? '/produk/${a.product.id}'
        : '/toko-saya/produk/${a.product.id}';
    return YbCard(
      highlight: first,
      look: YbCardLook.edged,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 58,
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _count(a.count),
                        style: YbText.score(size: 34, color: YbColors.primary),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        a.unit,
                        style: YbText.body(size: 13, color: YbColors.muted),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.title, style: YbText.display(size: 16)),
                    const SizedBox(height: 4),
                    Text(
                      a.detail,
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (first)
            FilledButton(
              style: YbButtons.blue.merge(YbButtons.small),
              onPressed: () => context.push(open),
              child: Text(a.action),
            )
          else
            OutlinedButton(
              style: YbButtons.small,
              onPressed: () => context.push(open),
              child: Text(a.action),
            ),
        ],
      ),
    );
  }
}

/// Semua saran dari statistik.
class ShopAdvicePage extends ConsumerWidget {
  const ShopAdvicePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(ownShopProvider);
    final shop = own.shop;
    final repo = ref.watch(statsRepositoryProvider);
    final stats = shop == null || repo == null
        ? null
        : ref.watch(shopStatsProvider(shop.id)).value;
    final advice = stats == null || stats.level == StatsLevel.basic
        ? const <ShopAdvice>[]
        : shopAdvice(stats, own.products);
    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(
          title: 'Saran',
          bottom: Text('Dari pengunjung 30 hari terakhir'),
        ),
        body: advice.isEmpty
            ? const YbCourtEmpty(
                title: 'Belum ada saran',
                message:
                    'Saran muncul setelah produk dibuka $minTapsForAdvice kali.',
              )
            : Builder(
                builder: (context) => ListView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    18,
                    20,
                    ybScrollBottom(context),
                  ),
                  children: [
                    for (final (i, a) in advice.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AdviceCard(a, first: i == 0),
                      ),
                    const SizedBox(height: 6),
                    Text(
                      'Saran muncul setelah produk dibuka $minTapsForAdvice '
                      'kali.',
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// "1.280"
String _count(int n) => formatRupiah(n).substring(2);

/// Angka utama sebagai corong: dari sekian kali tampil, sekian dibuka, lalu
/// sekian yang menghubungi. Panjang batangnya sebanding dengan angkanya.
class _Funnel extends StatelessWidget {
  const _Funnel({required this.stats});

  final ShopStats stats;

  @override
  Widget build(BuildContext context) {
    final steps = [
      (stats.impressions, 'Produk tampil'),
      (stats.taps, 'Produk dibuka'),
      (stats.contacts, 'WhatsApp ditekan'),
    ];
    final top = steps.fold(1, (m, s) => s.$1 > m ? s.$1 : m);
    return Column(
      children: [
        for (final (value, label) in steps)
          Semantics(
            label: '$label ${_count(value)} kali',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  SizedBox(
                    width: ybWithText(context, 60).clamp(60.0, 84.0),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        _count(value),
                        style: YbText.score(size: 32),
                        softWrap: false,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: YbText.body(size: 14)),
                        const SizedBox(height: 5),
                        FractionallySizedBox(
                          // Yang kecil tetap terlihat sebagai titik.
                          widthFactor: value == 0
                              ? 0
                              : (value / top).clamp(0.035, 1),
                          child: Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: YbColors.primary,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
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

  static String _spoken(WeekStat w) =>
      'dibuka ${w.taps} kali, WhatsApp ${w.contacts} kali';

  List<ChartColumn> _columns(List<WeekStat> weeks, WeekForecast? forecast) {
    final all = [...weeks, ?forecast?.next];
    return [
      for (final (i, w) in all.indexed)
        if (i == weeks.length)
          ChartColumn(
            label: shortDate(w.weekStart),
            values: const [0],
            expected: [w.taps],
            spoken: '${weekRange(w.weekStart)}, perkiraan ${_spoken(w)}',
          )
        else
          ChartColumn(
            label: shortDate(w.weekStart),
            values: [w.taps],
            expected: [
              if (forecast?.rest case final rest?
                  when i == weeks.length - 1) ...[
                rest.taps,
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
        YbBarChart(
          label: 'Grafik pengunjung per minggu',
          series: [(name: 'Produk dibuka', color: YbChart.first)],
          columns: columns,
          selected: selected,
          onSelect: (i) => setState(() => _picked = i),
        ),
        const SizedBox(height: 10),
        Text(
          _caption(weeks, forecast, selected),
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
      ],
    );
  }

  /// Angka minggu yang dipilih dalam satu kalimat.
  String _caption(List<WeekStat> weeks, WeekForecast? forecast, int selected) {
    if (selected == weeks.length) {
      final next = forecast!.next;
      return 'Perkiraan ${weekRange(next.weekStart)}: dibuka '
          '${_count(next.taps)} kali, dari rata-rata ${forecast.sample} minggu '
          'terakhir.';
    }
    final w = weeks[selected];
    return '${weekRange(w.weekStart)}: dibuka ${_count(w.taps)} kali, WhatsApp '
        '${_count(w.contacts)} kali.'
        '${forecast == null ? ' Perkiraan muncul setelah $minForecastWeeks '
                  'minggu penuh.' : ''}';
  }
}

/// Pemain yang mengizinkan namanya dilihat toko.
class _Interested extends ConsumerWidget {
  const _Interested({required this.shopId});

  final String shopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = YbText.body(size: 13, color: YbColors.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            const YbSectionTitle('Peminat'),
            Text('Yang mengizinkan namanya dilihat', style: muted),
          ],
        ),
        const SizedBox(height: 4),
        ref
            .watch(shopInterestedProvider(shopId))
            .orFailed
            .when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: YbLoading()),
              ),
              error: (_, _) => Row(
                children: [
                  Expanded(
                    child: Text('Daftar peminat belum termuat.', style: muted),
                  ),
                  TextButton(
                    onPressed: () =>
                        ref.invalidate(shopInterestedProvider(shopId)),
                    child: const Text('Coba lagi'),
                  ),
                ],
              ),
              data: (list) => list.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Belum ada pemain yang mengizinkan namanya dilihat '
                        'toko.',
                        style: muted,
                      ),
                    )
                  : YbPagedGroup<Interested>(
                      flat: true,
                      items: list,
                      itemBuilder: (i) => YbListRow(
                        flat: true,
                        leading: YbAvatar(initialsOf(i.name), size: 40),
                        title: i.name,
                        subtitle: 'Membuka produkmu ${_count(i.taps)} kali',
                      ),
                    ),
            ),
      ],
    );
  }
}
