import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart' show ybMinTap;
import '../../../app/theme.dart';
import '../../../core/data/load_state.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/mascot.dart' show MascotPose;
import '../../../core/widgets/money.dart';
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/photo.dart' show PhotoCarousel, YbPhoto;
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../../auth/guest_gate.dart';
import '../../location/state/location_providers.dart';
import '../../manage/data/manage_models.dart' show displayWhatsapp;
import '../../manage/pages/manage_widgets.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../shop/data/stats_models.dart';
import '../../shop/pages/seen_once.dart';
import '../../shop/state/stats_providers.dart';
import '../data/gear_models.dart';
import '../data/product_variants.dart';
import '../state/gear_providers.dart';
import 'gear_feed_page.dart' show openProduct, openShop, shopPlace, stockWord;
import 'shop_detail_page.dart' show openShopMap;
import 'spec_scale.dart';

/// Keadaan memuat atau gagal untuk toko dan produk, dengan "Coba lagi". Null
/// kalau semua [sources] sudah ada datanya.
Widget? gearLoadState(
  WidgetRef ref, {
  required List<AsyncValue<Object?>> sources,
}) {
  if (sources.any(loadFailed)) {
    return YbOffline(onRetry: () => reloadGear(ref));
  }
  if (sources.any((s) => !s.hasValue)) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 48),
      child: Center(child: YbLoading()),
    );
  }
  return null;
}

/// Tampilan saat produk atau toko yang dibuka belum bisa ditampilkan: masih
/// memuat, gagal dimuat, atau (kalau [sources] sudah termuat) memang tidak ada.
class MissingGear extends ConsumerWidget {
  const MissingGear({super.key, required this.title, required this.sources});

  final String title;

  /// Data yang menentukan ada tidaknya produk atau toko ini.
  final List<AsyncValue<Object?>> sources;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: YbFormHeader(title: title),
          ),
          Expanded(
            child:
                gearLoadState(ref, sources: sources) ??
                YbCourtEmpty(
                  title: '$title tidak ditemukan',
                  message: 'Mungkin sudah dihapus tokonya.',
                  pose: MascotPose.jelasin,
                  actionLabel: 'Lihat perlengkapan lain',
                  onAction: () => context.go('/perlengkapan'),
                ),
          ),
        ],
      ),
    ),
  );
}

/// Kartu penjual di detail produk: logo, nama, tempat, lalu buka sampai jam
/// berapa dan petunjuk arahnya.
class ShopTile extends ConsumerWidget {
  const ShopTile({super.key, required this.shop});

  final Shop shop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Pemain langsung tahu toko sedang buka sebelum datang atau menghubungi.
    final status = shop.openingHours?.statusAt(ref.watch(nowProvider)());
    final place = shopPlace(shop, ref.watch(playerLocationProvider));
    return YbCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            container: true,
            label: '${shop.name}, $place. Lihat toko',
            excludeSemantics: true,
            onTap: () => openShop(context, shop.id),
            child: InkWell(
              onTap: () => openShop(context, shop.id),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    _ShopLogo(shop),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(shop.name, style: YbText.display(size: 17)),
                          const SizedBox(height: 2),
                          Text(place, style: YbText.label()),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right_rounded, color: YbColors.muted),
                  ],
                ),
              ),
            ),
          ),
          Divider(height: 1, color: YbColors.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
            child: OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              overflowSpacing: 0,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: status == null
                      ? Text(shop.hours, style: YbText.label())
                      : OpenText(status),
                ),
                TextButton.icon(
                  onPressed: () => openShopMap(context, shop),
                  style: TextButton.styleFrom(
                    foregroundColor: YbColors.primary,
                    minimumSize: Size(48, ybMinTap),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: YbText.body(size: 14, weight: FontWeight.w600),
                  ),
                  icon: const Icon(Icons.map_outlined, size: 19),
                  label: const Text('Lihat arah'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Buka sampai 20.00" atau "Tutup, buka besok 09.00". [big]: di halaman toko.
class OpenText extends StatelessWidget {
  const OpenText(this.status, {super.key, this.big = false});

  final OpenStatus status;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final color = status.isOpen ? YbColors.success : YbColors.muted;
    final after = status.after;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: status.word,
            style: big
                ? YbText.score(size: 34, color: color)
                : YbText.body(size: 14, weight: FontWeight.w600, color: color),
          ),
          if (after != null)
            TextSpan(
              text:
                  '${big ? ' ' : '  '}${after[0].toLowerCase()}'
                  '${after.substring(1)}',
              style: big
                  ? YbText.body(size: 15)
                  : YbText.body(size: 13, color: YbColors.muted),
            ),
        ],
      ),
    );
  }
}

/// Logo toko, atau inisialnya di kotak biru malam.
class _ShopLogo extends StatelessWidget {
  const _ShopLogo(this.shop);

