import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/data/load_state.dart';
import '../../../core/widgets/court_scene.dart';
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/data/manage_models.dart' show formatLongDate;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../state/admin_seen.dart';
import '../state/admin_shops.dart';
import '../state/admin_waiting.dart';
import '../widgets/admin_widgets.dart';

/// Kelompok toko di tab Toko admin.
enum AdminShopGroup {
  pengajuan('Pengajuan'),
  aktif('Aktif'),
  lainnya('Lainnya');

  const AdminShopGroup(this.label);
  final String label;

  static AdminShopGroup of(Shop s) => s.hidden || s.deleteAt != null
      ? lainnya
      : switch (s.status) {
          ShopStatus.menungguTinjauan || ShopStatus.ditawari => pengajuan,
          ShopStatus.aktif => aktif,
          ShopStatus.ditolak => lainnya,
        };
}

/// Tab Toko mode Admin: pengajuan yang perlu ditinjau, toko aktif beserta sisa
/// paketnya, lalu yang ditolak, dinonaktifkan, atau sedang dihapus.
class AdminShopsPage extends ConsumerStatefulWidget {
  const AdminShopsPage({super.key});

  @override
  ConsumerState<AdminShopsPage> createState() => _AdminShopsPageState();
}

class _AdminShopsPageState extends ConsumerState<AdminShopsPage> {
  AdminShopGroup _group = AdminShopGroup.pengajuan;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(allShopsProvider);
    final now = ref.watch(nowProvider)();
    final seen = ref.watch(adminSeenProvider);
    final appeals = ref.watch(shopAppealsProvider);
    final products = <String, List<Product>>{};
    for (final p in ref.watch(allProductsProvider).value ?? const <Product>[]) {
      (products[p.shopId] ??= []).add(p);
    }
    final all = [...?async.value]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    List<Shop> of(AdminShopGroup g) =>
        all.where((s) => AdminShopGroup.of(s) == g).toList();
    final shown = of(_group);
    final badges = {
      AdminShopGroup.pengajuan: of(AdminShopGroup.pengajuan)
          .where((s) => s.status == ShopStatus.menungguTinjauan)
          .length,
      AdminShopGroup.aktif: all.where((s) => shopNeedsWork(s, now)).length,
      AdminShopGroup.lainnya: appeals.length,
    };
    String label(AdminShopGroup g) =>
        g == AdminShopGroup.lainnya || badges[g]! > 0 || !async.hasValue
        ? g.label
        : '${g.label} ${of(g).length}';

    Widget section(
      String title,
      List<Shop> items,
      Widget Function(Shop) status, {
      DateTime? Function(Shop)? at,
    }) {
      // Waktunya di ujung judul. Kalau tokonya beberapa, di tiap tokonya.
      final only = items.length == 1 ? at?.call(items.single) : null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminSectionTitle(
            title,
            note: only == null ? null : agoText(only, now),
          ),
          YbPagedGroup(
            key: ValueKey(title),
            flat: true,
            items: items,
            itemBuilder: (s) => _ShopBlock(
              shop: s,
              products: products[s.id] ?? const [],
              when: switch (items.length == 1 ? null : at?.call(s)) {
                final t? => agoText(t, now),
                null => null,
              },
              status: status(s),
            ),
          ),
        ],
      );
    }

    final fresh = shown
        .where((s) => s.status == ShopStatus.menungguTinjauan)
        .toList();
    final offered = shown
        .where((s) => s.status == ShopStatus.ditawari)
        .toList();
    final work = shown.where((s) => shopNeedsWork(s, now)).toList();
    final calm = shown.where((s) => !shopNeedsWork(s, now)).toList();

    Widget plan(Shop s) => _PlanLeft(shop: s, now: now);

    final sections = switch (_group) {
      AdminShopGroup.pengajuan => [
        if (fresh.isNotEmpty)
          section(
            'Pengajuan baru',
            fresh,
            at: (s) => s.createdAt,
            (s) => seen.containsKey(AdminSeen.chatted(s.id))
                ? const YbTag('Sudah dihubungi', pill: true)
                : const YbTag(
                    'Belum dihubungi',
                    tone: YbTagTone.error,
                    pill: true,
                  ),
          ),
        if (offered.isNotEmpty)
          section(
            'Menunggu dibayar',
            offered,
            (_) => const YbTag(
              'Penawaran terkirim',
              tone: YbTagTone.warning,
              pill: true,
            ),
          ),
      ],
      AdminShopGroup.aktif => [
        if (work.isNotEmpty) section('Perlu ditindak', work, plan),
        if (calm.isNotEmpty)
          section(work.isEmpty ? 'Semua toko' : 'Lainnya', calm, plan),
      ],
      AdminShopGroup.lainnya => [
        section('Tidak tampil', shown, (s) => _Hidden(s, appeals, now)),
      ],
    };

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Toko',
        back: false,
        flush: true,
        bottom: YbNightSegmented<AdminShopGroup>(
          options: [for (final g in AdminShopGroup.values) (g, label(g))],
          badges: badges,
          selected: _group,
          onChanged: (g) => setState(() => _group = g),
        ),
      ),
      body: loadFailed(async) && !async.hasValue
          ? YbOffline(
              title: 'Toko gagal dimuat',
              onRetry: () => ref.invalidate(allShopsProvider),
            )
          : async.hasValue && shown.isEmpty
          ? YbCourtEmpty(
              art: const AdminEmptyArt(AdminArt.shop),
              title: switch (_group) {
                AdminShopGroup.pengajuan => 'Belum ada pengajuan',
                AdminShopGroup.aktif => 'Belum ada toko aktif',
                AdminShopGroup.lainnya => 'Tidak ada toko lainnya',
              },
              message: switch (_group) {
                AdminShopGroup.pengajuan => 'Pengajuan toko muncul di sini.',
                AdminShopGroup.aktif =>
                  'Toko muncul di sini setelah membayar penawaranmu.',
                AdminShopGroup.lainnya =>
                  'Yang ditolak atau dinonaktifkan muncul di sini.',
              },
              children: [
                if (_group == AdminShopGroup.pengajuan) ...[
                  const SizedBox(height: 18),
                  Text(
                    'Chat pemiliknya, lalu kirim penawaran. Produk tampil '
                    'setelah toko membayar.',
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                ],
              ],
            )
          : ListView(
              padding: EdgeInsets.fromLTRB(20, 20, 20, ybScrollBottom(context)),
              children: [
                if (!async.hasValue)
                  const YbListSkeleton(itemHeight: 160)
                else
                  for (final (i, s) in sections.indexed) ...[
                    if (i > 0) const SizedBox(height: 24),
                    s,
                  ],
              ],
            ),
    );
  }
}

