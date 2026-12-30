import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/tab_back.dart' show YbFresh;
import '../../../core/widgets/yb_brand.dart'
    show YbCollapsingTitle, YbNightBar, YbSheetHeader;
import '../../../core/widgets/yb_widgets.dart';
import '../data/gear_models.dart';
import '../state/gear_providers.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../location/state/location_providers.dart';
import '../../shop/data/stats_models.dart';
import 'gear_feed_page.dart' show productRows, shopPlace;
import '../../manage/pages/manage_widgets.dart'
    show BottomActionBar, YbGlassBottomLayout, openExternal, webUri;
import 'product_detail_page.dart' show MissingGear, contactShop, gearLoadState;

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

  /// Penanda logo di baris toko yang ditekan (lihat [YbShared]).
  final String? heroTag;

  @override
  ConsumerState<ShopDetailPage> createState() => _ShopDetailPageState();
}

class _ShopDetailPageState extends ConsumerState<ShopDetailPage> {
  GearCategory? _category;

  @override
  Widget build(BuildContext context) {
    final shop = ref.watch(shopByIdProvider(widget.shopId)).value;
    if (shop == null) {
      return MissingGear(title: 'Toko', sources: [ref.watch(allShopsProvider)]);
    }
    final products = ref.watch(allProductsProvider);
    final productState = gearLoadState(
      ref,
      title: 'Produk',
      sources: [products],
    );
    final all = (products.value ?? const <Product>[])
        .where((p) => p.shopId == shop.id)
        .toList();
    final categories = GearCategory.values
        .where((c) => all.any((p) => p.category == c))
        .toList();
    final shown = all
        .where((p) => _category == null || p.category == _category)
        .toList();

    return Scaffold(
      // Setelah kepala gelap tergulir, bilah ringkas berisi nama toko dan
      // tombol kembali menggantikannya.
      body: YbFresh(
        on: _category,
        child: YbCollapsingTitle(
          title: shop.name,
          back: true,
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
                  _ShopHeader(
                    shop: shop,
                    place: shopPlace(shop, ref.watch(playerLocationProvider)),
                    tag: widget.heroTag,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: YbGroup(
                      look: YbCardLook.edged,
                      children: [
                        _HoursRow(shop: shop),
                        _AddressRow(
                          shop: shop,
                          onTap: () => openShopMap(context, shop),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: YbSectionTitle(
                      productState == null && all.isNotEmpty
                          ? '${all.length} produk'
                          : 'Produk',
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (categories.length > 1 && productState == null) ...[
                    // Satu baris yang digeser, sama dengan di Perlengkapan.
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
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
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child:
                          productState ??
                          const YbEmptyState(
                            icon: Icons.inventory_2_outlined,
                            title: 'Belum ada produk',
                            message: 'Toko ini belum menambahkan produk. Tanya langsung lewat WhatsApp.',
                          ),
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

/// Kepala toko: sampul (kalau ada) memudar ke biru malam, lalu logo, nama, dan
/// keterangan toko yang terbaca utuh.
class _ShopHeader extends StatelessWidget {
  const _ShopHeader({required this.shop, required this.place, this.tag});

  final Shop shop;

  /// Kecamatan, kota, dan jaraknya ([shopPlace]).
  final String place;
  final String? tag;

  static const _photo = 190.0;

  @override
  Widget build(BuildContext context) {
    final cover = shop.coverPath;
    return YbSheetHeader(
      coverHeight: _photo,
      cover: cover == null
          ? null
          : ZoomablePhoto(
              paths: [cover],
              label: 'Perbesar sampul ${shop.name}',
              child: YbPhoto(path: cover, fallback: const SizedBox.shrink()),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const YbNightBar(title: 'Toko'),
          SizedBox(height: cover == null ? 16 : _photo - 86),
          Row(
            children: [
              YbShared.custom(
                tag: tag,
                flight: (_) => FittedBox(
                  child: YbAvatar(
                    shop.initials,
                    size: 64,
                    photoPath: shop.logoPath,
                  ),
                ),
                child: YbAvatar(
                  shop.initials,
                  size: 64,
                  photoPath: shop.logoPath,
                  zoomable: true,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        shop.name,
                        style: YbText.hero(size: 26, color: YbColors.onNight),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      place,
                      style: YbText.body(
                        size: 14,
                        color: YbColors.onNight.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (shop.description.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              shop.description,
              style: YbText.body(
                size: 15,
                color: YbColors.onNight.withValues(alpha: 0.92),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Jam buka toko: papan gantung "BUKA" atau "TUTUP" seperti di pintu toko, lalu
/// perubahan berikutnya dan jam seminggu. Toko lama tanpa jam per hari hanya
/// menampilkan teks jam bukanya.
class _HoursRow extends ConsumerWidget {
  const _HoursRow({required this.shop});

  final Shop shop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hours = shop.openingHours;
    if (hours == null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.schedule_rounded, size: 24, color: YbColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                shop.hours,
                style: YbText.body(size: 16, weight: FontWeight.w600),
              ),
            ),
          ],
        ),
      );
    }
    final status = hours.statusAt(ref.watch(nowProvider)());
    return Semantics(
      container: true,
      label: '${status.text}. ${hours.summary}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _OpenSign(status),
            const SizedBox(width: 16),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (status.after case final after?)
                      Text(
                        after,
                        style: YbText.body(size: 16, weight: FontWeight.w600),
                      ),
                    for (final line in hours.summary.split(', '))
                      Text(
                        line,
                        style: YbText.body(size: 14, color: YbColors.muted),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Papan pintu toko yang tergantung dari tepi atas kartunya.
class _OpenSign extends StatelessWidget {
  const _OpenSign(this.status);

  final OpenStatus status;

  static const _width = 88.0;
  static const _string = 18.0;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      CustomPaint(
        size: const Size(_width, _string),
        painter: _StringPainter(YbColors.control),
      ),
      Container(
        width: _width,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        alignment: Alignment.center,
        decoration: YbDepth.pop(
          status.isOpen ? YbColors.accent : YbColors.night,
          radius: YbRadius.sm,
          offset: Offset.zero,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            status.word.toUpperCase(),
            textScaler: TextScaler.noScaling,
            style: YbText.score(
              size: 28,
              color: status.isOpen ? YbColors.onAccent : YbColors.onNight,
            ),
          ),
        ),
      ),
    ],
  );
}

/// Dua tali papan, bertemu di satu titik di tepi atas.
class _StringPainter extends CustomPainter {
  const _StringPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final top = Offset(size.width / 2, 0);
    canvas
      ..drawLine(top, Offset(size.width * 0.2, size.height), line)
      ..drawLine(top, Offset(size.width * 0.8, size.height), line);
  }

  @override
  bool shouldRepaint(_StringPainter old) => old.color != color;
}

/// Alamat lengkap yang membuka peta. Hasil UAT minta alamat toko lebih jelas,
/// jadi alamatnya yang jadi judul baris.
class _AddressRow extends StatelessWidget {
  const _AddressRow({required this.shop, required this.onTap});

  final Shop shop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: '${shop.address}. Buka di Google Maps',
    excludeSemantics: true,
    onTap: onTap,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shop.address,
                    style: YbText.body(size: 15, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Buka di Google Maps',
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(Icons.map_outlined, size: 24, color: YbColors.primary),
          ],
        ),
      ),
    ),
  );
}
