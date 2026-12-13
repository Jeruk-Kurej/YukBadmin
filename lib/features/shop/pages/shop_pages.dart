import 'package:flutter/cupertino.dart' show CupertinoIcons, CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/pages/manage_widgets.dart';
import '../../manage/state/manage_providers.dart' show SyncStatus;
import 'shop_form.dart';
import 'shop_plan_page.dart' show ShopPlanRow, TrialReminder;
import 'shop_stats_page.dart' show ShopStatsRow;
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/photo.dart';

/// Kerangka dua tab toko: Profil dan Produk.
class ShopShell extends StatelessWidget {
  const ShopShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    // Ikon gaya SF Symbols: garis saat tidak aktif, isi saat aktif.
    const tabs = [
      (CupertinoIcons.cube_box, CupertinoIcons.cube_box_fill, 'Produk'),
      (
        CupertinoIcons.person_crop_circle,
        CupertinoIcons.person_crop_circle_fill,
        'Akun',
      ),
    ];
    return Scaffold(
      // Tab bar mengambang: isi tetap terlihat di balik kacanya.
      extendBody: true,
      body: shell,
      bottomNavigationBar: YbTabBar(
        tabs: tabs,
        currentIndex: shell.currentIndex,
        onTap: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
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

  void _save() {
    if (!_form.currentState!.validate()) return;
    final shop = ref.read(ownShopProvider).shop!;
    ref
        .read(ownShopProvider.notifier)
        .updateShop(_fields.currentState!.read(shop.id));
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
    if (shop == null) return const SizedBox.shrink();
    return Scaffold(
      body: YbCollapsingTitle(
        title: 'Profil toko',
        back: true,
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              PageHeader(
                title: 'Profil toko',
                trailing: TextButton(
                  onPressed: () => context.push('/toko/${shop.id}'),
                  child: const Text('Lihat'),
                ),
              ),
              const SizedBox(height: 16),
              ShopFields(key: _fields, formKey: _form, initial: shop),
              FilledButton(
                onPressed: _save,
                child: const Text('Simpan profil'),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
    final shown = all
        .where((p) => _category == null || p.category == _category)
        .where((p) => q.isEmpty || p.name.toLowerCase().contains(q))
        .toList();

    return YbCollapsingTitle(
      title: 'Produk',
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 12, 16, ybScrollBottom(context)),
          children: [
            YbPageTitle(
              'Produk',
              trailing: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: YbColors.surface,
                  foregroundColor: YbColors.ink,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                onPressed: add,
                icon: const Icon(Icons.add_rounded, size: 20),
                label: const Text('Tambah'),
              ),
            ),
            const SizedBox(height: 16),
            const TrialReminder(),
            const YbGroup(
              look: YbCardLook.edged,
              children: [ShopPlanRow(), ShopStatsRow()],
            ),
            const _ShopSyncLine(),
            const SizedBox(height: 16),
            if (all.isEmpty)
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
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(YbRadius.pill),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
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
                  for (final c in GearCategory.values)
                    YbChoiceChip(
                      label: c.label,
                      selected: _category == c,
                      onTap: () => setState(() => _category = c),
                    ),
                ],
              ),
              const SizedBox(height: 12),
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
                  items: shown,
                  itemBuilder: (p) => YbListRow(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(YbRadius.md),
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: ProductImage(product: p),
                      ),
                    ),
                    title: p.name,
                    subtitle: formatRupiah(p.price),
                    onTap: () => context.push('/toko-saya/produk/${p.id}'),
                    // Stok paling sering berubah, jadi bisa diganti
                    // langsung dari daftar lewat sakelar.
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _StockSwitch(
                          product: p,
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
                        ),
                        _ProductMenu(product: p),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Text(
                'Ketuk produk untuk mengubahnya, atau ⋮ untuk ubah dan hapus. '
                'Sakelar menandai produk tersedia atau habis.',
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

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _description.dispose();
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
    if (!valid || _specError != null) return;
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
          onTap: () => onTap(v),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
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
                            ? IconButton(
                                tooltip: 'Hapus produk',
                                onPressed: _delete,
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: YbColors.error,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(height: 20),
                      LabeledField(
                        label: 'Foto produk',
                        helper:
                            'Opsional, maksimal ${Product.maxPhotos} foto. Foto '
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
                          onChanged: (paths) => setState(() => _photos = paths),
                        ),
                      ),
                      LabeledField(
                        label: 'Nama produk',
                        child: TextFormField(
                          controller: _name,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            hintText: 'Misal: Raket Falcon 80',
                          ),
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
                          decoration: const InputDecoration(
                            prefixText: 'Rp ',
                            hintText: 'Misal: 1250000',
                          ),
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
                      Text('Kategori', style: YbText.label()),
                      const SizedBox(height: 8),
                      _chips(
                        GearCategory.values,
                        (c) => c.label,
                        _category,
                        (c) => setState(() {
                          _category = c;
                          _specError = null;
                        }),
                      ),
                      const SizedBox(height: 18),
                      if (_category == GearCategory.raket) ...[
                        Text('Berat', style: YbText.label()),
                        const SizedBox(height: 8),
                        _chips(
                          RacketWeight.values,
                          (w) => '${w.label} · ${w.grams}',
                          _weight,
                          (w) => setState(() => _weight = w),
                        ),
                        const SizedBox(height: 14),
                        Text('Titik berat', style: YbText.label()),
                        const SizedBox(height: 8),
                        _chips(
                          RacketBalance.values,
                          (b) => b.label,
                          _balance,
                          (b) => setState(() => _balance = b),
                        ),
                        const SizedBox(height: 14),
                        Text('Kelenturan batang', style: YbText.label()),
                        const SizedBox(height: 8),
                        _chips(
                          RacketFlex.values,
                          (f) => f.label,
                          _flex,
                          (f) => setState(() => _flex = f),
                        ),
                      ],
                      if (_category == GearCategory.sepatu) ...[
                        Text('Ukuran tersedia (EU)', style: YbText.label()),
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
                                onTap: () => setState(() {
                                  if (!_sizes.add(size)) _sizes.remove(size);
                                }),
                              ),
                          ],
                        ),
                      ],
                      if (_category == GearCategory.senar) ...[
                        Text('Jenis senar', style: YbText.label()),
                        const SizedBox(height: 8),
                        _chips(
                          StringType.values,
                          (t) => t.label,
                          _stringType,
                          (t) => setState(() => _stringType = t),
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
                      Text(
                        _category.isService ? 'Ketersediaan' : 'Status stok',
                        style: YbText.label(),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          YbChoiceChip(
                            icon: Icons.check,
                            label: _category.isService ? 'Tersedia' : 'Ready',
                            selected: _inStock,
                            onTap: () => setState(() => _inStock = true),
                          ),
                          YbChoiceChip(
                            label: _category.isService ? 'Penuh' : 'Habis',
                            selected: !_inStock,
                            onTap: () => setState(() => _inStock = false),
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

/// Status kirim ke server (mode Supabase): hanya tampil kalau sedang
/// mengirim atau tertunda.
class _ShopSyncLine extends ConsumerWidget {
  const _ShopSyncLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(shopSyncStatusProvider);
    if (status == SyncStatus.tersimpan) return const SizedBox.shrink();
    final waiting = status == SyncStatus.mengirim;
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
                  : 'Perubahan tertunda. Dikirim lagi saat ada koneksi.',
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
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
/// Tombol ⋮ di tiap baris produk, supaya terlihat bahwa produk bisa diubah
/// dan dihapus.
class _ProductMenu extends ConsumerWidget {
  const _ProductMenu({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<bool>(
      tooltip: 'Ubah atau hapus ${product.name}',
      icon: Icon(Icons.more_vert_rounded, color: YbColors.muted),
      padding: EdgeInsets.zero,
      onSelected: (delete) async {
        if (!delete) {
          context.push('/toko-saya/produk/${product.id}');
          return;
        }
        final ok = await confirmDestructive(
          context,
          title: 'Hapus ${product.name}?',
          message:
              'Produk ini hilang dari tab Perlengkapan dan saran untuk pemain.',
          confirmLabel: 'Hapus',
        );
        if (!ok || !context.mounted) return;
        ref.read(ownShopProvider.notifier).removeProduct(product.id);
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: false, child: Text('Ubah produk')),
        PopupMenuItem(
          value: true,
          child: Text(
            'Hapus produk',
            style: YbText.body(color: YbColors.error),
          ),
        ),
      ],
    );
  }
}

class _StockSwitch extends StatelessWidget {
  const _StockSwitch({required this.product, required this.onChanged});

  final Product product;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final label = stockLabel(p.inStock, service: p.category.isService);
    return Semantics(
      label: 'Stok ${p.name}',
      value: label,
      toggled: p.inStock,
      excludeSemantics: true,
      onTap: () => onChanged(!p.inStock),
      // Tulisan di bawah sakelar juga bisa ditekan.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!p.inStock),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoSwitch(
              value: p.inStock,
              activeTrackColor: YbColors.success,
              inactiveTrackColor: YbColors.ink.withValues(alpha: 0.16),
              thumbColor: Colors.white,
              onChanged: onChanged,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: YbText.body(
                size: 12,
                weight: FontWeight.w600,
                color: p.inStock ? YbColors.success : YbColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
