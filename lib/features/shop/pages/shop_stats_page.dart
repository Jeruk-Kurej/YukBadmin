import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart' show shortDate;
import '../../gear/state/gear_providers.dart';
import '../../manage/pages/manage_widgets.dart' show PageHeader;
import '../data/stats_models.dart';
import '../state/stats_providers.dart';

/// Baris "Statistik Pengunjung" yang membuka halaman statistik toko.
class ShopStatsRow extends StatelessWidget {
  const ShopStatsRow({super.key});

  @override
  Widget build(BuildContext context) {
    return YbListRow(
      icon: Icons.insights_outlined,
      title: 'Statistik Pengunjung',
      subtitle: 'Tayangan, tekan, dan kontak WhatsApp 30 hari terakhir',
      onTap: () => context.push('/toko-saya/statistik'),
    );
  }
}

/// Statistik Pengunjung toko: berapa kali produk terlihat, dibuka, dan
/// berapa orang menghubungi lewat WhatsApp dalam 30 hari terakhir.
class ShopStatsPage extends ConsumerWidget {
  const ShopStatsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shop = ref.watch(ownShopProvider.select((s) => s.shop));
    final repo = ref.watch(statsRepositoryProvider);
    return Scaffold(
      body: YbCollapsingTitle(
        title: 'Statistik Pengunjung',
        back: true,
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 16, 20, ybScrollBottom(context)),
            children: [
              const PageHeader(title: 'Statistik Pengunjung'),
              const SizedBox(height: 16),
              if (shop == null)
                const YbEmptyState(
                  look: YbCardLook.edged,
                  icon: Icons.storefront_outlined,
                  title: 'Toko belum terdaftar',
                  message: 'Statistik muncul setelah tokomu terdaftar.',
                )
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
    return stats.when(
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
    final maxTaps = stats.weekly.fold<int>(
      1,
      (m, w) => w.taps > m ? w.taps : m,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Tiga angka utama dalam satu papan skor, supaya lebarnya seragam dan
        // bisa dibandingkan sekali lihat.
        YbCard(
          look: YbCardLook.board,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Figure(
                label: 'Tayangan',
                value: stats.impressions,
                hint: 'Produk muncul di layar pemain',
              ),
              const _FigureDivider(),
              _Figure(
                label: 'Tekan produk',
                value: stats.taps,
                hint: 'Pemain membuka halaman produk',
              ),
              const _FigureDivider(),
              _Figure(
                label: 'Kontak WhatsApp',
                value: stats.contacts,
                hint: 'Pemain menekan tombol WhatsApp',
              ),
            ],
          ),
        ),
        if (stats.topProducts.isNotEmpty) ...[
          const SizedBox(height: 24),
          YbSectionTitle('Produk teratas'),
          const SizedBox(height: 10),
          YbGroup(
            look: YbCardLook.edged,
            children: [
              for (final p in stats.topProducts)
                YbListRow(
                  title: p.name,
                  subtitle: '${p.taps} tekan · ${p.contacts} kontak',
                ),
            ],
          ),
        ],
        if (stats.weekly.isNotEmpty) ...[
          const SizedBox(height: 24),
          YbSectionTitle('Tren mingguan'),
          const SizedBox(height: 10),
          YbCard(
            look: YbCardLook.edged,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final w in stats.weekly)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Minggu ${shortDate(w.weekStart)} · ${w.taps} tekan, '
                          '${w.contacts} kontak',
                          style: YbText.body(size: 13, color: YbColors.muted),
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: w.taps / maxTaps,
                          minHeight: 8,
                          color: YbColors.primary,
                          backgroundColor: YbColors.line,
                          borderRadius: BorderRadius.circular(YbRadius.sm),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (stats.sources.isNotEmpty) ...[
          const SizedBox(height: 24),
          YbSectionTitle('Sumber kunjungan'),
          const SizedBox(height: 10),
          YbGroup(
            look: YbCardLook.edged,
            children: [
              for (final e in stats.sources.entries)
                YbListRow(
                  title: e.key.label,
                  trailing: Text(
                    '${e.value} tekan',
                    style: YbText.body(size: 14, color: YbColors.muted),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        YbSectionTitle('Peminat'),
        const SizedBox(height: 10),
        _Interested(shopId: shopId),
      ],
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, required this.hint});

  final String label;
  final int value;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final soft = YbColors.onNight.withValues(alpha: 0.75);
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: YbText.body(
                    size: 15,
                    weight: FontWeight.w600,
                    color: YbColors.onNight,
                  ),
                ),
                Text(hint, style: YbText.body(size: 12, color: soft)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '$value',
            style: YbText.display(size: 32, color: YbColors.onNight),
          ),
        ],
      ),
    );
  }
}

class _FigureDivider extends StatelessWidget {
  const _FigureDivider();

  @override
  Widget build(BuildContext context) =>
      Divider(height: 24, color: YbColors.onNight.withValues(alpha: 0.2));
}

class _Interested extends ConsumerWidget {
  const _Interested({required this.shopId});

  final String shopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final interested = ref.watch(shopInterestedProvider(shopId));
    return interested.when(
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
            'jumlahnya bisa lebih kecil dari total tekan.',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
          const SizedBox(height: 10),
          if (list.isEmpty)
            const YbEmptyState(
              look: YbCardLook.edged,
              icon: Icons.people_outline,
              title: 'Belum ada peminat yang terlihat',
              message:
                  'Belum ada pemain yang mengizinkan namanya dilihat toko.',
            )
          else
            YbPagedGroup<Interested>(
              items: list,
              itemBuilder: (i) =>
                  YbListRow(title: i.name, subtitle: '${i.taps} tekan'),
            ),
        ],
      ),
    );
  }
}
