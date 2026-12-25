import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/tab_back.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/pages/manage_widgets.dart';
import '../../manage/state/manage_providers.dart' show SyncStatus;
import 'shop_form.dart';
import 'shop_plan_page.dart' show ShopPlanRow, ShopUnavailable, PlanReminder;
import 'shop_stats_page.dart' show ShopStatsRow;
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart' show ybWithText;
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/pull_down.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../moderation/pages/close_shop_page.dart' show ShopStanding;

/// Kerangka dua tab toko: Profil dan Produk.
class ShopShell extends StatelessWidget {
  const ShopShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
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

  void _save() {
    if (!_form.currentState!.validate()) return showFirstError(_form);
    final shop = ref.read(ownShopProvider).shop!;
    ref
        .read(ownShopProvider.notifier)
        .updateShop(_fields.currentState!.read(shop.id));
    // Halaman tetap terbuka setelah disimpan, jadi penjaganya dimatikan.
    setState(() => _dirty = false);
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Profil toko disimpan'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shop = ref.watch(ownShopProvider.select((s) => s.shop));
    if (shop == null) return const _ShopUnavailablePage('Profil toko');
    return DiscardGuard(dirty: _dirty, child: _page(shop));
  }

  Widget _page(Shop shop) {
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Profil toko',
          trailing: YbNightTextButton(
            label: 'Lihat',
            onPressed: () => context.push('/toko/${shop.id}'),
          ),
        ),
        body: YbGlassBottomLayout(
          // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
          body: Builder(
            builder: (context) => SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                16,
                ybScrollBottom(context, 20),
              ),
              child: ShopFields(
                key: _fields,
                formKey: _form,
                initial: shop,
                onChanged: () => setState(() => _dirty = true),
              ),
            ),
          ),
          bar: BottomActionBar(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: _save,
                  child: const Text('Simpan profil'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Halaman toko yang dibuka sebelum data tokonya termuat.
class _ShopUnavailablePage extends StatelessWidget {
  const _ShopUnavailablePage(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: YbNightLayout(
      header: YbNightHeader(title: title),
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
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
  GearCategory? _category;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(ownShopProvider.select((s) => s.products));
    final shop = ref.watch(ownShopProvider.select((s) => s.shop));
    // Setelah aktif, server menolak produk baru kalau batas paket tercapai.
    final full =
        shop != null &&
        shop.status == ShopStatus.aktif &&
        all.length >= shop.maxProducts;
    void add() => full
        ? ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Batas ${shop.maxProducts} produk di paketmu sudah tercapai. '
                'Hubungi tim YukBadmin untuk menambah batas.',
              ),
            ),
          )
        : context.push('/toko-saya/produk/baru');
    final q = _search.text.trim().toLowerCase();
    final used = [
      for (final c in GearCategory.values)
        if (all.any((p) => p.category == c)) c,
    ];
    // Produk terakhir di kategori itu baru saja dihapus atau dipindah.
    if (!used.contains(_category)) _category = null;
    final shown = all
        .where((p) => _category == null || p.category == _category)
        .where((p) => q.isEmpty || p.name.toLowerCase().contains(q))
        .toList();

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Produk',
        back: false,
        trailing: YbNightPill(
          icon: Icons.add_rounded,
          label: 'Tambah',
          onPressed: add,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
          children: [
            const ShopStanding(),
            const PlanReminder(),
            const YbGroup(
              look: YbCardLook.edged,
              children: [ShopPlanRow(), ShopStatsRow()],
            ),
            const _ShopSyncLine(),
            const SizedBox(height: 16),
            if (shop == null)
              const ShopUnavailable()
            else if (all.isEmpty)
              YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.inventory_2_outlined,
                title: 'Belum ada produk',
                message: 'Tambah produk pertamamu. Isi spesifikasinya supaya bisa disarankan ke pemain yang cocok.',
                actionLabel: 'Tambah produk',
                onAction: add,
              )
            else ...[
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                style: YbText.body(size: 15),
                decoration: InputDecoration(
                  hintText: 'Cari produk',
                  prefixIcon: Icon(Icons.search_rounded, color: YbColors.muted),
                  filled: true,
                  fillColor: YbColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(YbRadius.pill),
                    borderSide: BorderSide(color: YbColors.control),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(YbRadius.pill),
                    borderSide: BorderSide(color: YbColors.control),
                  ),
                ),
              ),
              // Hanya kategori yang memang ada produknya; satu kategori saja
              // tidak perlu disaring.
              if (used.length > 1) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    YbChoiceChip(
                      label: 'Semua',
                      selected: _category == null,
                      onTap: () => setState(() => _category = null),
                    ),
                    for (final c in used)
                      YbChoiceChip(
                        label: c.label,
                        selected: _category == c,
                        onTap: () => setState(() => _category = c),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 20),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Tidak ada produk yang cocok.',
                    textAlign: TextAlign.center,
                    style: YbText.body(color: YbColors.muted),
                  ),
                ),
              if (shown.isNotEmpty) ...[
                YbSectionTitle('${shown.length} produk'),
                const SizedBox(height: 10),
                YbPagedGroup(
                  key: ValueKey((_category, _search.text.trim().toLowerCase())),
                  items: shown,
                  itemBuilder: (p) {
                    // Stok paling sering berubah, jadi bisa diganti
                    // langsung dari daftar lewat sakelar. Di layar sempit
                    // sakelarnya turun, supaya nama produk tidak terjepit.
                    final below =
                        MediaQuery.sizeOf(context).width <
                        ybWithText(context, 340);
                    final stock = _StockSwitch(
                      product: p,
                      labelBeside: below,
                      onChanged: (inStock) {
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
                    );
                    return YbListRow(
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(YbRadius.md),
                        child: SizedBox(
                          width: 52,
                          height: 52,
                          child: ProductImage(product: p, thumb: true),
                        ),
                      ),
                      title: p.name,
                      subtitle: formatRupiah(p.price),
                      onTap: () => context.push('/toko-saya/produk/${p.id}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!below) stock,
                          _ProductMenu(product: p),
                        ],
                      ),
                      footer: below ? stock : null,
                    );
                  },
                ),
                const SizedBox(height: 10),
              ],
              Text(
                'Tekan produk untuk mengubahnya. Sakelar menandai produk '
                'tersedia atau habis.',
                style: YbText.label(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// T4 Tambah atau ubah produk.
class ProductFormPage extends ConsumerStatefulWidget {
  const ProductFormPage({super.key, this.productId});

  final String? productId;

  @override
  ConsumerState<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends ConsumerState<ProductFormPage> {
  final _form = GlobalKey<FormState>();
  late final Product? _original = widget.productId == null
      ? null
      : ref
            .read(ownShopProvider)
            .products
            .where((p) => p.id == widget.productId)
            .firstOrNull;
  late final _name = TextEditingController(text: _original?.name ?? '');
  late final _price = TextEditingController(
    text: _original == null ? '' : groupRupiah(_original.price),
  );
  late final _description = TextEditingController(
    text: _original?.description ?? '',
  );
  late var _category = _original?.category ?? GearCategory.raket;
  late var _inStock = _original?.inStock ?? true;
  late RacketWeight? _weight = _original?.racket?.weight;
  late RacketBalance? _balance = _original?.racket?.balance;
  late RacketFlex? _flex = _original?.racket?.flex;
  late final Set<int> _sizes = {...?_original?.shoeSizes};
  late StringType? _stringType = _original?.stringType;
  late List<String> _photos = _original?.photoPaths ?? const [];
  String? _specError;
  bool _dirty = false;

  /// Produknya sudah ditemukan, jadi [_original] dan kolomnya boleh dibuat.
  bool _ready = false;

  /// Mengubah pilihan di luar kolom teks; ikut dihitung sebagai perubahan.
  void _edit(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });

  @override
  void dispose() {
    if (_ready) {
      _name.dispose();
      _price.dispose();
      _description.dispose();
    }
    super.dispose();
  }

  String? _missingSpec() => switch (_category) {
    GearCategory.raket
        when _weight == null || _balance == null || _flex == null =>
      'Lengkapi berat, titik berat, dan kelenturan raket.',
    GearCategory.sepatu when _sizes.isEmpty =>
      'Pilih minimal satu ukuran yang tersedia.',
    GearCategory.senar when _stringType == null => 'Pilih jenis senar.',
    _ => null,
  };

  void _save() {
    final valid = _form.currentState!.validate();
    setState(() => _specError = _missingSpec());
    if (!valid || _specError != null) return showFirstError(_form);
    final sizes = _sizes.toList()..sort();
    ref
        .read(ownShopProvider.notifier)
        .saveProduct(
          Product(
            id: _original?.id ?? '',
            shopId: ref.read(ownShopProvider).shop!.id,
            name: _name.text.trim(),
            category: _category,
            price: parseRupiah(_price.text)!,
            inStock: _inStock,
            description: _description.text.trim(),
            racket: _category == GearCategory.raket
                ? RacketSpec(weight: _weight!, balance: _balance!, flex: _flex!)
                : null,
            shoeSizes: _category == GearCategory.sepatu ? sizes : const [],
            stringType: _category == GearCategory.senar ? _stringType : null,
            photoPaths: _photos,
          ),
        );
    context.pop();
  }

  Future<void> _delete() async {
    final ok = await confirmDestructive(
      context,
      title: 'Hapus ${_original!.name}?',
      message:
          'Produk ini hilang dari tab Perlengkapan dan saran untuk pemain.',
      confirmLabel: 'Hapus',
    );
    if (!ok || !mounted) return;
    ref.read(ownShopProvider.notifier).removeProduct(_original.id);
    context.pop();
  }

  Widget _chips<T>(
    List<T> values,
    String Function(T) label,
    T? selected,
    ValueChanged<T> onTap,
  ) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final v in values)
        YbChoiceChip(
          label: label(v),
          selected: selected == v,
          // Menekan pilihan yang sudah aktif bukan perubahan.
          onTap: () {
            if (selected != v) _edit(() => onTap(v));
          },
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      final own = ref.watch(ownShopProvider);
      final id = widget.productId;
      if (own.shop == null) {
        return _ShopUnavailablePage(
          id == null ? 'Tambah produk' : 'Ubah produk',
        );
      }
      if (id != null && !own.products.any((p) => p.id == id)) {
        return const _ProductGone();
      }
      _ready = true;
    }
    return DiscardGuard(dirty: _dirty, child: _page());
  }

  Widget _page() {
    final editing = _original != null;
    return Scaffold(
      body: YbCollapsingTitle(
        title: editing ? 'Ubah produk' : 'Tambah produk',
        back: true,
        child: SafeArea(
          bottom: false,
          child: YbGlassBottomLayout(
            // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
            body: Builder(
              builder: (context) => Form(
                key: _form,
                onChanged: () => _edit(() {}),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    ybScrollBottom(context, 20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      YbFormHeader(
                        title: editing ? 'Ubah produk' : 'Tambah produk',
                        trailing: editing
                            ? YbDeleteButton(
                                tooltip: 'Hapus produk',
                                onPressed: _delete,
                              )
                            : null,
                      ),
                      const SizedBox(height: 20),
                      LabeledField(
                        label: 'Foto produk',
                        optional: true,
                        helper:
                            'Maksimal ${Product.maxPhotos} foto. Foto '
                            'pertama jadi foto utama di Perlengkapan; tekan foto '
                            'lain untuk menjadikannya utama. Tanpa foto, gambar '
                            'contoh sesuai kategori yang dipakai.',
                        child: PhotoStrip(
                          paths: _photos,
                          max: Product.maxPhotos,
                          addTitle: 'Tambah foto produk',
                          removeMessage:
                              'Foto tidak lagi tampil di halaman produk.',
                          coverLabel: 'Utama',
                          onChanged: (paths) => _edit(() => _photos = paths),
                        ),
                      ),
                      LabeledField(
                        label: 'Nama produk',
                        child: TextFormField(
                          controller: _name,
                          textCapitalization: TextCapitalization.words,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(80),
                          ],
                          decoration: const InputDecoration(
                            hintText: 'Misal: Raket Falcon 80',
                          ),
                          autovalidateMode:
                              AutovalidateMode.onUserInteractionIfError,
                          validator: (v) => (v ?? '').trim().length < 3
                              ? 'Isi nama produk.'
                              : null,
                        ),
                      ),
                      LabeledField(
                        label: 'Harga',
                        child: TextFormField(
                          controller: _price,
                          keyboardType: TextInputType.number,
                          inputFormatters: [RupiahInputFormatter()],
                          decoration: rupiahDecoration(
                            hint: 'Misal: 1.250.000',
                          ),
                          autovalidateMode:
                              AutovalidateMode.onUserInteractionIfError,
                          validator: (v) {
                            final price = parseRupiah(v ?? '');
                            if (price == null || price == 0) {
                              return _category.isService
                                  ? 'Isi harga jasa.'
                                  : 'Isi harga produk.';
                            }
                            if (price > 100000000) {
                              return 'Harga terlalu besar, cek lagi.';
                            }
                            return null;
                          },
                        ),
                      ),
                      const FieldLabel('Kategori'),
                      const SizedBox(height: 8),
                      _chips(GearCategory.values, (c) => c.label, _category, (
                        c,
                      ) {
                        _category = c;
                        _specError = null;
                      }),
                      const SizedBox(height: 18),
                      if (_category == GearCategory.raket) ...[
                        const FieldLabel('Berat'),
                        const SizedBox(height: 8),
                        _chips(
                          RacketWeight.values,
                          (w) => '${w.label} · ${w.grams}',
                          _weight,
                          (w) => _weight = w,
                        ),
                        const SizedBox(height: 14),
                        const FieldLabel('Titik berat'),
                        const SizedBox(height: 8),
                        _chips(
                          RacketBalance.values,
                          (b) => b.label,
                          _balance,
                          (b) => _balance = b,
                        ),
                        const SizedBox(height: 14),
                        const FieldLabel('Kelenturan batang'),
                        const SizedBox(height: 8),
                        _chips(
                          RacketFlex.values,
                          (f) => f.label,
                          _flex,
                          (f) => _flex = f,
                        ),
                      ],
                      if (_category == GearCategory.sepatu) ...[
                        const FieldLabel('Ukuran tersedia (EU)'),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (var size = 35; size <= 47; size++)
                              YbChoiceChip(
                                round: true,
                                label: '$size',
                                selected: _sizes.contains(size),
                                onTap: () => _edit(() {
                                  if (!_sizes.add(size)) _sizes.remove(size);
                                }),
                              ),
                          ],
                        ),
                      ],
                      if (_category == GearCategory.senar) ...[
                        const FieldLabel('Jenis senar'),
                        const SizedBox(height: 8),
                        _chips(
                          StringType.values,
                          (t) => t.label,
                          _stringType,
                          (t) => _stringType = t,
                        ),
                      ],
                      if (_category == GearCategory.lainnya)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Tulis jenis barangnya di nama produk, misalnya '
                            '"Grommet mata itik isi 10".',
                            style: YbText.label(),
                          ),
                        ),
                      if (_category.hasSpec)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Spesifikasi dipakai untuk menyarankan produk ke pemain yang cocok.',
                            style: YbText.label(),
                          ),
                        ),
                      if (_specError != null) FieldError(_specError!),
                      const SizedBox(height: 18),
                      LabeledField(
                        label: 'Deskripsi',
                        optional: true,
                        child: TextFormField(
                          controller: _description,
                          minLines: 2,
                          maxLines: 5,
                          maxLength: 300,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            hintText: _category.isService
                                ? 'Pasang senar sampai 28 lbs, selesai 1 jam.'
                                : 'Ringan, cocok untuk gaya main seimbang.',
                          ),
                        ),
                      ),
                      FieldLabel(
                        _category.isService ? 'Ketersediaan' : 'Status stok',
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          YbChoiceChip(
                            label: 'Tersedia',
                            selected: _inStock,
                            onTap: () {
                              if (!_inStock) _edit(() => _inStock = true);
                            },
                          ),
                          YbChoiceChip(
                            label: _category.isService ? 'Penuh' : 'Habis',
                            selected: !_inStock,
                            onTap: () {
                              if (_inStock) _edit(() => _inStock = false);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            bar: BottomActionBar(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _save,
                    child: const Text('Simpan produk'),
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

/// Produk yang mau diubah sudah tidak ada di daftar toko.
class _ProductGone extends StatelessWidget {
  const _ProductGone();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: YbNightLayout(
      header: const YbNightHeader(title: 'Ubah produk'),
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
          children: [
            YbEmptyState(
              look: YbCardLook.edged,
              icon: Icons.search_off_rounded,
              title: 'Produk tidak ditemukan',
              message: 'Produk ini sudah tidak ada di daftar produkmu.',
              actionLabel: 'Kembali',
              onAction: () => Navigator.of(context).maybePop(),
            ),
          ],
        ),
      ),
    ),
  );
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

/// Tombol titik tiga di tiap baris produk, supaya terlihat bahwa produk bisa diubah
/// dan dihapus.
class _ProductMenu extends ConsumerWidget {
  const _ProductMenu({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> delete() async {
      final ok = await confirmDestructive(
        context,
        title: 'Hapus ${product.name}?',
        message:
            'Produk ini hilang dari tab Perlengkapan dan saran untuk pemain.',
        confirmLabel: 'Hapus',
      );
      if (!ok || !context.mounted) return;
      ref.read(ownShopProvider.notifier).removeProduct(product.id);
    }

    // Tepi kanan menu lurus dengan tombolnya. Lebarnya harus pasti, karena
    // menu yang keluar layar didorong Flutter sampai menempel di tepi.
    final width = math.min(
      ybWithText(context, 180),
      MediaQuery.sizeOf(context).width - 64,
    );

    Widget item(String label, Color color, VoidCallback onPressed) =>
        MenuItemButton(
          onPressed: onPressed,
          style: MenuItemButton.styleFrom(
            minimumSize: Size(width, ybMinTap),
            maximumSize: Size(width, double.infinity),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            foregroundColor: color,
          ),
          child: Text(label, style: YbText.body(size: 16, color: color)),
        );

    return MenuAnchor(
      alignmentOffset: Offset(-width, 4),
      style: ybPullDownMenuStyle().copyWith(
        alignment: AlignmentDirectional.bottomEnd,
      ),
      // Di atas bilah tab dan pesan bawah, bukan di baliknya.
      useRootOverlay: true,
      menuChildren: [
        item(
          'Ubah produk',
          YbColors.ink,
          () => context.push('/toko-saya/produk/${product.id}'),
        ),
        ybPullDownDivider(),
        item('Hapus produk', YbColors.error, delete),
      ],
      builder: (context, controller, _) => IconButton(
        tooltip: 'Ubah atau hapus ${product.name}',
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        icon: Icon(ybMoreIcon, color: YbColors.muted),
      ),
    );
  }
}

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
        size: 12,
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
                children: [toggle, const SizedBox(height: 2), text],
              ),
      ),
    );
  }
}
