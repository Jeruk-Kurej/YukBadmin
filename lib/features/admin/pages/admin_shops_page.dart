import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart' show shortDate;
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/pages/manage_widgets.dart' show confirmDestructive;
import '../../manage/state/manage_providers.dart' show nowProvider;

/// Kelompok toko di tab Toko admin.
enum AdminShopGroup {
  pengajuan('Pengajuan'),
  aktif('Aktif'),
  lainnya('Lainnya');

  const AdminShopGroup(this.label);
  final String label;

  static AdminShopGroup of(Shop s) => switch (s.status) {
    ShopStatus.menungguTinjauan || ShopStatus.ditawari => pengajuan,
    ShopStatus.aktif => aktif,
    ShopStatus.ditolak => lainnya,
  };
}

/// Tab Toko mode Admin: pengajuan kerja sama yang perlu ditinjau, toko
/// aktif, dan menurunkan toko yang bermasalah.
class AdminShopsPage extends ConsumerStatefulWidget {
  const AdminShopsPage({super.key});

  @override
  ConsumerState<AdminShopsPage> createState() => _AdminShopsPageState();
}

class _AdminShopsPageState extends ConsumerState<AdminShopsPage> {
  String? _busyId;
  AdminShopGroup _group = AdminShopGroup.pengajuan;

  Future<void> _toggle(Shop shop) async {
    if (!shop.hidden) {
      final ok = await confirmDestructive(
        context,
        title: 'Turunkan ${shop.name}?',
        message:
            'Produk toko ini hilang dari Perlengkapan walau kerja samanya '
            'aktif. Kamu bisa menayangkannya lagi kapan saja.',
        confirmLabel: 'Turunkan',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busyId = shop.id);
    try {
      await ref
          .read(hiddenShopsProvider.notifier)
          .setHidden(shop.id, !shop.hidden);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gagal menyimpan. Periksa koneksi, lalu coba lagi.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(allShopsProvider);
    final now = ref.watch(nowProvider)();
    final all = [...?async.value]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    int count(AdminShopGroup g) =>
        all.where((s) => AdminShopGroup.of(s) == g).length;
    final shown = all.where((s) => AdminShopGroup.of(s) == _group).toList();
    final listed = all.where((s) => s.isListed(now)).length;

    String status(Shop s) {
      final until = s.subscribedUntil;
      final sub = switch (s.status) {
        ShopStatus.aktif =>
          until != null && s.isSubscribed(now)
              ? 'Aktif sampai ${shortDate(until)} · ${s.maxProducts} produk'
              : 'Masa kerja sama berakhir',
        ShopStatus.ditolak => 'Ditolak',
        ShopStatus.ditawari => 'Penawaran terkirim',
        ShopStatus.menungguTinjauan => 'Perlu ditinjau',
      };
      final ask = s.planRequest == null ? '' : ' · Minta ganti paket';
      return '${s.district.isEmpty ? s.address : s.district} · $sub$ask';
    }

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Toko',
        back: false,
        bottom: async.hasValue
            ? Text(
                '${count(AdminShopGroup.pengajuan)} pengajuan · $listed tampil',
              )
            : null,
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
          children: [
            YbSegmented<AdminShopGroup>(
              options: [
                for (final g in AdminShopGroup.values) (g, g.label, null),
              ],
              selected: _group,
              onChanged: (g) => setState(() => _group = g),
            ),
            const SizedBox(height: 16),
            if (async.isLoading && !async.hasValue)
              const Center(child: YbLoading())
            else if (async.hasError && !async.hasValue)
              YbEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Toko gagal dimuat',
                message: 'Periksa koneksi internet, lalu coba lagi.',
                actionLabel: 'Coba lagi',
                onAction: () => ref.invalidate(allShopsProvider),
              )
            else if (shown.isEmpty)
              YbEmptyState(
                icon: Icons.storefront_outlined,
                title: switch (_group) {
                  AdminShopGroup.pengajuan => 'Belum ada pengajuan',
                  AdminShopGroup.aktif => 'Belum ada toko aktif',
                  AdminShopGroup.lainnya => 'Tidak ada toko lainnya',
                },
                message: switch (_group) {
                  AdminShopGroup.pengajuan =>
                    'Toko yang mengajukan kerja sama dari Akun muncul di sini.',
                  AdminShopGroup.aktif =>
                    'Toko muncul di sini setelah membayar penawaranmu.',
                  AdminShopGroup.lainnya =>
                    'Pengajuan yang kamu tolak muncul di sini.',
                },
              )
            else
              YbGroup(
                children: [
                  for (final s in shown)
                    YbListRow(
                      icon: Icons.storefront_outlined,
                      title: s.name,
                      subtitle: s.hidden
                          ? '${status(s)} · Diturunkan'
                          : status(s),
                      chevron: _group != AdminShopGroup.aktif,
                      onTap: () => context.push('/admin/toko/${s.id}'),
                      trailing: _group == AdminShopGroup.aktif
                          ? SizedBox(
                              width: 104,
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(104, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                onPressed: _busyId == null
                                    ? () => _toggle(s)
                                    : null,
                                child: Text(
                                  s.hidden ? 'Tayangkan' : 'Turunkan',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                          : s.status == ShopStatus.ditawari
                          ? const YbTag('Ditawari', tone: YbTagTone.pending)
                          : null,
                    ),
                ],
              ),
            const SizedBox(height: 12),
            Text(
              'Buka pengajuan untuk melihat produknya dan chat pemilik lewat '
              'WhatsApp. Setelah sepakat, kirim penawaran; produk tampil '
              'setelah toko membayar, sebanyak batas paketnya.',
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
