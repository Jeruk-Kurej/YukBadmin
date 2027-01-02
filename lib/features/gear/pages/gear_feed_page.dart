import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/fit_text.dart'
    show YbFitLabel, YbFitText, ybFitSize, ybNarrow, ybWordWidth;
import '../../../core/widgets/mascot.dart' show MascotPose;
import '../../../core/widgets/night_search.dart';
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/photo.dart' show YbPhoto;
import '../../../core/widgets/racket_paint.dart';
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/tab_back.dart' show YbFresh, YbFreshRow;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../auth/guest_gate.dart';
import '../../content/data/content_models.dart'
    show Article, ArticleKind, gearArticleTopics;
import '../../content/state/content_providers.dart';
import '../../content/widgets/fact_card.dart';
import '../../location/data/player_location.dart';
import '../../location/state/location_providers.dart';
import '../../shop/data/stats_models.dart';
import '../../shop/pages/seen_once.dart';
import '../data/gear_models.dart';
import '../state/gear_providers.dart';
import 'product_art.dart';

/// Tulisan stok. Jasa yang tidak tersedia ditulis "Penuh", bukan "Habis".
String stockWord(Product p) => p.inStock
    ? 'Tersedia'
    : p.category.isService
    ? 'Penuh'
    : 'Habis';

/// "Sukolilo, Surabaya · 4,2 km". Jaraknya ada kalau lokasi pemain sudah diisi
/// dan tokonya punya titik di peta. [short]: kotanya saja, untuk kartu sempit.
String shopPlace(Shop shop, PlayerLocation? from, {bool short = false}) {
  final place = short ? shop.city : shop.district;
  final km = shopDistance(shop, from);
  // Spasi tak-putus: angkanya tidak terpisah dari satuannya saat turun baris.
  return km == null ? place : '$place\u00A0· $km';
}

/// "4,2 km", atau null kalau jaraknya tidak diketahui.
String? shopDistance(Shop shop, PlayerLocation? from) {
  final km = from?.kmTo(shop.latitude, shop.longitude);
  return km == null ? null : formatKm(km).replaceAll(' ', '\u00A0');
}

/// Membuka detail produk. Tamu diminta masuk dulu: daftar perlengkapan boleh
/// dilihat tanpa akun, isinya tidak.
Future<void> openProduct(
  BuildContext context,
  String productId, {
  StatSource source = StatSource.perlengkapan,
  String? heroTag,
}) => _open(
  context,
  '/produk/$productId?dari=${source.name}',
  'melihat detail produk',
  heroTag,
);

/// Membuka halaman toko, dengan syarat yang sama.
Future<void> openShop(BuildContext context, String shopId, {String? heroTag}) =>
    _open(context, '/toko/$shopId', 'melihat toko', heroTag);

Future<void> _open(
  BuildContext context,
  String location,
  String reason,
  String? heroTag,
) async {
  if (!await requireLogin(context, reason, destination: location)) return;
  if (!context.mounted) return;
  unawaited(context.push(location, extra: heroTag));
}

/// Gradasi biru malam di bagian bawah foto, tempat tulisannya.
BoxDecoration gearPhotoShade([double from = 0.45]) => BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: [from, 1],
    colors: [
      YbPalette.light.night.withValues(alpha: 0),
      YbPalette.light.night.withValues(alpha: 0.94),
    ],
  ),
);

