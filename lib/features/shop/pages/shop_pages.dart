import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/court_scene.dart';
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart' show YbFitText, ybNarrow;
import '../../../core/widgets/night_search.dart';
import '../../../core/widgets/tab_back.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/pages/manage_widgets.dart';
import '../../manage/state/manage_providers.dart' show SyncStatus, nowProvider;
import '../../moderation/pages/close_shop_page.dart' show ShopStanding;
import '../state/customer_providers.dart';
import 'shop_form.dart';
import 'shop_plan_page.dart'
    show PlanReminder, ShopUnavailable, openShopPlan, shopPlanSummary;
import 'shop_stats_page.dart' show ShopStatsRow;

/// Kerangka tab toko: Produk, Pelanggan, dan Akun.
class ShopShell extends ConsumerWidget {
  const ShopShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tell = ref.watch(customersToTellProvider);
    final waiting = tell.services + tell.waits;
    // Garis saat tidak aktif, isi saat aktif.
    const tabs = [
      YbTab(
        cupertino: CupertinoIcons.cube_box,
        cupertinoActive: CupertinoIcons.cube_box_fill,
        material: Icons.inventory_2_outlined,
        materialActive: Icons.inventory_2_rounded,
        label: 'Produk',
      ),
      YbTab(
        cupertino: CupertinoIcons.person_2,
        cupertinoActive: CupertinoIcons.person_2_fill,
        material: Icons.people_outline_rounded,
        materialActive: Icons.people_rounded,
        label: 'Pelanggan',
      ),
      YbTab(
        cupertino: CupertinoIcons.person_crop_circle,
        cupertinoActive: CupertinoIcons.person_crop_circle_fill,
        material: Icons.account_circle_outlined,
        materialActive: Icons.account_circle_rounded,
        label: 'Akun',
      ),
    ];
    return YbTabBack(
      shell: shell,
      child: Scaffold(
        // Tab bar mengambang: isi tetap terlihat di balik kacanya.
        extendBody: true,
        body: YbTabFade(index: shell.currentIndex, child: shell),
        bottomNavigationBar: YbTabBar(
          tabs: tabs,
          badges: {if (waiting > 0) 1: YbTabBadge.count(waiting)},
          currentIndex: shell.currentIndex,
          onTap: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
        ),
      ),
    );
  }
}

/// T2 Profil toko.
class ShopProfilePage extends ConsumerStatefulWidget {
  const ShopProfilePage({super.key});

  @override
  ConsumerState<ShopProfilePage> createState() => _ShopProfilePageState();
}

