import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/paywall.dart';
import '../../../core/widgets/racket_paint.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/shop_offer.dart';

/// Layar penuh penawaran paket toko untuk toko yang belum berlangganan.
class ShopPaywallPage extends StatelessWidget {
  const ShopPaywallPage({super.key});

  @override
  Widget build(BuildContext context) => YbPaywall(
    badge: 'Paket toko',
    headline: 'Produkmu tampil di depan pemain',
    caption: 'Pemain langsung bertanya lewat WhatsApp.',
    ctaLabel: 'Lihat paket toko',
    note: 'Mulai ${formatRupiah(ShopPlan.basic.monthlyPrice)} per bulan',
    onCta: () => context.pushReplacement('/toko-saya/paket'),
    onClose: () => context.pop(),
    demo: const _ProductDemo(),
  );
}

/// Produk di Perlengkapan, lalu pertanyaan pemain yang masuk.
class _ProductDemo extends StatelessWidget {
  const _ProductDemo();

  @override
  Widget build(BuildContext context) => PaywallDemoCard(
    children: [
      const SizedBox(height: 10),
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: const SizedBox(
          height: 150,
          child: CustomPaint(
            painter: YbRacketPainter(color: Colors.white, close: true),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: Text('Raket 80 gram', style: YbText.display(size: 17)),
          ),
          Text(
            'Tampil',
            style: YbText.body(
              size: 14,
              weight: FontWeight.w700,
              color: YbColors.success,
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: YbColors.successSoft,
            borderRadius: BorderRadius.circular(YbRadius.md),
          ),
          child: Text(
            'Halo, raketnya masih ada?',
            style: YbText.body(size: 14),
          ),
        ),
      ),
    ],
  );
}
