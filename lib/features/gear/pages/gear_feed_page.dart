import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/fit_text.dart' show YbFitText;
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/tab_back.dart' show YbFresh, YbFreshRow;
import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../auth/guest_gate.dart';
import '../../shop/data/stats_models.dart';
import '../../shop/pages/seen_once.dart';
import '../data/gear_models.dart';
import '../state/gear_providers.dart';
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/photo.dart' show PhotoCounter;

/// Label stok. Jasa yang tidak tersedia ditulis "Penuh", bukan "Habis".
YbTag stockTag(bool inStock, {bool service = false}) => inStock
    ? const YbTag('Tersedia', tone: YbTagTone.success)
    : YbTag(service ? 'Penuh' : 'Habis', tone: YbTagTone.warning);

/// Membuka detail produk. Tamu diminta masuk dulu: daftar perlengkapan boleh
/// dilihat tanpa akun, isinya tidak.
Future<void> openProduct(
  BuildContext context,
  String productId, {
  StatSource source = StatSource.perlengkapan,
  String? heroTag,
}) async {
  final location = '/produk/$productId?dari=${source.name}';
  if (!await requireLogin(
    context,
    'melihat detail produk',
    destination: location,
  )) {
    return;
  }
  if (!context.mounted) return;
  unawaited(context.push(location, extra: heroTag));
}

/// Kartu produk untuk grid feed dan halaman toko.
class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.product,
    this.shopName,
    this.source = StatSource.perlengkapan,
  });

  final Product product;
  final String? shopName;

  /// Layar tempat kartu ini tampil, untuk Statistik Pengunjung toko.
  final StatSource source;

  @override
  Widget build(BuildContext context) {
    // Varian "label harga": kartu bertepi tegas tanpa bayangan, harga di
    // label stiker limau yang menempel miring di sudut foto.
    return SeenOnce(
      productId: product.id,
      source: source,
      child: YbSharedSource(
        builder: (context, heroTag) => YbCard(
          look: YbCardLook.edged,
          padding: EdgeInsets.zero,
          onTap: () => openProduct(
            context,
            product.id,
            source: source,
            heroTag: heroTag,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1.3,
                child: YbShared(
                  tag: heroTag,
                  radius: const BorderRadius.vertical(
                    top: Radius.circular(YbRadius.lg),
                  ),
                  picture: ProductImage(product: product),
                  over: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Yang tersedia tidak perlu ditandai: hampir semua begitu.
                      if (!product.inStock)
                        Positioned(
                          left: 10,
                          top: 10,
                          child: stockTag(
                            false,
                            service: product.category.isService,
                          ),
                        ),
                      // Tidak bergeser otomatis: cukup penanda ada foto lain.
                      if (product.photoPaths.length > 1)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: PhotoCounter(
                            index: 0,
                            count: product.photoPaths.length,
                          ),
                        ),
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 10,
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: _PriceTag(price: product.price),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      style: YbText.body(size: 14, weight: FontWeight.w700),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (shopName != null) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.storefront_outlined,
                            size: 14,
                            color: YbColors.muted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              shopName!,
                              style: YbText.label(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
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
      ),
    );
  }
}

/// Label harga bergaya stiker: limau, tepi dan bayangan padat, sedikit miring.
class _PriceTag extends StatelessWidget {
  const _PriceTag({required this.price});

  final int price;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.04,
      child: Container(
        margin: const EdgeInsets.only(right: 2, bottom: 2),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: YbDepth.pop(
          YbColors.accent,
          radius: YbRadius.sm,
          offset: const Offset(2, 2),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            formatRupiah(price),
            style: YbText.score(size: 17, color: YbColors.onAccent),
          ),
        ),
      ),
    );
  }
}

