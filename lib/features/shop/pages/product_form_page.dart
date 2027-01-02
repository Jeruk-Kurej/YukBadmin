import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/action_sheet.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/pages/manage_widgets.dart';
import 'shop_pages.dart' show ShopUnavailablePage, stockLabel;

/// T4 Tambah atau ubah produk. Di atas ada gambaran kartunya di Perlengkapan,
/// yang ikut berubah selagi diisi.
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

  Future<void> _addPhoto() async {
    final change = await changePhoto(context, ref, title: 'Tambah foto produk');
    final path = change?.path;
    if (path != null && mounted) _edit(() => _photos = [..._photos, path]);
  }

  Future<void> _photoMenu(int i) async {
    final choice = await showYbActionSheet<String>(
      context,
      title: 'Foto ${i + 1}',
      message: i == 0
          ? 'Ini foto utama di Perlengkapan.'
          : 'Foto utama tampil paling depan di Perlengkapan.',
      actions: [
        (label: 'Lihat foto', icon: Icons.visibility_outlined, value: 'lihat'),
        if (i > 0)
          (
            label: 'Jadikan foto utama',
            icon: Icons.star_outline_rounded,
            value: 'utama',
          ),
        (label: 'Hapus foto', icon: YbDeleteButton.icon, value: 'hapus'),
      ],
      destructiveValue: 'hapus',
    );
    if (!mounted) return;
    switch (choice) {
      case 'lihat':
        await showPhotoViewer(context, _photos, initialIndex: i);
      case 'utama':
        _edit(() => _photos = [_photos[i], ..._photos]..removeAt(i + 1));
      case 'hapus':
        final ok = await confirmDestructive(
          context,
          title: 'Hapus foto ini?',
          message: 'Foto tidak lagi tampil di halaman produk.',
          confirmLabel: 'Hapus foto',
        );
        if (ok && mounted) _edit(() => _photos = [..._photos]..removeAt(i));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      final own = ref.watch(ownShopProvider);
      final id = widget.productId;
      if (own.shop == null) {
        return ShopUnavailablePage(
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
    final title = editing ? 'Ubah produk' : 'Tambah produk';
    Widget inset(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: child,
    );
    return Scaffold(
      body: YbCollapsingTitle(
        title: title,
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
                    0,
                    8,
                    0,
                    ybScrollBottom(context, 20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      inset(
                        YbFormHeader(
                          title: title,
                          trailing: editing
                              ? YbDeleteButton(
                                  tooltip: 'Hapus produk',
                                  onPressed: _delete,
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _Preview(
                        photo: _photos.firstOrNull,
                        name: _name.text.trim(),
                        price: parseRupiah(_price.text) ?? 0,
                        inStock: _inStock,
                        service: _category.isService,
                        onTap: _photos.isEmpty
                            ? _addPhoto
                            : () => showPhotoViewer(context, _photos),
                      ),
                      const SizedBox(height: 12),
                      inset(
                        _PhotoBoxes(
                          paths: _photos,
                          onAdd: _addPhoto,
                          onPhoto: _photoMenu,
                        ),
                      ),
                      const SizedBox(height: 24),
                      inset(_info()),
                      if (_category.hasSpec) ...[
                        const SizedBox(height: 26),
                        ColoredBox(
                          color: YbColors.surface,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
                            child: _spec(),
                          ),
                        ),
                        const SizedBox(height: 22),
                      ] else
                        const SizedBox(height: 26),
                      inset(_details()),
                    ],
                  ),
                ),
              ),
            ),
            bar: BottomActionBar(
              form: true,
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

  Widget _info() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Title('Info produk'),
      const SizedBox(height: 10),
      LabeledField(
        label: 'Nama produk',
        child: TextFormField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          inputFormatters: [LengthLimitingTextInputFormatter(80)],
          decoration: InputDecoration(
            hintText: _category.isService
                ? 'Misal: Pasang senar'
                : 'Misal: Raket Falcon 80',
          ),
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          validator: (v) =>
              (v ?? '').trim().length < 3 ? 'Isi nama produk.' : null,
        ),
      ),
      LabeledField(
        label: 'Harga',
        child: TextFormField(
          controller: _price,
          keyboardType: TextInputType.number,
          inputFormatters: [RupiahInputFormatter()],
          decoration: rupiahDecoration(hint: 'Misal: 1.250.000'),
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          validator: (v) {
            final price = parseRupiah(v ?? '');
            if (price == null || price == 0) {
              return _category.isService
                  ? 'Isi harga jasa.'
                  : 'Isi harga produk.';
            }
            if (price > 100000000) return 'Harga terlalu besar, cek lagi.';
            return null;
          },
        ),
      ),
      const FieldLabel('Kategori'),
      const SizedBox(height: 10),
      OptionBoxes<GearCategory>(
        perRow: 4,
        values: GearCategory.values,
        label: (c) => (c.label, null),
        selected: {_category},
        onTap: (c) {
          if (c == _category) return;
          _edit(() {
            _category = c;
            _specError = null;
          });
        },
      ),
      if (_category == GearCategory.lainnya)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Tulis jenis barangnya di nama produk.',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
        ),
    ],
  );

  /// Karakter yang dipakai untuk saran produk; ikut kategorinya.
  Widget _spec() {
    Widget choices<T>(
      String label,
      List<T> values,
      (String, String?) Function(T) text,
      T? selected,
      ValueChanged<T> onTap, {
      int perRow = 3,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(label),
        const SizedBox(height: 8),
        OptionBoxes<T>(
          perRow: perRow,
          values: values,
          label: text,
          selected: {?selected},
          onTap: (v) {
            // Menekan pilihan yang sudah aktif bukan perubahan.
            if (v != selected) _edit(() => onTap(v));
          },
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _Title(switch (_category) {
                GearCategory.sepatu => 'Ukuran tersedia (EU)',
                GearCategory.senar => 'Karakter senar',
                _ => 'Karakter raket',
              }),
            ),
            if (_category == GearCategory.sepatu && _sizes.isNotEmpty)
              Text(
                '${_sizes.length} dipilih',
                style: YbText.body(size: 14, color: YbColors.muted),
              ),
          ],
        ),
        const SizedBox(height: 14),
        ...switch (_category) {
          GearCategory.raket => [
            choices(
              'Berat',
              RacketWeight.values,
              (w) => (w.label, w.grams),
              _weight,
              (w) => _weight = w,
            ),
            const SizedBox(height: 16),
            choices(
              'Titik berat',
              RacketBalance.values,
              (b) => _twoLines(b.label, ' di kepala'),
              _balance,
              (b) => _balance = b,
            ),
            const SizedBox(height: 16),
            choices(
              'Kelenturan batang',
              RacketFlex.values,
              (f) => (f.label, null),
              _flex,
              (f) => _flex = f,
            ),
          ],
          GearCategory.sepatu => [
            OptionBoxes<int>(
              perRow: 5,
              values: [for (var size = 35; size <= 47; size++) size],
              label: (s) => ('$s', null),
              selected: _sizes,
              onTap: (size) => _edit(() {
                if (!_sizes.add(size)) _sizes.remove(size);
              }),
            ),
          ],
          _ => [
            choices(
              'Jenis senar',
              StringType.values,
              (t) => _twoLines(t.label, ', '),
              _stringType,
              (t) => _stringType = t,
              perRow: 2,
            ),
          ],
        },
        const SizedBox(height: 12),
        Text(
          'Untuk saran produk ke pemain.',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
        if (_specError case final error?) FieldError(error),
      ],
    );
  }

  Widget _details() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Title(_category.isService ? 'Keterangan' : 'Keterangan dan stok'),
      const SizedBox(height: 10),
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
      FieldLabel(_category.isService ? 'Ketersediaan' : 'Status stok'),
      const SizedBox(height: 8),
      YbSegmented<bool>(
        options: [
          for (final v in const [true, false])
            (v, stockLabel(v, service: _category.isService), null),
        ],
        selected: _inStock,
        onChanged: (v) {
          if (v != _inStock) _edit(() => _inStock = v);
        },
      ),
    ],
  );
}