class _ShopProfilePageState extends ConsumerState<ShopProfilePage> {
  final _form = GlobalKey<FormState>();
  final _fields = GlobalKey<ShopFieldsState>();
  bool _dirty = false;
  bool _busy = false;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return showFirstError(_form);
    final notifier = ref.read(ownShopProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final shop = ref.read(ownShopProvider).shop!;
    notifier.updateShop(_fields.currentState!.read(shop.id));
    // Halaman tetap terbuka setelah disimpan, jadi penjaganya dimatikan.
    setState(() => _dirty = false);
    FocusScope.of(context).unfocus();
    void say(String text) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
      );
    if (shop.status != ShopStatus.ditolak) return say('Profil toko disimpan');
    setState(() => _busy = true);
    try {
      await notifier.resubmit();
    } on Object {
      if (mounted) setState(() => _busy = false);
      return say('Belum terkirim. Periksa koneksi, lalu coba lagi.');
    }
    if (!mounted) return;
    say('Toko diajukan lagi');
    context.go('/toko-saya/produk');
  }

  @override
  Widget build(BuildContext context) {
    final shop = ref.watch(ownShopProvider.select((s) => s.shop));
    if (shop == null) return const ShopUnavailablePage('Profil toko');
    return DiscardGuard(dirty: _dirty, child: _page(shop));
  }

  Widget _page(Shop shop) {
    return Scaffold(
      body: YbCollapsingTitle(
        title: 'Profil toko',
        back: true,
        child: SafeArea(
          bottom: false,
          child: YbGlassBottomLayout(
            // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
            body: Builder(
              builder: (context) => SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  8,
                  20,
                  ybScrollBottom(context, 20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    YbFormHeader(
                      title: 'Profil toko',
                      trailing: TextButton(
                        onPressed: () => context.push('/toko/${shop.id}'),
                        child: const Text('Lihat'),
                      ),
                    ),
                    const SizedBox(height: 14),
                    ShopFields(
                      key: _fields,
                      formKey: _form,
                      initial: shop,
                      onChanged: () => setState(() => _dirty = true),
                    ),
                  ],
                ),
              ),
            ),
            bar: BottomActionBar(
              form: true,
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _busy ? null : _save,
                    child: Text(
                      shop.status == ShopStatus.ditolak
                          ? 'Simpan dan ajukan lagi'
                          : 'Simpan profil',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Halaman toko yang dibuka sebelum data tokonya termuat.
class ShopUnavailablePage extends StatelessWidget {
  const ShopUnavailablePage(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: YbNightLayout(
      header: YbNightHeader(title: title),
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(20, 0, 20, ybScrollBottom(context)),
          children: const [ShopUnavailable()],
        ),
      ),
    ),
  );
}

/// T3 Daftar produk.
class ShopProductsPage extends ConsumerStatefulWidget {
  const ShopProductsPage({super.key});

  @override
  ConsumerState<ShopProductsPage> createState() => _ShopProductsPageState();
}

class _ShopProductsPageState extends ConsumerState<ShopProductsPage> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final own = ref.watch(ownShopProvider);
    final all = own.products;
    final shop = own.shop;
    // Setelah aktif, server menolak produk baru kalau batas paket tercapai.
    final full =
        shop != null &&
        shop.status == ShopStatus.aktif &&
        all.length >= shop.maxProducts;
    void add() => full
        ? ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Batas ${shop.maxProducts} produk di paketmu sudah tercapai.',
              ),
              action: SnackBarAction(
                label: 'Lihat paket',
                onPressed: () => context.push('/toko-saya/paket'),
              ),
            ),
          )
        : context.push('/toko-saya/produk/baru');
    final q = _search.text.trim().toLowerCase();
    final shown = [
      for (final p in all)
        if (q.isEmpty || p.name.toLowerCase().contains(q)) p,
    ];
    final waits = ref.watch(productWaitsProvider);

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Produk',
        back: false,
        trailing: all.isEmpty
            ? null
            : YbNightPill(
                icon: Icons.add_rounded,
                label: 'Tambah',
                onPressed: add,
              ),
        bottom: shop == null
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ShopNameLine(shop.name),
                  if (all.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    YbNightSearch(
                      controller: _search,
                      hint: 'Cari produk',
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                ],
              ),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 16, 20, ybScrollBottom(context)),
          children: [
            const ShopStanding(),
            const PlanReminder(),
            const _ShopSyncLine(),
            if (shop == null)
              const ShopUnavailable()
            else ...[
              _ShownCount(own: own),
              const SizedBox(height: 6),
              if (all.isEmpty)
                YbCourtEmpty(
                  title: 'Belum ada produk',
                  message: 'Tambah produk pertamamu.',
                  actionLabel: 'Tambah produk',
                  actionIcon: Icons.add_rounded,
                  onAction: add,
                )
              else if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Tidak ada produk yang cocok.',
                    textAlign: TextAlign.center,
                    style: YbText.body(color: YbColors.muted),
                  ),
                )
              else
                YbPagedGroup(
                  key: ValueKey(q),
                  flat: true,
                  items: shown,
                  itemBuilder: (p) => _ProductRow(
                    product: p,
                    wait: waits[p.id],
                    onStock: (inStock) {
                      ref
                          .read(ownShopProvider.notifier)
                          .setStock(p.id, inStock);
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            content: Text(
                              '${p.name} sekarang ${stockLabel(inStock, service: p.category.isService)}',
                            ),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                    },
                  ),
                ),
              const SizedBox(height: 22),
              const YbGroup(look: YbCardLook.edged, children: [ShopStatsRow()]),
            ],
          ],
        ),
      ),
    );
  }
}

/// Nama toko di bawah judul layar tab.
class ShopNameLine extends StatelessWidget {
  const ShopNameLine(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) => Text(
    name,
    textAlign: TextAlign.start,
    style: YbText.body(
      size: 13,
      weight: FontWeight.w600,
      color: YbColors.onNight,
    ),
  );
}

/// "4 dari 25 produk tampil", atau keadaan paketnya selama belum aktif.
class _ShownCount extends ConsumerWidget {
  const _ShownCount({required this.own});

  final OwnShopState own;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shop = own.shop!;
    final now = ref.watch(nowProvider)();
    final listed = shop.isListed(now);
    final summary = shopPlanSummary(own, now);
    final link = TextButton(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.only(left: 8),
        minimumSize: Size(0, ybMinTap),
      ),
      onPressed: () => shop.status == ShopStatus.menungguTinjauan
          ? context.push('/toko-saya/pengajuan')
          : openShopPlan(context, own, now),
      child: Text(switch (shop.status) {
        ShopStatus.menungguTinjauan || ShopStatus.ditolak => 'Lihat pengajuan',
        _ => 'Lihat paket',
      }),
    );
    return Row(
      children: [
        Expanded(
          child: listed
              ? Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text:
                            '${own.products.length.clamp(0, shop.maxProducts)}',
                        style: YbText.score(size: 44),
                      ),
                      TextSpan(
                        text: ' dari ${shop.maxProducts} produk tampil',
                        style: YbText.body(size: 14, color: YbColors.muted),
                      ),
                    ],
                  ),
                )
              : summary.needsAction
              ? YbStatusText(summary.text, tone: YbTagTone.warning, size: 15)
              : YbFitText(
                  summary.text,
                  style: YbText.body(size: 15, weight: FontWeight.w600),
                  minSize: 12,
                  maxLines: 4,
                ),
        ),
        // Teks yang sangat besar turun ke baris kedua, tidak meluber.
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180),
          child: link,
        ),
      ],
    );
  }
}

