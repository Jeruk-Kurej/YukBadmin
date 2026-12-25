import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/yb_widgets.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/data/manage_models.dart' show formatLongDate;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/moderation.dart';
import '../state/moderation_providers.dart';
import 'close_page.dart';
import 'moderation_widgets.dart' show ClosingCard, SuspendedCard;

/// Hapus toko tanpa menghapus akun pemiliknya.
class CloseShopPage extends ConsumerWidget {
  const CloseShopPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final own = ref.watch(ownShopProvider);
    final shop = own.shop;
    if (shop == null) return const Scaffold();
    final now = ref.watch(nowProvider)();
    final left = shop.isSubscribed(now)
        ? (shop.subscribedUntil!.difference(now).inHours / 24).ceil()
        : 0;
    final photos = own.products.fold(0, (sum, p) => sum + p.photoPaths.length);
    return ClosePage(
      title: 'Hapus toko',
      name: shop.name,
      place: shop.district.isEmpty ? shop.address : shop.district,
      avatar: YbAvatar(shop.initials, size: 48, photoPath: shop.logoPath),
      numbers: [
        ('${own.products.length}', 'Produk'),
        ('$photos', 'Foto produk'),
        ('$left', 'Hari paket'),
      ],
      now: 'Toko dan produknya hilang dari Perlengkapan.',
      until: now.add(closingGrace),
      gone: [
        (Icons.storefront_outlined, 'Profil toko'),
        (Icons.inventory_2_outlined, 'Semua produk dan fotonya'),
        (Icons.insights_outlined, 'Statistik pengunjung'),
        if (left > 0)
          (
            Icons.workspace_premium_outlined,
            'Paket sampai ${formatLongDate(shop.subscribedUntil!)}, '
                'uangnya tidak kembali',
          ),
      ],
      kept: const [
        (Icons.person_outline_rounded, 'Akunmu sebagai pemain'),
        (Icons.receipt_long_outlined, 'Riwayat pembayaran paket'),
      ],
      nameLabel: 'Nama toko',
      onClose: () async {
        final router = GoRouter.of(context);
        final messenger = ScaffoldMessenger.of(context);
        final at = await ref.read(moderationDeskProvider).closeShop();
        router.go('/toko-saya/produk');
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '${shop.name} terhapus ${formatLongDate(at)}. Sampai saat itu '
              'masih bisa dibatalkan.',
            ),
          ),
        );
      },
    );
  }
}

/// Status toko yang harus dilihat pemiliknya dulu: sedang dihapus atau
/// dinonaktifkan. Kosong kalau tokonya baik-baik saja.
class ShopStanding extends ConsumerWidget {
  const ShopStanding({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shop = ref.watch(ownShopProvider.select((s) => s.shop));
    if (shop == null) return const SizedBox.shrink();
    final hidden =
        shop.hidden || ref.watch(hiddenShopsProvider).contains(shop.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hidden)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SuspendedCard(
              target: ModerationTarget.toko,
              id: shop.id,
              onFix: () => context.push('/toko-saya/profil'),
            ),
          ),
        if (shop.deleteAt case final at?)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: ClosingCard(
              what: 'Toko ini',
              deleteAt: at,
              onCancel: ref.read(moderationDeskProvider).cancelCloseShop,
            ),
          ),
      ],
    );
  }
}
