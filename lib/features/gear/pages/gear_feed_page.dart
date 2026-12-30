import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/fit_text.dart'
    show YbFitLabel, YbFitText, ybWithText;
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/tab_back.dart' show YbFresh, YbFreshRow;
import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../auth/guest_gate.dart';
import '../../location/data/player_location.dart';
import '../../location/pages/nearest_link.dart';
import '../../location/state/location_providers.dart';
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

/// "Sukolilo, Surabaya · 4,2 km". Jaraknya ada kalau lokasi pemain sudah diisi
/// dan tokonya punya titik di peta. [short]: kotanya saja, untuk kartu sempit.
String shopPlace(Shop shop, PlayerLocation? from, {bool short = false}) {
  final place = short ? shop.city : shop.district;
  final km = from?.kmTo(shop.latitude, shop.longitude);
  if (km == null) return place;
  // Spasi tak-putus: angkanya tidak terpisah dari satuannya saat turun baris.
  return '$place\u00A0· ${formatKm(km).replaceAll(' ', '\u00A0')}';
}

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
    this.shop,
    this.from,
    this.source = StatSource.perlengkapan,
  });

  final Product product;

  /// Null di halaman tokonya sendiri.
  final Shop? shop;

  /// Lokasi pemain, untuk jarak ke tokonya.
  final PlayerLocation? from;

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
                    if (shop case final shop?) ...[
                      const SizedBox(height: 4),
                      _CardLine(
                        Icons.storefront_outlined,
                        Text(
                          shop.name,
                          style: YbText.label(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(height: 2),
                      _CardLine(
                        Icons.place_outlined,
                        _PlaceText(shopPlace(shop, from, short: true)),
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

/// Keterangan kecil berikon di kartu produk.
class _CardLine extends StatelessWidget {
  const _CardLine(this.icon, this.text);

  final IconData icon;
  final Widget text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 14, color: YbColors.muted),
      const SizedBox(width: 4),
      Expanded(child: text),
    ],
  );
}

/// Kota dan jaraknya, turun baris per kata. Kata yang lebih lebar dari
/// kartunya mengecil, jadi "Probolinggo" tidak patah di huruf besar.
class _PlaceText extends StatelessWidget {
  const _PlaceText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    label: text,
    excludeSemantics: true,
    child: Wrap(
      spacing: ybWithText(context, 3),
      children: [
        for (final word in text.split(' '))
          YbFitLabel(word, style: YbText.label()),
      ],
    ),
  );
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
  Map<String, Shop> shops = const {},
  PlayerLocation? from,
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
                          shop: shops[products[j].shopId],
                          from: from,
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
    final shops = {
      for (final s in ref.watch(shopsProvider).value ?? const <Shop>[]) s.id: s,
    };
    final from = ref.watch(playerLocationProvider);
    final km = {
      for (final s in shops.values) s.id: ?from?.kmTo(s.latitude, s.longitude),
    };
    final q = _search.text.trim().toLowerCase();
    const gap = SizedBox(height: 16);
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
              ...products.when(
                loading: () => [
                  gap,
                  pad(const YbListSkeleton(itemHeight: 140)),
                ],
                error: (_, _) => [
                  gap,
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
                  bool matches(Product p) {
                    if (_category != null && p.category != _category) {
                      return false;
                    }
                    if (q.isEmpty) return true;
                    final shop = shops[p.shopId];
                    final words = [
                      p.name,
                      p.category.label,
                      ?shop?.name,
                      ?shop?.district,
                    ];
                    return words.join(' ').toLowerCase().contains(q);
                  }

                  double far(Product p) => km[p.shopId] ?? double.infinity;
                  // Yang ada stoknya dulu, lalu yang terdekat. Toko yang belum
                  // punya titik di peta menyusul.
                  final shown = all.where(matches).toList()
                    ..sort((a, b) {
                      if (a.inStock != b.inStock) return a.inStock ? -1 : 1;
                      final near = far(a).compareTo(far(b));
                      return near != 0 ? near : a.name.compareTo(b.name);
                    });
                  if (shown.isEmpty) {
                    return [
                      gap,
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
                  final onMap = shown.any(
                    (p) => shops[p.shopId]?.latitude != null,
                  );
                  return [
                    // Tautannya sudah punya jarak sendiri di atas dan bawah.
                    if (onMap) pad(_NearestFrom(from)) else gap,
                    ...productRows(shown, shops: shops, from: from),
                  ];
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tempat asal urutan produknya, atau ajakan mengisinya kalau belum ada.
class _NearestFrom extends StatelessWidget {
  const _NearestFrom(this.from);

  final PlayerLocation? from;

  @override
  Widget build(BuildContext context) => switch (from) {
    final from? => NearestLink(from),
    null => YbTextLink(
      icon: Icons.near_me_outlined,
      label: 'Urutkan dari yang terdekat',
      onPressed: () => context.push('/lokasi'),
    ),
  };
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
