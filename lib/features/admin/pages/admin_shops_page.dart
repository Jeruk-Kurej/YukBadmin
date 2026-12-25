import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart' show shortDate;
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../moderation/data/moderation.dart' show ModerationTarget;
import '../../moderation/state/moderation_providers.dart';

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
/// aktif, dan yang dinonaktifkan. Menonaktifkannya lewat detail toko.
class AdminShopsPage extends ConsumerStatefulWidget {
  const AdminShopsPage({super.key});

  @override
  ConsumerState<AdminShopsPage> createState() => _AdminShopsPageState();
}

class _AdminShopsPageState extends ConsumerState<AdminShopsPage> {
  AdminShopGroup _group = AdminShopGroup.pengajuan;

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
              const YbListSkeleton(itemHeight: 88)
            else if (async.hasError && !async.hasValue)
              YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.cloud_off_outlined,
                title: 'Toko gagal dimuat',
                message: 'Periksa koneksi internet, lalu coba lagi.',
                actionLabel: 'Coba lagi',
                onAction: () => ref.invalidate(allShopsProvider),
              )
            else if (shown.isEmpty)
              YbEmptyState(
                look: YbCardLook.edged,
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
              YbPagedGroup(
                // Ganti kelompok mulai lagi dari halaman pertama.
                key: ValueKey(_group),
                items: shown,
                itemBuilder: (s) => YbListRow(
                  icon: Icons.storefront_outlined,
                  title: s.name,
                  subtitle: status(s),
                  footer: s.hidden
                      ? _Suspended(s.id)
                      : s.deleteAt != null
                      ? const YbStatusText(
                          'Sedang dihapus pemiliknya',
                          tone: YbTagTone.neutral,
                        )
                      : null,
                  onTap: () => context.push('/admin/toko/${s.id}'),
                  trailing: s.status == ShopStatus.ditawari
                      ? const YbTag('Ditawari', tone: YbTagTone.pending)
                      : null,
                ),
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

/// Status toko nonaktif, dan apakah pemiliknya minta ditinjau ulang.
class _Suspended extends ConsumerWidget {
  const _Suspended(this.shopId);

  final String shopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waiting =
        ref
            .watch(moderationProvider((ModerationTarget.toko, shopId)))
            .value
            ?.waiting ??
        false;
    return YbStatusText(
      waiting ? 'Minta ditinjau ulang' : 'Dinonaktifkan',
      tone: waiting ? YbTagTone.warning : YbTagTone.error,
    );
  }
}
