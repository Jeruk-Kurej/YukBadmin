import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../data/gear_models.dart';
import '../state/gear_providers.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../shop/data/stats_models.dart';
import 'gear_feed_page.dart' show ProductGrid;
import '../../manage/pages/manage_widgets.dart' show openExternal, webUri;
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
  const ShopDetailPage({super.key, required this.shopId});

  final String shopId;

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

    final top = MediaQuery.viewPaddingOf(context).top;
    return Scaffold(
      // Setelah kepala gelap tergulir, bilah ringkas berisi nama toko dan
      // tombol kembali menggantikannya.
      body: YbCollapsingTitle(
        title: shop.name,
        back: true,
        darkTop: true,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // Header gelap: sampul toko (kalau ada) diredupkan di belakang.
            Container(
              color: YbColors.night,
              child: Stack(
                children: [
                  if (shop.coverPath != null)
                    Positioned.fill(
                      child: Opacity(
                        opacity: 0.25,
                        child: YbPhoto(
                          path: shop.coverPath,
                          fallback: const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  if (shop.coverPath != null)
                    Positioned.fill(
                      child: ZoomablePhoto(
                        paths: [shop.coverPath],
                        label: 'Perbesar sampul ${shop.name}',
                        child: const SizedBox.expand(),
                      ),
                    ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, top + 8, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const YbBackButton(),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            YbAvatar(
                              shop.initials,
                              size: 64,
                              photoPath: shop.logoPath,
                              zoomable: true,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    shop.name,
                                    style: YbText.display(
                                      size: 24,
                                      color: YbColors.onNight,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Toko partner · ${shop.district}',
                                    style: YbText.body(
                                      size: 14,
                                      color: YbColors.onNight.withValues(
                                        // Terbaca juga di atas sampul terang.
                                        alpha: 0.85,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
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
                  FilledButton.icon(
                    onPressed: () => contactShop(
                      context,
                      shop,
                      'Halo ${shop.name}, saya lihat toko kamu di YukBadmin. Mau tanya soal perlengkapan badminton.',
                    ),
                    icon: const Icon(Icons.chat_bubble_outline, size: 20),
                    label: const Text('Tanya stok via WhatsApp'),
                  ),
                  const SizedBox(height: 16),
                  // Hasil UAT: alamat toko diminta lebih jelas, jadi alamat
                  // lengkap, jam buka, dan peta ditampilkan terpisah.
                  YbGroup(
                    children: [
                      YbListRow(
                        icon: Icons.map_outlined,
                        title: 'Buka di Google Maps',
                        subtitle: shop.address,
                        onTap: () => openShopMap(context, shop),
                      ),
                      _HoursRow(shop: shop),
                    ],
                  ),
                  const SizedBox(height: 24),
                  YbSectionTitle(
                    productState == null ? 'Produk (${all.length})' : 'Produk',
                  ),
                  const SizedBox(height: 10),
                  if (productState != null)
                    productState
                  else if (all.isEmpty)
                    const YbEmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: 'Belum ada produk',
                      message: 'Toko ini belum menambahkan produk. Tanya langsung lewat WhatsApp.',
                    )
                  else ...[
                    if (categories.length > 1) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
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
                      const SizedBox(height: 12),
                    ],
                    ProductGrid(products: shown, source: StatSource.toko),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Jam buka toko: status sekarang (buka atau tutup) dan ringkasan seminggu.
/// Toko lama tanpa jam per hari hanya menampilkan teks jam bukanya.
class _HoursRow extends ConsumerWidget {
  const _HoursRow({required this.shop});

  final Shop shop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hours = shop.openingHours;
    final status = hours?.statusAt(ref.watch(nowProvider)());
    final lines = [
      if (hours != null) hours.summary,
      if (shop.description.isNotEmpty) shop.description,
    ];
    return YbListRow(
      icon: Icons.schedule_rounded,
      iconTone: status == null
          ? YbTagTone.primarySoft
          : (status.isOpen ? YbTagTone.success : YbTagTone.neutral),
      title: status?.text ?? shop.hours,
      subtitle: lines.isEmpty ? null : lines.join('\n'),
    );
  }
}
