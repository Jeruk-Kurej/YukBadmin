import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../competition/data/competition_models.dart' show shortDate;
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/pages/manage_widgets.dart' show confirmDestructive;
import '../../manage/state/manage_providers.dart' show nowProvider;

/// Tab Toko mode Admin: status langganan semua toko partner, dan
/// menurunkan toko yang bermasalah.
class AdminShopsPage extends ConsumerStatefulWidget {
  const AdminShopsPage({super.key});

  @override
  ConsumerState<AdminShopsPage> createState() => _AdminShopsPageState();
}

class _AdminShopsPageState extends ConsumerState<AdminShopsPage> {
  String? _busyId;

  Future<void> _toggle(Shop shop) async {
    if (!shop.hidden) {
      final ok = await confirmDestructive(
        context,
        title: 'Turunkan ${shop.name}?',
        message:
            'Produk toko ini hilang dari Perlengkapan walau langganannya '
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
    final shops = [...?async.value]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final listed = shops.where((s) => s.isListed(now)).length;

    String status(Shop s) {
      final until = s.subscribedUntil;
      final sub = until == null
          ? 'Belum berlangganan'
          : s.isSubscribed(now)
          ? 'Aktif sampai ${shortDate(until)}'
          : 'Langganan berakhir';
      return '${s.district} · $sub';
    }

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Toko',
        back: false,
        bottom: async.hasValue
            ? Text('$listed tampil · ${shops.length - listed} tidak tampil')
            : null,
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
          children: [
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
            else if (shops.isEmpty)
              const YbEmptyState(
                icon: Icons.storefront_outlined,
                title: 'Belum ada toko partner',
                message:
                    'Toko muncul di sini setelah mendaftar dengan kode '
                    'undangan dari tim.',
              )
            else
              YbGroup(
                children: [
                  for (final s in shops)
                    YbListRow(
                      icon: Icons.storefront_outlined,
                      title: s.name,
                      subtitle: s.hidden
                          ? '${status(s)} · Diturunkan'
                          : status(s),
                      trailing: SizedBox(
                        width: 104,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(104, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: _busyId == null ? () => _toggle(s) : null,
                          child: Text(
                            s.hidden ? 'Tayangkan' : 'Turunkan',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: 12),
            Text(
              'Produk hanya tampil ke pemain kalau langganan toko aktif dan '
              'tokonya tidak diturunkan. Langganan dibayar toko sendiri dari '
              'tab Produk.',
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