/// "Ringan di kepala" menjadi dua baris: "Ringan" lalu "di kepala".
(String, String?) _twoLines(String label, String cut) {
  final at = label.indexOf(cut);
  if (at < 0) return (label, null);
  final rest = label.substring(at).replaceFirst(',', '').trim();
  return (label.substring(0, at), rest);
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: YbText.display(size: 20)),
  );
}

/// Gambaran produk di Perlengkapan. Selama belum ada foto, seluruh bidangnya
/// tombol untuk menambahkannya.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.photo,
    required this.name,
    required this.price,
    required this.inStock,
    required this.service,
    required this.onTap,
  });

  final String? photo;
  final String name;
  final int price;
  final bool inStock;
  final bool service;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final empty = photo == null;
    final ink = empty ? YbColors.muted : Colors.white;
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name.isEmpty ? 'Nama produk' : name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: YbText.display(
            size: 22,
            color: empty && name.isNotEmpty ? YbColors.ink : ink,
          ),
        ),
        YbFitText(
          formatRupiah(price),
          minSize: 24,
          style: YbText.score(
            size: 36,
            color: !empty
                ? YbColors.accent
                : price > 0
                ? YbColors.ink
                : ink,
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      label: empty
          ? 'Tambah foto utama'
          : 'Begini di Perlengkapan: ${name.isEmpty ? 'tanpa nama' : name}, '
                '${formatRupiah(price)}. Tekan untuk melihat fotonya.',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: empty ? YbColors.primarySoft : YbColors.night,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 264),
            child: empty
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(20, 44, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 46,
                          color: YbColors.primary,
                        ),
                        Text(
                          'Tambah foto utama',
                          textAlign: TextAlign.center,
                          style: YbText.display(
                            size: 17,
                            color: YbColors.primary,
                          ),
                        ),
                        Text(
                          'Galeri atau kamera',
                          textAlign: TextAlign.center,
                          style: YbText.body(size: 13, color: YbColors.pending),
                        ),
                        const SizedBox(height: 40),
                        texts,
                      ],
                    ),
                  )
                : Stack(
                    children: [
                      Positioned.fill(
                        child: YbPhoto(
                          path: photo,
                          fallback: const PhotoPlaceholder(
                            icon: Icons.broken_image_outlined,
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                YbColors.onAccent.withValues(alpha: 0),
                                YbColors.onAccent.withValues(alpha: 0.95),
                              ],
                              stops: const [0.42, 0.88],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 232),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: YbColors.onAccent.withValues(
                                    alpha: 0.8,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    YbRadius.pill,
                                  ),
                                ),
                                child: Text(
                                  'Begini di Perlengkapan',
                                  style: YbText.body(
                                    size: 12.5,
                                    weight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Expanded(child: texts),
                                  const SizedBox(width: 12),
                                  YbTag(
                                    stockLabel(inStock, service: service),
                                    tone: inStock
                                        ? YbTagTone.success
                                        : YbTagTone.neutral,
                                  ),
                                ],
                              ),
                            ],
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

/// Lima tempat foto. Yang terisi bisa dijadikan utama atau dihapus.
class _PhotoBoxes extends StatelessWidget {
  const _PhotoBoxes({
    required this.paths,
    required this.onAdd,
    required this.onPhoto,
  });

  final List<String> paths;
  final VoidCallback onAdd;
  final ValueChanged<int> onPhoto;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        spacing: 8,
        children: [
          for (var i = 0; i < Product.maxPhotos; i++) Expanded(child: _box(i)),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        'Maksimal ${Product.maxPhotos}. Yang pertama jadi foto utama.',
        style: YbText.body(size: 13, color: YbColors.muted),
      ),
    ],
  );

  Widget _box(int i) {
    final filled = i < paths.length;
    final onTap = filled ? () => onPhoto(i) : onAdd;
    final radius = BorderRadius.circular(10);
    return Semantics(
      button: true,
      label: filled
          ? 'Foto ${i + 1}${i == 0 ? ', utama' : ''}'
          : 'Tambah foto ${i + 1}',
      excludeSemantics: true,
      onTap: onTap,
      child: Container(
        height: 62,
        foregroundDecoration: BoxDecoration(
          borderRadius: radius,
          border: filled && i == 0
              ? Border.all(color: YbColors.primary, width: 2.5)
              : filled
              ? null
              : Border.all(color: YbColors.control),
        ),
        child: Material(
          color: YbColors.surface,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: filled
                ? SizedBox.expand(
                    child: YbPhoto(
                      path: paths[i],
                      thumb: true,
                      fallback: const PhotoPlaceholder(
                        icon: Icons.broken_image_outlined,
                      ),
                    ),
                  )
                : Icon(Icons.add_rounded, size: 24, color: YbColors.primary),
          ),
        ),
      ),
    );
  }
}

