import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/platform.dart' show ybOverlay;
import '../../../app/theme.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/mascot.dart' show MascotPose;
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/tab_back.dart' show YbFresh;
import '../../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../../location/state/location_providers.dart';
import '../../manage/pages/manage_widgets.dart'
    show BottomActionBar, YbGlassBottomLayout, openExternal, webUri;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../shop/data/stats_models.dart';
import '../../shop/state/stats_providers.dart';
import '../data/gear_models.dart';
import '../state/gear_providers.dart';
import 'gear_feed_page.dart'
    show ShopCover, gearPhotoShade, productRows, shopPlace;
import 'product_detail_page.dart'
    show MissingGear, OpenText, contactShop, gearLoadState;

/// Membuka lokasi toko di Google Maps: tautan dari toko kalau ada, kalau
/// tidak ada dicari dari alamatnya.
Future<void> openShopMap(BuildContext context, Shop shop) async {
  final link = shop.mapsUrl;
  final uri = link != null && link.isNotEmpty
      ? webUri(link)
      : Uri.https('www.google.com', '/maps/search/', {
          'api': '1',
          'query': '${shop.name}, ${shop.address}',
        });
  final ok = await openExternal(uri);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Google Maps tidak bisa dibuka di perangkat ini.'),
      ),
    );
  }
}

/// P13 Detail toko.
class ShopDetailPage extends ConsumerStatefulWidget {
  const ShopDetailPage({super.key, required this.shopId, this.heroTag});

  final String shopId;

  /// Penanda kartu toko yang ditekan (lihat [YbShared]).
  final String? heroTag;

  @override
  ConsumerState<ShopDetailPage> createState() => _ShopDetailPageState();
}

class _ShopDetailPageState extends ConsumerState<ShopDetailPage> {
  GearCategory? _category;

  static const _filterFrom = 8;

  @override
  void initState() {
    super.initState();
    ref.read(statsRecorderProvider).visit(widget.shopId);
  }