/// Satu produk: foto, nama, harga, dan sakelar stok yang bisa diganti
/// langsung dari daftar.
class _ProductRow extends StatelessWidget {
  const _ProductRow({
    required this.product,
    required this.wait,
    required this.onStock,
  });

  final Product product;
  final ({int count, bool ready})? wait;
  final ValueChanged<bool> onStock;

  @override
  Widget build(BuildContext context) {
    final p = product;
    // Di layar sempit sakelarnya turun, supaya nama produk tidak terjepit.
    final below = ybNarrow(context);
    final stock = _StockSwitch(
      product: p,
      labelBeside: below,
      onChanged: onStock,
    );
    return InkWell(
      onTap: () => context.push('/toko-saya/produk/${p.id}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox.square(
                dimension: below ? 64 : 84,
                child: ProductImage(product: p, thumb: true),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: YbText.display(size: 16),
                  ),
                  const SizedBox(height: 2),
                  Text(formatRupiah(p.price), style: YbText.score(size: 23)),
                  if (wait case final wait?) ...[
                    const SizedBox(height: 2),
                    YbStatusText(
                      '${wait.count} orang '
                      '${wait.ready ? 'belum dikabari' : 'menunggu'}',
                      tone: YbTagTone.warning,
                    ),
                  ],
                  if (below) ...[const SizedBox(height: 4), stock],
                ],
              ),
            ),
            if (!below) ...[const SizedBox(width: 10), stock],
          ],
        ),
      ),
    );
  }
}

/// Status kirim ke server (mode Supabase): hanya tampil kalau sedang
/// mengirim atau tertunda.
class _ShopSyncLine extends ConsumerWidget {
  const _ShopSyncLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(shopSyncStatusProvider);
    if (status == SyncStatus.tersimpan) return const SizedBox.shrink();
    final waiting = status == SyncStatus.mengirim;
    final error = ref.watch(shopSyncErrorProvider);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Icon(
            waiting ? Icons.cloud_upload_outlined : Icons.cloud_off_outlined,
            size: 16,
            color: YbColors.muted,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              waiting
                  ? 'Mengirim perubahan dan foto…'
                  : status == SyncStatus.ditolak && error != null
                  ? 'Ada perubahan yang belum tersimpan. $error'
                  : 'Perubahan tertunda. Periksa koneksi, lalu kirim lagi.',
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
          ),
          if (!waiting)
            TextButton(
              onPressed: ref.read(ownShopProvider.notifier).retry,
              child: const Text('Kirim lagi'),
            ),
        ],
      ),
    );
  }
}

/// Teks stok: "Tersedia", atau "Habis" ("Penuh" untuk jasa).
String stockLabel(bool inStock, {bool service = false}) => inStock
    ? 'Tersedia'
    : service
    ? 'Penuh'
    : 'Habis';

/// Sakelar stok di daftar produk, dengan teks keadaannya di bawah.
class _StockSwitch extends StatelessWidget {
  const _StockSwitch({
    required this.product,
    required this.onChanged,
    this.labelBeside = false,
  });

  final Product product;
  final ValueChanged<bool> onChanged;

  /// Tulisannya di kanan sakelar, bukan di bawahnya.
  final bool labelBeside;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final label = stockLabel(p.inStock, service: p.category.isService);
    final toggle = YbSwitch(value: p.inStock, onChanged: onChanged);
    final text = Text(
      label,
      style: YbText.body(
        size: 13,
        weight: FontWeight.w600,
        color: p.inStock ? YbColors.success : YbColors.muted,
      ),
    );
    return Semantics(
      label: 'Stok ${p.name}',
      value: label,
      toggled: p.inStock,
      enabled: true,
      excludeSemantics: true,
      onTap: () => onChanged(!p.inStock),
      // Tulisan di bawah sakelar juga bisa ditekan.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!p.inStock),
        child: labelBeside
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  toggle,
                  const SizedBox(width: 8),
                  Flexible(child: text),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [toggle, const SizedBox(height: 4), text],
              ),
      ),
    );
  }
}
