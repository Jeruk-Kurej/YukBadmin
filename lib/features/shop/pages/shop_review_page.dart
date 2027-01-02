import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/data/manage_models.dart'
    show displayWhatsapp, formatFullDate;
import '../../manage/pages/manage_widgets.dart';
import 'shop_plan_page.dart' show ShopUnavailable;

/// Pengajuan toko yang belum diterima: alasannya, yang dikirim, dan jalan
/// untuk memperbaikinya.
class ShopReviewPage extends ConsumerWidget {
  const ShopReviewPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shop = ref.watch(ownShopProvider.select((s) => s.shop));
    final rejected = shop?.status == ShopStatus.ditolak;
    final at = shop?.reviewedAt;
    final body = Builder(
      builder: (context) => ListView(
        padding: EdgeInsets.fromLTRB(20, 18, 20, ybScrollBottom(context, 20)),
        children: [
          if (shop == null)
            const ShopUnavailable()
          else if (!rejected)
            YbEmptyState(
              icon: Icons.hourglass_top_rounded,
              title: 'Pengajuan sedang ditinjau',
              message: 'Tim kami menghubungimu lewat WhatsApp.',
              actionLabel: 'Kembali',
              onAction: () => Navigator.of(context).maybePop(),
            )
          else ...[
            YbCard(
              highlight: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(shop.name, style: YbText.display(size: 17)),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: YbColors.errorSoft,
                      borderRadius: BorderRadius.circular(YbRadius.md),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Alasannya',
                          style: YbText.body(
                            size: 13,
                            weight: FontWeight.w700,
                            color: YbColors.error,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          shop.reviewNote ?? 'Tanyakan ke tim lewat WhatsApp.',
                          style: YbText.body(size: 15),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const YbSectionTitle('Yang kamu kirim'),
            const SizedBox(height: 10),
            YbGroup(
              look: YbCardLook.edged,
              children: [
                YbListRow(
                  icon: Icons.storefront_outlined,
                  title: 'Profil toko',
                  subtitle: shop.address,
                  onTap: () => context.push('/toko-saya/profil'),
                ),
                YbListRow(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: 'Nomor WhatsApp',
                  subtitle: displayWhatsapp(shop.whatsapp),
                  onTap: () => context.push('/toko-saya/profil'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Data lainnya tetap tersimpan.',
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
          ],
        ],
      ),
    );
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Pengajuan toko',
          bottom: !rejected
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Belum diterima',
                      textAlign: TextAlign.start,
                      style: YbText.score(size: 40, color: YbColors.onNight),
                    ),
                    if (at != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Dijawab ${formatFullDate(at)}',
                        textAlign: TextAlign.start,
                      ),
                    ],
                  ],
                ),
        ),
        body: !rejected
            ? body
            : YbGlassBottomLayout(
                body: body,
                bar: BottomActionBar(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () => context.push('/toko-saya/profil'),
                        child: const Text('Perbaiki dan ajukan lagi'),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
