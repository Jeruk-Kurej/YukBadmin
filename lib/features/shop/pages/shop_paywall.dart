import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/mascot.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/paywall.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/shop_offer.dart';

/// Layar penuh penawaran paket toko untuk toko yang belum berlangganan.
class ShopPaywallPage extends StatelessWidget {
  const ShopPaywallPage({super.key});

  @override
  Widget build(BuildContext context) => YbPaywall(
    badge: 'Paket toko',
    freeLabel: 'Tanpa paket',
    paidLabel: 'Pakai paket',
    ctaLabel: 'Lihat paket toko',
    note:
        'Mulai ${formatRupiah(ShopPlan.basic.monthlyPrice)} per bulan, '
        'disepakati dengan tim YukBadmin.',
    onCta: () => context.pushReplacement('/toko-saya/paket'),
    onClose: () => context.pop(),
    scenes: [
      PaywallScene(
        headline: 'Produkmu tampil di depan pemain',
        caption:
            'Dengan paket aktif, produkmu muncul di Perlengkapan dan pemain '
            'bisa langsung tanya lewat WhatsApp.',
        demo: (paid, t) => _VisibleDemo(paid: paid, t: t),
      ),
      PaywallScene(
        headline: 'Pajang sampai ${ShopPlan.pro.maxProducts} produk',
        caption:
            'Batas produk mengikuti paketmu. Mau ganti paket tinggal minta '
            'lewat tim.',
        pose: MascotPose.ajak,
        demo: (paid, t) => _SlotsDemo(paid: paid, t: t),
      ),
      PaywallScene(
        headline: 'Tahu produk mana yang dilirik',
        caption:
            'Berapa kali produkmu dilihat, dibuka, dan ditanyakan dalam 30 hari '
            'terakhir, langsung terhitung.',
        pose: MascotPose.jelasin,
        demo: (paid, t) => _StatsDemo(paid: paid, t: t),
      ),
    ],
  );
}

class _VisibleDemo extends StatelessWidget {
  const _VisibleDemo({required this.paid, required this.t});

  final bool paid;
  final double t;

  @override
  Widget build(BuildContext context) => PaywallDemoCard(
    title: 'Perlengkapan',
    paid: paid,
    children: [
      Row(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: paid ? YbColors.accentSoft : YbColors.line,
              borderRadius: BorderRadius.circular(YbRadius.md),
            ),
            child: Icon(
              paid
                  ? Icons.sports_tennis_rounded
                  : Icons.visibility_off_outlined,
              size: 34,
              color: paid ? YbColors.primaryDark : YbColors.muted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Raket 80 gram', style: YbText.display(size: 17)),
                const SizedBox(height: 6),
                YbTag(
                  paid ? 'Tampil' : 'Tidak tampil',
                  tone: paid ? YbTagTone.success : YbTagTone.error,
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      // Pesan dari pemain muncul setelah produknya tampil.
      Align(
        alignment: Alignment.centerRight,
        child: AnimatedScale(
          scale: t > 0.45 ? 1 : 0,
          alignment: Alignment.centerRight,
          duration: YbMotion.of(context, const Duration(milliseconds: 260)),
          curve: Curves.easeOutBack,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: YbColors.successSoft,
              borderRadius: BorderRadius.circular(YbRadius.lg),
            ),
            child: Text(
              'Halo, raketnya masih ada?',
              style: YbText.body(size: 14, weight: FontWeight.w600),
            ),
          ),
        ),
      ),
    ],
  );
}

class _SlotsDemo extends StatelessWidget {
  const _SlotsDemo({required this.paid, required this.t});

  final bool paid;
  final double t;

  @override
  Widget build(BuildContext context) {
    final max = ShopPlan.pro.maxProducts;
    final filled = paid ? (max * t).round() : 0;
    final plan = filled > ShopPlan.plus.maxProducts
        ? ShopPlan.pro
        : filled > ShopPlan.basic.maxProducts
        ? ShopPlan.plus
        : ShopPlan.basic;
    return PaywallDemoCard(
      title: 'Etalase toko',
      paid: paid,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('$filled produk', style: YbText.display(size: 28)),
            ),
            if (paid) YbTag(plan.label, tone: YbTagTone.accent),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < max; i++)
              AnimatedContainer(
                duration: YbMotion.of(context, YbMotion.exit),
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: i < filled ? YbColors.primarySoft : YbColors.line,
                  borderRadius: BorderRadius.circular(YbRadius.sm),
                ),
                child: i < filled
                    ? Icon(
                        Icons.sports_tennis_rounded,
                        size: 18,
                        color: YbColors.primaryDark,
                      )
                    : null,
              ),
          ],
        ),
      ],
    );
  }
}

class _StatsDemo extends StatelessWidget {
  const _StatsDemo({required this.paid, required this.t});

  final bool paid;
  final double t;

  static const _rows = [
    ('Tayangan', 320),
    ('Tekan produk', 74),
    ('Kontak WhatsApp', 12),
  ];

  @override
  Widget build(BuildContext context) => PaywallDemoCard(
    title: 'Statistik 30 hari',
    paid: paid,
    children: [
      for (var i = 0; i < _rows.length; i++)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _rows[i].$1,
                      style: YbText.body(size: 15, weight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    paid
                        ? '${(_rows[i].$2 * staggered(t, i, 3)).round()}'
                        : '0',
                    style: YbText.display(size: 22),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              PaywallBar(
                _rows[i].$2 / 320 * staggered(t, i, 3),
                color: YbColors.primary,
              ),
            ],
          ),
        ),
    ],
  );
}
