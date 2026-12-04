import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../payment/payment.dart';
import '../data/shop_backend.dart' show shopBackendProvider;

/// Gerbang bayar langganan toko: Midtrans kalau toko tersimpan di Supabase
/// (mode Supabase), pembayaran demo di mode lokal.
final shopPaymentGatewayProvider = Provider<PaymentGateway>(
  (ref) => ref.watch(shopBackendProvider) == null
      ? demoGatewayFor(ref)
      : ref.watch(paymentGatewayProvider),
);

/// Status langganan di tab Produk toko. Toko hanya melihat aktif atau
/// berakhir, tanpa tanggal; tombol bayar muncul kalau belum aktif.
class ShopSubscriptionCard extends ConsumerStatefulWidget {
  const ShopSubscriptionCard({super.key});

  @override
  ConsumerState<ShopSubscriptionCard> createState() =>
      _ShopSubscriptionCardState();
}

class _ShopSubscriptionCardState extends ConsumerState<ShopSubscriptionCard> {
  bool _busy = false;

  /// Halaman Midtrans sudah dibuka; menunggu notifikasi server.
  bool _waiting = false;

  void _say(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _check() async {
    setState(() => _busy = true);
    await ref.read(ownShopProvider.notifier).reloadFromServer();
    if (!mounted) return;
    final shop = ref.read(ownShopProvider).shop;
    if (shop != null && shop.isSubscribed(ref.read(nowProvider)())) {
      setState(() => _waiting = false);
    } else {
      _say(
        'Pembayaran belum kami terima. Selesaikan di halaman Midtrans, lalu '
        'cek lagi.',
      );
    }
    setState(() => _busy = false);
  }

  Future<void> _pay(String shopId) async {
    setState(() => _busy = true);
    final outcome = await ref
        .read(shopPaymentGatewayProvider)
        .start(PaymentKind.langgananToko, shopId);
    if (!mounted) return;
    switch (outcome) {
      case PaymentPaid():
        ref
            .read(ownShopProvider.notifier)
            .extendSubscription(ref.read(nowProvider)());
      case PaymentPending():
        setState(() => _waiting = true);
      case PaymentFailed(:final message):
        _say(message);
    }
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final shop = ref.watch(ownShopProvider.select((s) => s.shop));
    if (shop == null) return const SizedBox.shrink();
    final now = ref.watch(nowProvider)();
    final hiddenIds = ref.watch(hiddenShopsProvider);
    final hidden = shop.hidden || hiddenIds.contains(shop.id);
    final active = shop.isSubscribed(now);
    final demo = ref.watch(shopPaymentGatewayProvider).isDemo;
    final price = '${formatRupiah(Pricing.shopMonthly)}/bulan';

    final (icon, color, title, message) = hidden
        ? (
            Icons.visibility_off_outlined,
            YbColors.muted,
            'Toko diturunkan',
            'Produkmu tidak tampil ke pemain. Hubungi tim YukBadmin lewat '
                'Bantuan.',
          )
        : active
        ? (
            Icons.check_circle_rounded,
            YbColors.success,
            'Langganan aktif',
            'Produkmu tampil di Perlengkapan.',
          )
        : shop.subscribedUntil == null
        ? (
            Icons.storefront_outlined,
            YbColors.warning,
            'Belum berlangganan',
            'Produkmu belum tampil ke pemain. Berlangganan $price supaya '
                'muncul di Perlengkapan.',
          )
        : (
            Icons.error_outline_rounded,
            YbColors.warning,
            'Langganan berakhir',
            'Produkmu tidak tampil di Perlengkapan sampai langganan '
                'diperpanjang.',
          );

    return YbCard(
      highlight: !active && !hidden,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: YbText.display(size: 17))),
            ],
          ),
          const SizedBox(height: 6),
          Text(message, style: YbText.body(size: 14, color: YbColors.muted)),
          if (hidden) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => context.push('/bantuan'),
              child: const Text('Buka Bantuan'),
            ),
          ] else if (!active) ...[
            if (demo) ...[
              const SizedBox(height: 6),
              Text(
                'Mode demo: pembayaran disimulasikan, tanpa uang sungguhan.',
                style: YbText.body(size: 12, color: YbColors.muted),
              ),
            ],
            if (_waiting) ...[
              const SizedBox(height: 6),
              Text(
                'Selesaikan pembayaran di halaman Midtrans, lalu ketuk Cek '
                'status.',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : _check,
                child: const Text('Cek status'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : () => _pay(shop.id),
                child: const Text('Buka lagi halaman bayar'),
              ),
            ] else ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _busy ? null : () => _pay(shop.id),
                child: Text(
                  shop.subscribedUntil == null
                      ? 'Berlangganan $price'
                      : 'Perpanjang $price',
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