/// Pilihan berbentuk kotak sama lebar, [perRow] sebaris. Di layar sempit
/// berhuruf besar barisnya dipecah supaya tulisannya tetap terbaca.
class OptionBoxes<T> extends StatelessWidget {
  const OptionBoxes({
    super.key,
    required this.values,
    required this.label,
    required this.selected,
    required this.onTap,
    this.perRow = 3,
  });

  final List<T> values;

  /// Tulisan utama dan baris kecil di bawahnya.
  final (String, String?) Function(T) label;
  final Set<T> selected;
  final ValueChanged<T> onTap;
  final int perRow;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 8.0;
      var columns = perRow;
      if (ybNarrow(context)) {
        columns = switch (perRow) {
          4 => 2,
          5 => 4,
          3 when values.any((v) => label(v).$2 != null) => 2,
          _ => perRow,
        };
      }
      final width = (box.maxWidth - gap * (columns - 1)) / columns;
      final twoLines = values.any((v) => label(v).$2 != null);
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final v in values)
            SizedBox(
              // Pembulatan lebar tidak boleh menjatuhkan kotak terakhir.
              width: width - 0.01,
              child: _box(context, v, twoLines),
            ),
        ],
      );
    },
  );

  Widget _box(BuildContext context, T value, bool twoLines) {
    final on = selected.contains(value);
    final (title, detail) = label(value);
    final ink = on ? YbColors.accent : YbColors.ink;
    return Semantics(
      button: true,
      selected: on,
      label: detail == null ? title : '$title, $detail',
      excludeSemantics: true,
      onTap: () => onTap(value),
      child: Material(
        color: on ? YbBrand.chipNight : YbColors.quiet,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onTap(value),
          child: Container(
            constraints: BoxConstraints(
              minHeight: twoLines
                  ? MediaQuery.textScalerOf(context).scale(14) * 2.6 + 18
                  : ybMinTap,
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    style: YbText.body(
                      size: twoLines ? 14 : 13,
                      weight: twoLines ? FontWeight.w700 : FontWeight.w600,
                      color: ink,
                    ),
                  ),
                ),
                if (detail != null)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      detail,
                      style: YbText.body(
                        size: 12,
                        color: on ? YbBrand.nightMuted : YbColors.muted,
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

/// Produk yang mau diubah sudah tidak ada di daftar toko.
class _ProductGone extends StatelessWidget {
  const _ProductGone();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: YbNightLayout(
      header: const YbNightHeader(title: 'Ubah produk'),
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(20, 0, 20, ybScrollBottom(context)),
          children: [
            YbEmptyState(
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