/// Produk dua kolom, satu baris per widget. Tingginya mengikuti isi, supaya
/// teks panjang tidak terpotong di layar kecil atau teks besar.
///
/// Taruh langsung di dalam ListView. Dengan begitu yang dibangun hanya baris
/// yang terlihat, bukan semua produk sekaligus.
List<Widget> productRows(
  List<Product> products, {
  Map<String, String>? shopNames,
  StatSource source = StatSource.perlengkapan,
}) => [
  for (var i = 0; i < products.length; i += 2)
    YbFreshRow(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = i; j < i + 2; j++) ...[
                if (j > i) const SizedBox(width: 10),
                Expanded(
                  child: j < products.length
                      ? ProductCard(
                          product: products[j],
                          shopName: shopNames?[products[j].shopId],
                          source: source,
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
];

/// P16 Perlengkapan (feed).
class GearFeedPage extends ConsumerStatefulWidget {
  const GearFeedPage({super.key});

  @override
  ConsumerState<GearFeedPage> createState() => _GearFeedPageState();
}

class _GearFeedPageState extends ConsumerState<GearFeedPage> {
  final _search = TextEditingController();
  GearCategory? _category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider);
    final shops = ref.watch(shopsProvider).value ?? const <Shop>[];
    final shopNames = {for (final s in shops) s.id: s.name};
    final q = _search.text.trim().toLowerCase();
    Widget pad(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: child,
    );

    return YbFresh(
      on: _category,
      child: YbCollapsingTitle(
        title: 'Perlengkapan',
        child: MediaQuery.removePadding(
          context: context,
          removeBottom: true,
          child: ListView(
            padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
            children: [
              YbSheetHeader(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: YbFitText(
                        'Perlengkapan',
                        style: YbText.hero(size: 32, color: YbColors.onNight),
                        minSize: 28,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      style: YbText.body(size: 15, color: YbColors.onAccent),
                      decoration: InputDecoration(
                        hintText: 'Cari raket, sepatu, senar',
                        hintStyle: YbText.body(color: YbPalette.light.muted),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: YbColors.onAccent,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(YbRadius.pill),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(YbRadius.pill),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    _AdvisorBanner(
                      key: TourKeys.gearAdvisor,
                      onTap: () => context.push('/saran'),
                    ),
                  ],
                ),
              ),
              // Kategori: chip berikon yang bisa digeser, satu baris saja.
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (final (i, (c, icon)) in <(GearCategory?, IconData)>[
                      (null, Icons.apps_rounded),
                      (GearCategory.raket, Icons.sports_tennis_rounded),
                      (GearCategory.sepatu, Icons.directions_run_rounded),
                      (GearCategory.senar, Icons.blur_circular_rounded),
                      (GearCategory.grip, Icons.back_hand_outlined),
                      (GearCategory.shuttlecock, Icons.sports_cricket_outlined),
                      (GearCategory.pakaian, Icons.checkroom_outlined),
                      (GearCategory.lainnya, Icons.category_outlined),
                      (GearCategory.jasa, Icons.handyman_outlined),
                    ].indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      YbChoiceChip(
                        label: c?.label ?? 'Semua',
                        icon: icon,
                        selected: _category == c,
                        onTap: () => setState(() => _category = c),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ...products.when(
                loading: () => [pad(const YbListSkeleton(itemHeight: 140))],
                error: (_, _) => [
                  pad(
                    YbEmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'Produk gagal dimuat',
                      message: 'Periksa koneksimu, lalu coba lagi.',
                      actionLabel: 'Coba lagi',
                      onAction: () => reloadGear(ref),
                    ),
                  ),
                ],
                data: (all) {
                  final shown =
                      all
                          .where(
                            (p) => _category == null || p.category == _category,
                          )
                          .where(
                            (p) =>
                                q.isEmpty ||
                                '${p.name} ${p.category.label} ${shopNames[p.shopId] ?? ''}'
                                    .toLowerCase()
                                    .contains(q),
                          )
                          .toList()
                        ..sort((a, b) {
                          if (a.inStock != b.inStock) return a.inStock ? -1 : 1;
                          return a.name.compareTo(b.name);
                        });
                  if (shown.isEmpty) {
                    return [
                      pad(
                        YbEmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'Produk tidak ditemukan',
                          message:
                              'Coba kata kunci lain atau pilih kategori Semua.',
                          actionLabel: 'Hapus pencarian',
                          onAction: () => setState(() {
                            _search.clear();
                            _category = null;
                          }),
                        ),
                      ),
                    ];
                  }
                  return productRows(shown, shopNames: shopNames);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pintasan saran perlengkapan: satu baris berikon di kepala halaman.
class _AdvisorBanner extends StatelessWidget {
  const _AdvisorBanner({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Kartu stiker seperti promo: isi limau, tepi dan bayangan tegas,
    // ilustrasi raket di kanan.
    final ink = YbColors.onAccent;
    return Semantics(
      button: true,
      child: Container(
        margin: const EdgeInsets.only(right: 3, bottom: 5),
        decoration: YbDepth.pop(YbColors.accent),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Positioned(
                  right: -2,
                  top: 4,
                  bottom: -18,
                  width: 76,
                  child: YbRacketArt(color: ink),
                ),
                Padding(
                  // Ringkas supaya produk tetap terlihat tanpa menggulir.
                  padding: const EdgeInsets.fromLTRB(16, 12, 86, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bingung pilih raket atau sepatu?',
                        style: YbText.display(size: 16, color: ink),
                      ),
                      const SizedBox(height: 2),
                      // Spasi tak-putus supaya panah tidak turun sendirian.
                      Text(
                        'Lihat saran dan alasannya\u00A0→',
                        style: YbText.body(
                          size: 13,
                          weight: FontWeight.w500,
                          color: ink.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