  @override
  Widget build(BuildContext context) {
    final shop = ref.watch(shopByIdProvider(widget.shopId)).value;
    if (shop == null) {
      return MissingGear(title: 'Toko', sources: [ref.watch(allShopsProvider)]);
    }
    final products = ref.watch(allProductsProvider);
    final productState = gearLoadState(ref, sources: [products]);
    final all = (products.value ?? const <Product>[])
        .where((p) => p.shopId == shop.id)
        .toList();
    final categories = GearCategory.values
        .where((c) => all.any((p) => p.category == c))
        .toList();
    final shown = all
        .where((p) => _category == null || p.category == _category)
        .toList();

    final top = MediaQuery.viewPaddingOf(context).top;
    return Scaffold(
      // Setelah sampulnya tergulir, bilah ringkas berisi nama toko dan tombol
      // kembali menggantikannya.
      body: YbFresh(
        on: _category,
        child: YbCollapsingTitle(
          title: shop.name,
          back: true,
          threshold: 180,
          child: YbGlassBottomLayout(
            bar: BottomActionBar(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => contactShop(
                      context,
                      shop,
                      'Halo ${shop.name}, saya lihat toko kamu di YukBadmin. Mau tanya soal perlengkapan badminton.',
                    ),
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 20,
                    ),
                    label: const YbFitLabel('Tanya stok via WhatsApp'),
                  ),
                ),
              ],
            ),
            // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
            body: Builder(
              builder: (context) => ListView(
                padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
                children: [
                  _Cover(
                    shop: shop,
                    place: shopPlace(shop, ref.watch(playerLocationProvider)),
                    tag: widget.heroTag,
                    top: top,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Hours(shop: shop),
                        if (shop.description.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            shop.description,
                            style: YbText.body(height: 1.45),
                          ),
                        ],
                        const SizedBox(height: 14),
                        _Address(
                          shop: shop,
                          onTap: () => openShopMap(context, shop),
                        ),
                        const SizedBox(height: 24),
                        YbSectionTitle(
                          productState == null && all.isNotEmpty
                              ? '${all.length} produk'
                              : 'Produk',
                          size: 20,
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                  // Toko yang barangnya sedikit tidak perlu disaring.
                  if (categories.length > 1 && all.length > _filterFrom) ...[
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        spacing: 8,
                        children: [
                          YbChoiceChip(
                            label: 'Semua',
                            selected: _category == null,
                            onTap: () => setState(() => _category = null),
                          ),
                          for (final c in categories)
                            YbChoiceChip(
                              label: c.label,
                              selected: _category == c,
                              onTap: () => setState(() => _category = c),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (productState == null && all.isNotEmpty)
                    ...productRows(shown, source: StatSource.toko)
                  else
                    productState ??
                        const YbCourtEmpty(
                          title: 'Belum ada produk',
                          message: 'Tanya langsung lewat WhatsApp.',
                          pose: MascotPose.jelasin,
                        ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sampul toko dengan nama dan tempatnya.
class _Cover extends StatelessWidget {
  const _Cover({
    required this.shop,
    required this.place,
    required this.top,
    this.tag,
  });

  final Shop shop;

  /// Kecamatan, kota, dan jaraknya ([shopPlace]).
  final String place;
  final double top;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    final back = Positioned(
      left: 16,
      top: top + 8,
      child: const YbBackButton(onPhoto: true),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ybOverlay(lightStatus: true, lightNav: YbColors.isDark),
      child: YbShared(
        tag: tag,
        picture: switch (shop.coverPath) {
          final cover? => ZoomablePhoto(
            paths: [cover],
            label: 'Perbesar sampul ${shop.name}',
            child: ShopCover(shop),
          ),
          null => ShopCover(shop),
        },
        shades: [gearPhotoShade(0.3)],
        above: Stack(children: [back]),
        over: Stack(
          children: [
            // Foto di belakangnya tetap bisa ditekan.
            IgnorePointer(
              child: Container(
                width: double.infinity,
                constraints: BoxConstraints(minHeight: 214 + top),
                alignment: Alignment.bottomLeft,
                padding: EdgeInsets.fromLTRB(20, top + 64, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        shop.name,
                        style: YbText.display(
                          size: 29,
                          color: YbColors.onNight,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      place,
                      style: YbText.body(size: 13, color: YbColors.onNight),
                    ),
                  ],
                ),
              ),
            ),
            back,
          ],
        ),
      ),
    );
  }
}

/// "Buka sampai 20.00" dan jam seminggunya. Toko lama tanpa jam per hari hanya
/// menampilkan teks jam bukanya.
class _Hours extends ConsumerWidget {
  const _Hours({required this.shop});

  final Shop shop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hours = shop.openingHours;
    if (hours == null) {
      return Text(
        shop.hours,
        style: YbText.body(size: 16, weight: FontWeight.w600),
      );
    }
    final status = hours.statusAt(ref.watch(nowProvider)());
    final week = hours.summary.split(', ').join('\n');
    final stacked = ybNarrow(context);
    final days = Text(
      week,
      textAlign: stacked ? TextAlign.start : TextAlign.end,
      style: YbText.label(),
    );
    return Semantics(
      container: true,
      label: '${status.text}. ${hours.summary}',
      excludeSemantics: true,
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [OpenText(status, big: true), days],
            )
          : Row(
              children: [
                Expanded(child: OpenText(status, big: true)),
                const SizedBox(width: 12),
                days,
              ],
            ),
    );
  }
}

/// Alamat lengkap yang membuka peta. Hasil UAT minta alamat toko lebih jelas,
/// jadi alamatnya yang jadi judul baris.
class _Address extends StatelessWidget {
  const _Address({required this.shop, required this.onTap});

  final Shop shop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: '${shop.address}. Buka di Google Maps',
    excludeSemantics: true,
    onTap: onTap,
    child: YbCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(Icons.place_outlined, size: 23, color: YbColors.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  shop.address,
                  style: YbText.body(size: 15, weight: FontWeight.w600),
                ),
                // Alamat yang dipilih dari peta sudah memuat kotanya.
                if (!shop.address.contains(shop.district)) ...[
                  const SizedBox(height: 2),
                  Text(shop.district, style: YbText.label()),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Icon(Icons.map_outlined, size: 22, color: YbColors.primary),
        ],
      ),
    ),
  );
}