  final Shop shop;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(13),
    child: SizedBox.square(
      dimension: 54,
      child: YbPhoto(
        path: shop.logoPath,
        thumb: true,
        fallback: ColoredBox(
          color: YbBrand.chipNight,
          child: Center(
            child: Text(
              shop.initials,
              textScaler: TextScaler.noScaling,
              style: YbText.score(size: 23, color: YbColors.accent),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Membuka WhatsApp toko, atau memberi tahu kalau gagal.
Future<void> contactShop(
  BuildContext context,
  Shop shop,
  String message,
) async {
  if (!await requireLogin(context, 'menghubungi toko')) return;
  final ok = await openWhatsApp(shop.whatsapp, message);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'WhatsApp tidak bisa dibuka. Hubungi ${shop.name} di ${displayWhatsapp(shop.whatsapp)}.',
        ),
      ),
    );
  }
}

/// P17 Detail produk. [source] adalah layar asal pemain, untuk Statistik
/// Pengunjung toko.
class ProductDetailPage extends ConsumerStatefulWidget {
  const ProductDetailPage({
    super.key,
    required this.productId,
    this.source = StatSource.perlengkapan,
    this.heroTag,
  });

  final String productId;
  final StatSource source;
  final String? heroTag;

  @override
  ConsumerState<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends ConsumerState<ProductDetailPage> {
  @override
  void initState() {
    super.initState();
    ref.read(statsRecorderProvider).tap(widget.productId, widget.source);
  }

  @override
  Widget build(BuildContext context) {
    final productId = widget.productId;
    final product = ref.watch(productByIdProvider(productId)).value;
    if (product == null) {
      return MissingGear(
        title: 'Produk',
        sources: [ref.watch(allShopsProvider), ref.watch(allProductsProvider)],
      );
    }
    final shop = ref.watch(shopByIdProvider(product.shopId)).value;
    // Produk toko lain yang boleh dilihat pemain, sebatas paket tokonya.
    final shown = ref.watch(productsProvider).value ?? const <Product>[];
    final colors = colorVariants(product, shown);
    final others = [
      for (final p in shown)
        if (p.shopId == product.shopId && p.id != product.id) p,
    ]..sort((a, b) => a.inStock == b.inStock ? 0 : (a.inStock ? -1 : 1));
    final spec = product.racket;

    final top = MediaQuery.viewPaddingOf(context).top;
    final height = (product.photoPaths.isEmpty ? 284.0 : 320.0) + top;
    return Scaffold(
      // Bilah judul kaca muncul setelah foto lewat; bar WhatsApp juga kaca.
      body: YbCollapsingTitle(
        title: product.name,
        back: true,
        threshold: 256,
        // Tombol kembali tetap di tempatnya selama foto tergulir, sampai bilah
        // judul menutupinya. Kalau ikut tergulir, tombolnya masuk ke area jam
        // dan tidak bisa ditekan.
        child: Stack(
          children: [
            Positioned.fill(
              child: YbGlassBottomLayout(
                body: Builder(
                  builder: (context) => ListView(
                    padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
                    children: [
                      SizedBox(
                        height: height,
                        // Beberapa foto digeser sendiri ke samping, tekan untuk
                        // layar penuh.
                        child: YbShared(
                          tag: widget.heroTag,
                          picture: ProductImage(product: product),
                          above: Stack(
                            children: [
                              _back(top),
                              if (product.photoPaths.length > 1)
                                PhotoCarousel.counter(
                                  0,
                                  product.photoPaths.length,
                                ),
                            ],
                          ),
                          child: PhotoCarousel(
                            paths: product.photoPaths,
                            semanticLabel: 'Foto ${product.name}',
                            fallback: Semantics(
                              label: 'Foto ${product.name}',
                              image: true,
                              child: ProductImage(product: product),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                        child: _Summary(product),
                      ),
                      if (spec != null || product.stringType != null)
                        _Section(
                          'Spesifikasi',
                          SpecCard([
                            if (spec != null) ...[
                              SpecLine(
                                label: 'Berat',
                                options: RacketWeight.scale,
                                chosen: spec.weight.index,
                              ),
                              SpecLine(
                                label: 'Titik berat',
                                options: RacketBalance.scale,
                                chosen: spec.balance.index,
                              ),
                              SpecLine(
                                label: 'Batang',
                                options: RacketFlex.scale,
                                chosen: spec.flex.index,
                              ),
                            ],
                            if (product.stringType case final type?)
                              SpecLine(
                                label: 'Jenis senar',
                                options: StringType.scale,
                                chosen: type.index,
                              ),
                          ]),
                        ),
                      if (product.shoeSizes.isNotEmpty)
                        _Section(
                          'Ukuran tersedia',
                          _Sizes(product.shoeSizes),
                          note: 'EU',
                        ),
                      if (colors.isNotEmpty)
                        _Section(
                          'Warna lain',
                          _Siblings([
                            for (final v in colors) (v.product, v.color),
                          ], width: 128),
                          note: 'Di toko yang sama',
                          wide: true,
                        )
                      else if (others.isNotEmpty)
                        _Section(
                          'Lainnya di toko ini',
                          _Siblings([
                            for (final p in others.take(8)) (p, p.name),
                          ], width: 150),
                          wide: true,
                        ),
                      if (shop != null)
                        _Section('Dijual oleh', ShopTile(shop: shop)),
                    ],
                  ),
                ),
                bar: shop == null
                    ? null
                    : BottomActionBar(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () {
                                ref
                                    .read(statsRecorderProvider)
                                    .contact(product.id, widget.source);
                                contactShop(
                                  context,
                                  shop,
                                  product.inStock
                                      ? 'Halo ${shop.name}, saya lihat ${product.name} di YukBadmin. Apakah masih tersedia?'
                                      : 'Halo ${shop.name}, saya lihat ${product.name} di YukBadmin sedang habis. Kira-kira kapan ada lagi?',
                                );
                              },
                              icon: const Icon(
                                Icons.chat_bubble_outline_rounded,
                                size: 20,
                              ),
                              label: YbFitLabel(
                                product.inStock
                                    ? 'Tanya stok via WhatsApp'
                                    : 'Tanya kapan ada lagi',
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            _back(top),
          ],
        ),
      ),
    );
  }

  static Widget _back(double top) => Positioned(
    left: 16,
    top: top + 8,
    child: const YbBackButton(onPhoto: true),
  );
}

/// Harga, ada tidaknya stok, nama, dan keterangannya.
class _Summary extends StatelessWidget {
  const _Summary(this.product);

  final Product product;

  @override
  Widget build(BuildContext context) {
    final tone = product.inStock ? YbColors.success : YbColors.warning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: YbBigMoney(product.price, size: 50),
              ),
            ),
            const SizedBox(width: 12),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    product.inStock
                        ? Icons.check_rounded
                        : Icons.schedule_rounded,
                    size: 18,
                    color: tone,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    stockWord(product),
                    style: YbText.body(
                      size: 14,
                      weight: FontWeight.w600,
                      color: tone,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Semantics(
          header: true,
          child: Text(product.name, style: YbText.display(size: 24)),
        ),
        if (product.description.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(product.description, style: YbText.body(height: 1.5)),
        ],
      ],
    );
  }
}

/// Bagian berjudul. [wide]: isinya digeser sampai tepi layar.
class _Section extends StatelessWidget {
  const _Section(this.title, this.child, {this.note, this.wide = false});

  final String title;
  final Widget child;
  final String? note;
  final bool wide;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(child: YbSectionTitle(title, size: 20)),
              if (note != null) ...[
                const SizedBox(width: 12),
                Text(note!, style: YbText.label()),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (wide)
          child
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: child,
          ),
      ],
    ),
  );
}

/// Ukuran sepatu yang ada, masing-masing di kotak gelap.
class _Sizes extends StatelessWidget {
  const _Sizes(this.sizes);

  final List<int> sizes;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        label: 'EU ${sizes.join(', ')}',
        excludeSemantics: true,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final size in sizes)
              Container(
                width: 58,
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: YbBrand.chipNight,
                  borderRadius: BorderRadius.circular(YbRadius.md),
                ),
                child: Text(
                  '$size',
                  textScaler: TextScaler.noScaling,
                  style: YbText.score(size: 26, color: YbColors.accent),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Text('Ukuran lain bisa ditanyakan ke toko.', style: YbText.label()),
    ],
  );
}

/// Deret produk lain di toko yang sama, digeser ke samping.
class _Siblings extends StatelessWidget {
  const _Siblings(this.items, {required this.width});

  /// Produk dan tulisannya.
  final List<(Product, String)> items;
  final double width;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [for (final (p, text) in items) _item(p, text)],
    ),
  );

  Widget _item(Product p, String text) => SeenOnce(
    productId: p.id,
    source: StatSource.toko,
    child: YbSharedSource(
      builder: (context, tag) {
        void open() =>
            openProduct(context, p.id, source: StatSource.toko, heroTag: tag);
        return Semantics(
          button: true,
          container: true,
          label: [
            p.name,
            formatRupiah(p.price),
            if (!p.inStock) stockWord(p),
          ].join(', '),
          excludeSemantics: true,
          onTap: open,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: open,
            child: SizedBox(
              width: width,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(YbRadius.md),
                    child: SizedBox(
                      width: width,
                      height: width * 0.78,
                      child: YbShared(
                        tag: tag,
                        radius: BorderRadius.circular(YbRadius.md),
                        picture: ProductImage(product: p, thumb: true),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: YbText.body(size: 14, weight: FontWeight.w600),
                  ),
                  Text(
                    p.inStock
                        ? formatRupiahShort(p.price).replaceFirst('Rp', '')
                        : stockWord(p),
                    style: YbText.score(
                      size: 20,
                      color: p.inStock ? null : YbColors.warning,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
