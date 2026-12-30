import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/load_state.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/shared.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart'
    show YbCollapsingTitle, YbNightHeader, YbNightLayout;
import '../../../core/widgets/yb_widgets.dart';
import '../../location/state/location_providers.dart';
import '../../manage/data/manage_models.dart' show displayWhatsapp;
import '../../manage/pages/manage_widgets.dart';
import '../../shop/data/stats_models.dart';
import '../../shop/state/stats_providers.dart';
import '../data/gear_models.dart';
import '../state/gear_providers.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/photo.dart' show PhotoCarousel;
import '../../auth/guest_gate.dart';
import 'gear_feed_page.dart' show shopPlace;

/// Keadaan memuat atau gagal untuk toko dan produk, dengan "Coba lagi". Null
/// kalau semua [sources] sudah ada datanya.
Widget? gearLoadState(
  WidgetRef ref, {
  required String title,
  required List<AsyncValue<Object?>> sources,
}) {
  if (sources.any(loadFailed)) {
    return YbEmptyState(
      icon: Icons.cloud_off_outlined,
      title: '$title gagal dimuat',
      message: 'Periksa koneksimu, lalu coba lagi.',
      actionLabel: 'Coba lagi',
      onAction: () => reloadGear(ref),
    );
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
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(title: title),
        body: Builder(
          builder: (context) => ListView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
            children: [
              gearLoadState(ref, title: title, sources: sources) ??
                  YbEmptyState(
                    look: YbCardLook.edged,
                    icon: Icons.search_off_rounded,
                    title: '$title tidak ditemukan',
                    message: 'Mungkin sudah dihapus tokonya.',
                    actionLabel: 'Lihat perlengkapan lain',
                    onAction: () => context.go('/perlengkapan'),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu toko yang bisa ditekan, dipakai di detail produk dan hasil saran.
class ShopTile extends ConsumerWidget {
  const ShopTile({super.key, required this.shop});

  final Shop shop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Pemain langsung tahu toko sedang buka sebelum datang atau menghubungi.
    final status = shop.openingHours?.statusAt(ref.watch(nowProvider)());
    final place = shopPlace(shop, ref.watch(playerLocationProvider));
    return YbGroup(
      children: [
        YbSharedSource(
          builder: (context, tag) => YbListRow(
            leading: YbShared.custom(
              tag: tag,
              child: YbAvatar(
                shop.initials,
                size: 40,
                photoPath: shop.logoPath,
              ),
            ),
            title: shop.name,
            // Alamat lengkapnya ada di halaman tokonya.
            subtitle: status == null ? place : '${status.text}\n$place',
            subtitleMaxLines: null,
            onTap: () => context.push('/toko/${shop.id}', extra: tag),
          ),
        ),
      ],
    );
  }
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
    final spec = product.racket;

    final top = MediaQuery.viewPaddingOf(context).top;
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
                    padding: EdgeInsets.only(
                      bottom: ybScrollBottom(context, 0),
                    ),
                    children: [
                      SizedBox(
                        height: 300 + top,
                        child: Stack(
                          children: [
                            // Beberapa foto: digeser sendiri ke samping, penanda "2/5",
                            // tekan untuk layar penuh.
                            Positioned.fill(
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
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: _StockPill(
                                inStock: product.inStock,
                                service: product.category.isService,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Semantics(
                              header: true,
                              child: Text(
                                product.name,
                                style: YbText.display(size: 28),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              formatRupiah(product.price),
                              style: YbText.display(
                                size: 26,
                                color: YbColors.primary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              product.description,
                              style: YbText.body(height: 1.5),
                            ),
                            if (spec != null ||
                                product.shoeSizes.isNotEmpty ||
                                product.stringType != null) ...[
                              const SizedBox(height: 24),
                              YbSectionTitle('Spesifikasi'),
                              const SizedBox(height: 10),
                              YbCard(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 4,
                                ),
                                child: Column(
                                  children: [
                                    if (spec != null) ...[
                                      _SpecRow(
                                        'Berat',
                                        '${spec.weight.label} (${spec.weight.grams})',
                                      ),
                                      _SpecRow(
                                        'Titik berat',
                                        spec.balance.label,
                                      ),
                                      _SpecRow(
                                        'Batang',
                                        spec.flex.label,
                                        last: true,
                                      ),
                                    ],
                                    if (product.shoeSizes.isNotEmpty)
                                      _SpecRow(
                                        'Ukuran tersedia',
                                        'EU ${product.shoeSizes.join(', ')}',
                                        last: true,
                                      ),
                                    if (product.stringType != null)
                                      _SpecRow(
                                        'Jenis senar',
                                        product.stringType!.label,
                                        last: true,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                            if (shop != null) ...[
                              const SizedBox(height: 24),
                              YbSectionTitle('Dijual oleh'),
                              const SizedBox(height: 10),
                              ShopTile(shop: shop),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    size: 16,
                                    color: YbColors.muted,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Beli dan cek stok lewat WhatsApp toko.',
                                      style: YbText.body(
                                        size: 13,
                                        color: YbColors.muted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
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

  static Widget _back(double top) =>
      Positioned(left: 16, top: top + 8, child: const YbBackButton());
}

class _SpecRow extends StatelessWidget {
  const _SpecRow(this.label, this.value, {this.last = false});

  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final stacked = ybStacked(context);
    final name = Text(label, style: YbText.body(color: YbColors.muted));
    final content = Text(
      value,
      textAlign: stacked ? TextAlign.start : TextAlign.end,
      style: YbText.body(weight: FontWeight.w700),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: YbColors.line)),
      ),
      child: stacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [name, content],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                name,
                const SizedBox(width: 16),
                Expanded(child: content),
              ],
            ),
    );
  }
}

/// Label stok. Disebut "menurut toko" karena stok diisi toko sendiri dan
/// bisa terlambat diperbarui.
class _StockPill extends StatelessWidget {
  const _StockPill({required this.inStock, this.service = false});

  final bool inStock;
  final bool service;

  @override
  Widget build(BuildContext context) {
    final fg = inStock ? YbColors.success : YbColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: inStock ? YbColors.successSoft : YbColors.warningSoft,
        borderRadius: BorderRadius.circular(YbRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              inStock
                  ? 'Tersedia'
                  : service
                  ? 'Penuh'
                  : 'Habis',
              style: YbText.body(size: 13, weight: FontWeight.w600, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}