/// Satu toko: deretan produknya, namanya, lalu keadaannya.
class _ShopBlock extends StatelessWidget {
  const _ShopBlock({
    required this.shop,
    required this.products,
    required this.when,
    required this.status,
  });

  final Shop shop;
  final List<Product> products;
  final String? when;
  final Widget status;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: () => context.push('/admin/toko/${shop.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (products.isNotEmpty) ...[
              ExcludeSemantics(
                child: SizedBox(
                  height: 84,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      for (final p in products.take(4))
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: ProductImage(product: p, thumb: true),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      YbFitText(
                        shop.name,
                        style: YbText.display(size: 18),
                        minSize: 13,
                        maxLines: 2,
                      ),
                      Text(
                        [
                          shop.district.isEmpty ? shop.address : shop.district,
                          products.isEmpty
                              ? 'Belum ada produk'
                              : '${products.length} produk',
                          ?when,
                        ].join(' · '),
                        style: YbText.body(size: 13, color: YbColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: YbColors.control,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerLeft, child: status),
          ],
        ),
      ),
    ),
  );
}

/// Sisa paket sebagai bilah, lalu tanggal habisnya.
class _PlanLeft extends StatelessWidget {
  const _PlanLeft({required this.shop, required this.now});

  final Shop shop;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final until = shop.subscribedUntil;
    final active = shop.isSubscribed(now);
    final ending = shopEnding(shop, now);
    final color = active && !ending ? YbColors.success : YbColors.error;
    final left = active ? calendarDays(now, until!) / 30 : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Container(
            height: 7,
            width: double.infinity,
            color: YbColors.quiet,
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: active ? left.clamp(0.03, 1) : 0,
              child: ColoredBox(color: color, child: const SizedBox.expand()),
            ),
          ),
        ),
        const SizedBox(height: 6),
        YbStatusText(
          until == null
              ? 'Belum punya paket'
              : !active
              ? 'Paket habis sejak ${formatLongDate(until)}'
              : ending
              ? '${shopEndingText(shop, now)}, ${formatLongDate(until)}'
              : 'Aktif sampai ${formatLongDate(until)}',
          tone: active && !ending ? YbTagTone.success : YbTagTone.error,
          size: 12.5,
        ),
        if (shop.planRequest case final plan?) ...[
          const SizedBox(height: 8),
          YbTag(
            'Minta ganti ke ${plan.label}',
            tone: YbTagTone.warning,
            pill: true,
          ),
        ],
      ],
    );
  }
}

/// Kenapa tokonya tidak tampil ke pemain.
class _Hidden extends StatelessWidget {
  const _Hidden(this.shop, this.appeals, this.now);

  final Shop shop;
  final Set<String> appeals;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final (text, tone) = shop.hidden
        ? appeals.contains(shop.id)
              ? ('Minta ditinjau ulang', YbTagTone.warning)
              : ('Dinonaktifkan', YbTagTone.error)
        : shop.deleteAt != null
        ? (
            'Dihapus pemiliknya ${formatLongDate(shop.deleteAt!)}',
            YbTagTone.error,
          )
        : ('Ditolak', YbTagTone.neutral);
    return YbTag(text, tone: tone, pill: true);
  }
}