/// Produk di Perlengkapan dan halaman toko: fotonya, lalu harga, nama, dan
/// tokonya tanpa kotak. [big]: foto selebar layar dengan tulisan di atasnya.
class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.product,
    this.shop,
    this.source = StatSource.perlengkapan,
    this.big = false,
  });

  final Product product;

  /// Null di halaman tokonya sendiri; stoknya yang ditulis.
  final Shop? shop;

  /// Layar tempat kartu ini tampil, untuk Statistik Pengunjung toko.
  final StatSource source;
  final bool big;

  @override
  Widget build(BuildContext context) => SeenOnce(
    productId: product.id,
    source: source,
    child: YbSharedSource(
      builder: (context, heroTag) {
        void open() =>
            openProduct(context, product.id, source: source, heroTag: heroTag);
        return Semantics(
          button: true,
          container: true,
          label: [
            product.name,
            formatRupiah(product.price),
            ?shop?.name,
            if (shop == null || !product.inStock) stockWord(product),
          ].join(', '),
          excludeSemantics: true,
          onTap: open,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: open,
            child: big ? _wide(context, heroTag) : _small(context, heroTag),
          ),
        );
      },
    ),
  );

  Widget _stock() => Positioned(
    left: 10,
    top: 10,
    child: YbTag(stockWord(product), tone: YbTagTone.warning),
  );

  Widget _small(BuildContext context, String tag) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AspectRatio(
        aspectRatio: shop == null ? 1.12 : 1,
        child: _Rounded(
          radius: YbRadius.md,
          child: YbShared(
            tag: tag,
            radius: BorderRadius.circular(YbRadius.md),
            picture: ProductImage(product: product),
            over: Stack(
              fit: StackFit.expand,
              // Yang tersedia tidak perlu ditandai: hampir semua begitu.
              children: [if (shop != null && !product.inStock) _stock()],
            ),
          ),
        ),
      ),
      const SizedBox(height: 9),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(formatRupiah(product.price), style: YbText.score(size: 26)),
      ),
      const SizedBox(height: 2),
      Text(
        product.name,
        style: YbText.body(size: 14, weight: FontWeight.w600, height: 1.3),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      const SizedBox(height: 2),
      Text(
        shop?.name ?? stockWord(product),
        style: YbText.body(
          size: 12.5,
          color: shop == null && !product.inStock
              ? YbColors.warning
              : YbColors.muted,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    ],
  );

  Widget _wide(BuildContext context, String tag) {
    final price = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        formatRupiah(product.price),
        style: YbText.score(size: 31, color: YbColors.onNight),
      ),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          product.name,
          style: YbText.display(size: 19, color: YbColors.onNight),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        if (shop case final shop?) ...[
          const SizedBox(height: 2),
          Text(
            shop.name,
            style: YbText.body(size: 13, color: YbColors.onNight),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
    final narrow = ybNarrow(context);
    return SizedBox(
      height: 262,
      child: _Rounded(
        radius: 14,
        child: YbShared(
          tag: tag,
          radius: BorderRadius.circular(14),
          picture: ProductImage(product: product),
          // Tulisannya lebih tinggi di layar sempit, jadi gelapnya mulai lebih
          // atas. Gambar bawaan pun terang, beda dengan foto.
          shades: [
            gearPhotoShade(narrow || product.photoPaths.isEmpty ? 0.2 : 0.45),
          ],
          over: Stack(
            fit: StackFit.expand,
            children: [
              if (!product.inStock) _stock(),
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
                child: narrow
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [text, price],
                      )
                    : Row(
                        children: [
                          Expanded(child: text),
                          const SizedBox(width: 12),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.sizeOf(context).width * 0.42,
                            ),
                            child: price,
                          ),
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

/// Sudut bulat untuk foto.
class _Rounded extends StatelessWidget {
  const _Rounded({required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ClipRRect(borderRadius: BorderRadius.circular(radius), child: child);
}

/// Sampul toko, atau raket di ruang gelap kalau tokonya belum punya foto.
class ShopCover extends StatelessWidget {
  const ShopCover(this.shop, {super.key});

  final Shop shop;

  @override
  Widget build(BuildContext context) => YbPhoto(
    path: shop.coverPath,
    fallback: const ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: YbRacketPainter(color: Color(0xFF2F6DB5)),
          child: SizedBox.expand(),
        ),
      ),
    ),
  );
}

/// Kartu toko berfoto selebar layar.
class ShopPhotoCard extends StatelessWidget {
  const ShopPhotoCard({super.key, required this.shop, this.from});

  final Shop shop;
  final PlayerLocation? from;

  @override
  Widget build(BuildContext context) => YbSharedSource(
    builder: (context, tag) {
      void open() => openShop(context, shop.id, heroTag: tag);
      final place = shopPlace(shop, from);
      return Semantics(
        button: true,
        container: true,
        label: '${shop.name}, $place. Lihat toko',
        excludeSemantics: true,
        onTap: open,
        child: GestureDetector(
          onTap: open,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 190),
            child: _Rounded(
              radius: 14,
              child: YbShared(
                tag: tag,
                radius: BorderRadius.circular(14),
                picture: ShopCover(shop),
                shades: [gearPhotoShade(0.25)],
                over: Container(
                  constraints: const BoxConstraints(minHeight: 190),
                  alignment: Alignment.bottomLeft,
                  padding: const EdgeInsets.fromLTRB(16, 72, 16, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              shop.name,
                              style: YbText.display(
                                size: 22,
                                color: YbColors.onNight,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              place,
                              style: YbText.body(
                                size: 13,
                                color: YbColors.onNight,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Lihat toko',
                        style: YbText.body(
                          size: 13,
                          weight: FontWeight.w600,
                          color: YbColors.onNight,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Produk dua kolom, satu baris per widget. Tingginya mengikuti isi, supaya
/// teks panjang tidak terpotong di layar kecil atau teks besar.
///
/// Taruh langsung di dalam ListView. Dengan begitu yang dibangun hanya baris
/// yang terlihat, bukan semua produk sekaligus.
List<Widget> productRows(
  List<Product> products, {
  Map<String, Shop> shops = const {},
  StatSource source = StatSource.perlengkapan,
}) => [
  for (var i = 0; i < products.length; i += 2)
    YbFreshRow(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = i; j < i + 2; j++) ...[
              if (j > i) const SizedBox(width: 14),
              Expanded(
                child: j < products.length
                    ? ProductCard(
                        product: products[j],
                        shop: shops[products[j].shopId],
                        source: source,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      ),
    ),
];

/// Sekelompok barang di halaman awal, dibuka lengkap lewat "Lihat semua".
typedef _Shelf = ({String title, Set<GearCategory> kinds});

const _Shelf _shoes = (title: 'Sepatu', kinds: {GearCategory.sepatu});
const _Shelf _rackets = (title: 'Raket', kinds: {GearCategory.raket});
const _Shelf _strings = (
  title: 'Senar dan jasa',
  kinds: {GearCategory.senar, GearCategory.jasa},
);
const _Shelf _others = (
  title: 'Grip dan lainnya',
  kinds: {
    GearCategory.grip,
    GearCategory.shuttlecock,
    GearCategory.pakaian,
    GearCategory.lainnya,
  },
);

/// Tanpa kategori: yang tampil tokonya.
const _Shelf _shops = (title: 'Toko', kinds: {});

/// P16 Perlengkapan. Awalnya ringkasan per kelompok; memilih kategori, "Lihat
/// semua", atau mencari menampilkan daftarnya saja.
class GearFeedPage extends ConsumerStatefulWidget {
  const GearFeedPage({super.key});

  @override
  ConsumerState<GearFeedPage> createState() => _GearFeedPageState();
}

class _GearFeedPageState extends ConsumerState<GearFeedPage> {
  final _search = TextEditingController();
  _Shelf? _open;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// [inside]: konteks di dalam daftarnya, supaya daftar baru mulai dari atas.
  void _show(BuildContext inside, _Shelf? shelf) {
    final position = Scrollable.maybeOf(inside, axis: Axis.vertical)?.position;
    if (position != null && position.pixels > 0) position.jumpTo(0);
    setState(() => _open = shelf);
  }

  static Widget _pad(Widget child, {double top = 0, double bottom = 0}) =>
      Padding(padding: EdgeInsets.fromLTRB(20, top, 20, bottom), child: child);

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productsProvider);
    final shopList = ref.watch(shopsProvider).value ?? const <Shop>[];
    final shops = {for (final s in shopList) s.id: s};
    final from = ref.watch(playerLocationProvider);
    final km = {
      for (final s in shopList) s.id: ?from?.kmTo(s.latitude, s.longitude),
    };
    double far(String shopId) => km[shopId] ?? double.infinity;

    // Yang ada stoknya dulu, lalu yang terdekat. Toko yang belum punya titik
    // di peta menyusul.
    final all = [...?products.value]
      ..sort((a, b) {
        if (a.inStock != b.inStock) return a.inStock ? -1 : 1;
        final near = far(a.shopId).compareTo(far(b.shopId));
        return near != 0 ? near : a.name.compareTo(b.name);
      });
    final sortedShops = [...shopList]
      ..sort((a, b) {
        final near = far(a.id).compareTo(far(b.id));
        return near != 0 ? near : a.name.compareTo(b.name);
      });
    final searching = _search.text.trim().isNotEmpty;

    return YbFresh(
      on: _open,
      child: YbCollapsingTitle(
        title: 'Perlengkapan',
        child: MediaQuery.removePadding(
          context: context,
          removeBottom: true,
          child: ListView(
            padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
            children: [
              YbSheetHeader(
                padding: const EdgeInsets.fromLTRB(
                  0,
                  YbSheetHeader.topGap,
                  0,
                  20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _pad(_Title(from: from)),
                    _pad(
                      YbNightSearch(
                        controller: _search,
                        hint: 'Cari raket, sepatu, senar',
                        onChanged: (_) => setState(() {}),
                      ),
                      top: 8,
                      bottom: 18,
                    ),
                    Builder(
                      builder: (context) => _Categories(
                        products: products.hasValue ? all : null,
                        selected: _open?.kinds ?? const {},
                        onTap: (c) => _show(
                          context,
                          _open?.kinds.length == 1 && _open!.kinds.contains(c)
                              ? null
                              : (title: c.label, kinds: {c}),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!searching && _open == null)
                _AdvisorBand(
                  key: TourKeys.gearAdvisor,
                  onTap: () => context.push('/saran'),
                ),
              ...products.when(
                loading: () => [
                  _pad(const YbListSkeleton(itemHeight: 220), top: 24),
                ],
                error: (_, _) => [YbOffline(onRetry: () => reloadGear(ref))],
                data: (_) => searching || _open != null
                    ? _listed(all, sortedShops, shops, from)
                    : _shelves(all, sortedShops, shops, from),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Hasil pencarian, satu kategori, atau semua toko.
  List<Widget> _listed(
    List<Product> all,
    List<Shop> sortedShops,
    Map<String, Shop> shops,
    PlayerLocation? from,
  ) {
    final q = _search.text.trim().toLowerCase();
    final open = _open;
    if (q.isEmpty && open == _shops) {
      return [
        _heading(_shopTitle(from), action: 'Lihat semua barang', shelf: null),
        for (final s in sortedShops)
          YbFreshRow(
            child: _pad(ShopPhotoCard(shop: s, from: from), bottom: 14),
          ),
      ];
    }
    final shown = all.where((p) {
      if (open != null &&
          open.kinds.isNotEmpty &&
          !open.kinds.contains(p.category)) {
        return false;
      }
      if (q.isEmpty) return true;
      final shop = shops[p.shopId];
      return [
        p.name,
        p.category.label,
        ?shop?.name,
        ?shop?.district,
      ].join(' ').toLowerCase().contains(q);
    }).toList();
    if (shown.isEmpty) {
      return [
        YbCourtEmpty(
          title: 'Barang tidak ditemukan',
          message: 'Coba kata lain atau lihat semua barang.',
          pose: MascotPose.jelasin,
          actionLabel: 'Hapus pencarian',
          onAction: () => setState(() {
            _search.clear();
            _open = null;
          }),
        ),
      ];
    }
    return [
      _heading(
        q.isEmpty ? open!.title : '${shown.length} barang',
        action: open == null ? null : 'Lihat semua barang',
        shelf: null,
      ),
      ...productRows(shown, shops: shops),
    ];
  }

  List<Widget> _shelves(
    List<Product> all,
    List<Shop> sortedShops,
    Map<String, Shop> shops,
    PlayerLocation? from,
  ) {
    if (all.isEmpty) {
      return const [
        YbCourtEmpty(
          title: 'Belum ada barang',
          message: 'Barang dari toko akan muncul di sini.',
          pose: MascotPose.jelasin,
        ),
      ];
    }
    List<Product> of(_Shelf shelf) =>
        all.where((p) => shelf.kinds.contains(p.category)).toList();

    // Foto besar untuk yang pertama, dua berikutnya di bawahnya.
    List<Widget> featured(_Shelf shelf) {
      final list = of(shelf);
      if (list.isEmpty) return const [];
      return [
        _heading(shelf.title, shelf: shelf),
        _pad(
          ProductCard(
            product: list.first,
            shop: shops[list.first.shopId],
            big: true,
          ),
          bottom: 18,
        ),
        ...productRows(list.skip(1).take(2).toList(), shops: shops),
      ];
    }

    // Dua barang, sebisanya dari kategori yang berbeda.
    List<Widget> mixed(_Shelf shelf) {
      final list = of(shelf);
      if (list.isEmpty) return const [];
      final seen = <GearCategory>{};
      final firsts = list.where((p) => seen.add(p.category)).toList();
      final rest = list.where((p) => !firsts.contains(p));
      return [
        _heading(shelf.title, shelf: shelf),
        ...productRows([...firsts, ...rest].take(2).toList(), shops: shops),
      ];
    }

    final fact = ref
        .watch(visibleArticlesProvider(ArticleKind.edukasi))
        .value
        ?.where((a) => gearArticleTopics.contains(a.topic))
        .firstOrNull;
    return [
      ...featured(_shoes),
      ...featured(_rackets),
      if (sortedShops.isNotEmpty) ...[
        _heading(_shopTitle(from), shelf: _shops),
        _pad(ShopPhotoCard(shop: sortedShops.first, from: from), bottom: 6),
      ],
      ...mixed(_strings),
      ...mixed(_others),
      if (fact != null) _Fact(fact),
    ];
  }

  static String _shopTitle(PlayerLocation? from) =>
      from == null ? 'Toko' : 'Toko terdekat';

  Widget _heading(
    String title, {
    required _Shelf? shelf,
    String? action = 'Lihat semua',
  }) => _pad(
    Builder(
      builder: (context) => YbSectionTitle(
        title,
        size: 21,
        action: action,
        onAction: () => _show(context, shelf),
      ),
    ),
    top: 12,
    bottom: action == null ? 12 : 0,
  );
}

/// Judul halaman dan tempat asal urutan barangnya.
class _Title extends StatelessWidget {
  const _Title({required this.from});

  final PlayerLocation? from;

  @override
  Widget build(BuildContext context) {
    final from = this.from;
    // Titik tanpa alamat tidak punya nama yang enak dibaca.
    final name = from == null
        ? 'Isi lokasi'
        : from.area.isEmpty
        ? 'Lokasimu'
        : from.name;
    final wide = MediaQuery.sizeOf(context).width;
    final title = Semantics(
      header: true,
      child: YbFitText(
        'Perlengkapan',
        style: YbText.hero(size: 30, color: YbColors.onNight),
        minSize: 22,
      ),
    );
    final style = YbText.body(
      size: 13,
      weight: FontWeight.w600,
      color: YbColors.accent,
    );
    final place = Semantics(
      button: true,
      label: from == null
          ? 'Isi lokasi, supaya urut dari yang terdekat'
          : 'Terdekat dari $name. Ganti lokasi',
      excludeSemantics: true,
      onTap: () => context.push('/lokasi'),
      child: TextButton(
        onPressed: () => context.push('/lokasi'),
        style: TextButton.styleFrom(
          foregroundColor: YbColors.accent,
          padding: const EdgeInsets.symmetric(vertical: 4),
          minimumSize: const Size(48, 48),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.place_outlined, size: 18),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                name,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ],
        ),
      ),
    );
    // Nama tempat yang panjang di bawah judul, tidak terjepit di sampingnya.
    final room = (wide - 52) * 0.38 - 21;
    if (ybWordWidth(context, [name.replaceAll(' ', '\u00A0')], style) > room) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [title, place],
      );
    }
    return Row(
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: (wide - 52) * 0.62),
          child: title,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(alignment: Alignment.centerRight, child: place),
        ),
      ],
    );
  }
}

/// Kategori berfoto, satu baris yang digeser. Hanya yang ada barangnya.
class _Categories extends StatelessWidget {
  const _Categories({
    required this.products,
    required this.selected,
    required this.onTap,
  });

  /// Null selama belum termuat.
  final List<Product>? products;
  final Set<GearCategory> selected;
  final ValueChanged<GearCategory> onTap;

  static const _order = [
    GearCategory.sepatu,
    GearCategory.raket,
    GearCategory.senar,
    GearCategory.grip,
    GearCategory.jasa,
    GearCategory.shuttlecock,
    GearCategory.pakaian,
    GearCategory.lainnya,
  ];

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      spacing: 12,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final c in _order)
          if (products == null || products!.any((p) => p.category == c))
            _CategoryTile(
              category: c,
              // Foto barang pertamanya yang punya foto.
              sample: products
                  ?.where((p) => p.category == c && p.photoPaths.isNotEmpty)
                  .firstOrNull,
              selected: selected.contains(c),
              onTap: () => onTap(c),
            ),
      ],
    ),
  );
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.sample,
    required this.selected,
    required this.onTap,
  });

  final GearCategory category;
  final Product? sample;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: category.label,
    excludeSemantics: true,
    onTap: onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 80,
        child: Column(
          children: [
            Container(
              width: 80,
              height: 80,
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: selected
                    ? Border.all(color: YbColors.accent, width: 3)
                    : null,
              ),
              child: _Rounded(
                radius: 14,
                child: switch (sample) {
                  final p? => ProductImage(product: p, thumb: true),
                  null => ProductArt(category: category, seed: 1),
                },
              ),
            ),
            const SizedBox(height: 7),
            YbFitLabel(
              category.label,
              style: YbText.body(
                size: 13,
                weight: FontWeight.w600,
                color: selected ? YbColors.accent : YbColors.onNight,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Ajakan memakai Saran perlengkapan: pita limau selebar layar.
class _AdvisorBand extends StatelessWidget {
  const _AdvisorBand({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Raket apa yang cocok buatmu? Jawab 4 pertanyaan. Cari tahu',
    excludeSemantics: true,
    onTap: onTap,
    child: GestureDetector(
      onTap: onTap,
      child: ColoredBox(
        color: YbColors.accent,
        child: Stack(
          children: [
            const Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(painter: _BandRacket()),
              ),
            ),
            LayoutBuilder(
              builder: (context, box) {
                final width = math.min(225.0, box.maxWidth * 0.64);
                final style = YbText.display(
                  size: 25,
                  color: YbColors.onAccent,
                  height: 1.1,
                );
                return ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 172),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 0, 18),
                    child: SizedBox(
                      width: width,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Raket apa yang\ncocok buatmu?',
                            textScaler: TextScaler.noScaling,
                            style: style.copyWith(
                              fontSize: ybFitSize(
                                context,
                                const ['Raket apa yang', 'cocok buatmu?'],
                                style,
                                width,
                                min: 18,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Jawab 4 pertanyaan.',
                            style: YbText.body(
                              size: 13,
                              color: YbColors.onAccent,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            constraints: const BoxConstraints(
                              minWidth: 126,
                              minHeight: 40,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: YbColors.onAccent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Cari tahu',
                              textAlign: TextAlign.center,
                              style: YbText.body(
                                size: 14,
                                weight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// Raket yang sedang memukul shuttlecock, terpotong tepi kanan pita.
class _BandRacket extends CustomPainter {
  const _BandRacket();

  @override
  void paint(Canvas canvas, Size size) {
    const ink = Color(0xFF0D1D2E);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..save()
      ..translate(size.width - 8, 78)
      ..rotate(0.24)
      ..scale(0.92);
    ybPaintRacket(
      canvas,
      color: const Color(0xFF1C5A62),
      strings: ink.withValues(alpha: 0.6),
      shadow: false,
    );
    canvas.restore();
    // Di layar sempit tempatnya sudah dipakai tulisan.
    if (size.width < 360) {
      canvas.restore();
      return;
    }

    // Shuttlecock di kiri raketnya, gabusnya menjauh dari senar.
    canvas
      ..translate(size.width - 128, 92)
      ..rotate(0.12)
      ..drawPath(
        Path()
          ..moveTo(-2, -6)
          ..lineTo(26, -14)
          ..quadraticBezierTo(31, 0, 26, 14)
          ..lineTo(-2, 6)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: 0.85),
      );
    final feather = Paint()
      ..color = ink.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (final y in const [-7.0, 0.0, 7.0]) {
      canvas.drawLine(Offset(0, y * 0.5), Offset(28, y), feather);
    }
    canvas
      ..drawCircle(const Offset(-4, 0), 7, Paint()..color = ink)
      ..restore();
  }

  @override
  bool shouldRepaint(_BandRacket old) => false;
}

/// Satu Tahukah Kamu? tentang perlengkapan.
class _Fact extends StatelessWidget {
  const _Fact(this.article);

  final Article article;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YbSectionTitle(
          'Tahukah Kamu?',
          size: 21,
          action: 'Lihat semua',
          onAction: () => context.push('/artikel?jenis=edukasi'),
        ),
        LayoutBuilder(
          builder: (context, box) =>
              FactCard(article: article, width: box.maxWidth),
        ),
      ],
    ),
  );
}
