import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/load_state.dart';
import '../../../app/theme.dart';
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
        if (stats.topProducts.isNotEmpty) ...[
          const YbSectionTitle('Produk paling sering dibuka'),
          const SizedBox(height: 10),
          _ProductTable(products: stats.topProducts),
          const SizedBox(height: 28),
        ],
        if (stats.weekly.isNotEmpty) ...[
          const YbSectionTitle('Per minggu'),
          const SizedBox(height: 10),
          _WeekChart(weeks: stats.weekly, now: ref.watch(nowProvider)()),
          const SizedBox(height: 28),
        ],
        if (stats.sources.isNotEmpty) ...[
          const YbSectionTitle('Produk dibuka dari'),
          const SizedBox(height: 10),
          YbGroup(
            look: YbCardLook.edged,
            children: [
              for (final e in stats.sources.entries)
                YbListRow(
                  title: e.key.label,
                  trailing: Text(
                    '${_count(e.value)} kali',
                    style: YbText.body(weight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 28),
        ],
        switch (stats.level) {
          StatsLevel.basic => _MoreStats(
            title: 'Statistik lengkap ada di Plus',
            points: const [
              'Produk yang paling sering dibuka',
              'Grafik per minggu',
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

/// Produk teratas sebagai tabel kecil: nama, berapa kali dibuka, dan berapa
/// kali berlanjut ke WhatsApp.
class _ProductTable extends StatelessWidget {
  const _ProductTable({required this.products});

  final List<TopProduct> products;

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
      Text head(String text) => Text(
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
              child: row(head('Produk'), head('Dibuka'), head('WhatsApp'), 10),
            ),
            for (final p in products) ...[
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

/// Dua batang per minggu: dibuka dan WhatsApp. Angkanya ditulis di atas
/// batang, jadi tidak bergantung pada warna saja.
class _WeekChart extends StatelessWidget {
  const _WeekChart({required this.weeks, required this.now});

  final List<WeekStat> weeks;
  final DateTime now;

  static const _height = 96.0;

  Color get _contact => YbColors.isDark ? YbColors.accent : YbBrand.limeDot;

  String _range(WeekStat w) {
    final start = w.weekStart;
    final end = DateTime(start.year, start.month, start.day + 6);
    final today = DateTime(now.year, now.month, now.day);
    if (!today.isBefore(start) && !today.isAfter(end)) return 'Minggu ini';
    return start.month == end.month
        ? '${start.day}–${shortDate(end)}'
        : '${shortDate(start)}–${shortDate(end)}';
  }

  @override
  Widget build(BuildContext context) {
    final top = weeks.fold(
      1,
      (m, w) => [m, w.taps, w.contacts].reduce((a, b) => a > b ? a : b),
    );
    Widget bar(int value, Color color) => Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _count(value),
              style: YbText.score(size: 16),
              softWrap: false,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            height: (_height * value / top).clamp(3.0, _height),
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(5),
              ),
            ),
          ),
        ],
      ),
    );
    Widget key(Color color, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
        ),
      ],
    );
    return YbCard(
      look: YbCardLook.edged,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                key(YbColors.primary, 'Produk dibuka'),
                key(_contact, 'WhatsApp ditekan'),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final w in weeks)
                Expanded(
                  child: Semantics(
                    label:
                        '${_range(w)}, dibuka ${w.taps} kali, '
                        'WhatsApp ${w.contacts} kali',
                    excludeSemantics: true,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          bar(w.taps, YbColors.primary),
                          bar(w.contacts, _contact),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Divider(height: 1, thickness: 1, color: YbColors.control),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final w in weeks)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Text(
                        _range(w),
                        textAlign: TextAlign.center,
                        style: YbText.body(size: 12, color: YbColors.muted),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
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
