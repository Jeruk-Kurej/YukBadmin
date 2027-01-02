import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/date_picker.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/data/manage_models.dart'
    show displayWhatsapp, formatFullDate, normalizeWhatsapp;
import '../../manage/pages/manage_widgets.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/customer_models.dart';
import '../state/customer_providers.dart';
import 'customer_widgets.dart';
import 'product_form_page.dart' show OptionBoxes;
import 'shop_pages.dart' show ShopUnavailablePage;

/// Kerangka formulir catatan: judul, isian, dan tombol Simpan di bawah.
class _RecordForm extends StatelessWidget {
  const _RecordForm({
    required this.title,
    this.subtitle,
    required this.formKey,
    required this.dirty,
    required this.busy,
    required this.onChanged,
    required this.onSave,
    required this.children,
  });

  final String title;
  final String? subtitle;
  final GlobalKey<FormState> formKey;
  final bool dirty;
  final bool busy;
  final VoidCallback onChanged;
  final VoidCallback onSave;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => DiscardGuard(
    dirty: dirty,
    busy: busy,
    child: Scaffold(
      body: YbCollapsingTitle(
        title: title,
        back: true,
        child: SafeArea(
          bottom: false,
          child: YbGlassBottomLayout(
            body: Builder(
              builder: (context) => Form(
                key: formKey,
                onChanged: onChanged,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    8,
                    20,
                    ybScrollBottom(context, 20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      YbFormHeader(title: title, subtitle: subtitle),
                      const SizedBox(height: 16),
                      ...children,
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
                    onPressed: busy ? null : onSave,
                    child: const Text('Simpan'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

String? _validName(String? v) =>
    (v ?? '').trim().length < 2 ? 'Isi nama pelanggan.' : null;

String? _validPhone(String? v) => normalizeWhatsapp(v ?? '') == null
    ? 'Isi nomor WhatsApp yang benar.'
    : null;

String? _validPrice(String? v) => (parseRupiah(v ?? '') ?? 0) > 100000000
    ? 'Harga terlalu besar, cek lagi.'
    : null;

/// Kolom nama dan nomor WhatsApp. [between] tampil di antaranya.
class _PersonFields extends StatelessWidget {
  const _PersonFields({
    required this.name,
    required this.phone,
    this.owner,
    this.between,
  });

  final TextEditingController name;
  final TextEditingController phone;

  /// Pelanggan lama dengan nomor ini, kalau namanya akan berganti.
  final ShopCustomer? owner;
  final Widget? between;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LabeledField(
        label: 'Nama pelanggan',
        child: TextFormField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          inputFormatters: [LengthLimitingTextInputFormatter(60)],
          decoration: const InputDecoration(hintText: 'Misal: Andi Pratama'),
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          validator: _validName,
        ),
      ),
      ?between,
      LabeledField(
        label: 'Nomor WhatsApp',
        helper: owner == null
            ? null
            : 'Nomor ini milik ${owner!.name}. Namanya akan diganti.',
        child: TextFormField(
          controller: phone,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9+ -]')),
            LengthLimitingTextInputFormatter(20),
          ],
          decoration: const InputDecoration(hintText: 'Misal: 0812 3456 7890'),
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          validator: _validPhone,
        ),
      ),
    ],
  );
}

/// Pelanggan lama yang sedang diketik: dari nomornya, atau dari nama kalau
/// hanya satu orang yang bernama itu.
ShopCustomer? _known(CustomerBook book, String name, String phone) {
  final number = normalizeWhatsapp(phone);
  if (number != null) return book.byPhone(number);
  final n = name.trim().toLowerCase();
  final same = book.customers.where((c) => c.name.toLowerCase() == n).toList();
  return same.length == 1 ? same.single : null;
}

// ---------------- Raket masuk ----------------

enum _Promise { today, tomorrow, pick }

/// Mencatat raket yang masuk, atau mengubah catatannya.
class ServiceFormPage extends ConsumerStatefulWidget {
  const ServiceFormPage({super.key, this.customerId, this.serviceId});

  /// Pelanggan yang sudah dipilih, dari halaman Data pelanggan.
  final String? customerId;

  /// Catatan yang diubah.
  final String? serviceId;

  @override
  ConsumerState<ServiceFormPage> createState() => _ServiceFormPageState();
}

class _ServiceFormPageState extends ConsumerState<ServiceFormPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _racket = TextEditingController();
  final _string = TextEditingController();
  final _tension = TextEditingController();
  final _price = TextEditingController();
  final _note = TextEditingController();
  ShopService? _original;
  DateTime? _promised;
  _Promise? _choice;

  /// Null selama saklarnya belum disentuh: ikut pilihan pelanggan itu.
  bool? _promo;
  bool _dirty = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final book = ref.read(customerBookProvider);
    final now = ref.read(nowProvider)();
    _original = book.services
        .where((s) => s.id == widget.serviceId)
        .firstOrNull;
    if (_original case final s?) {
      _fill(s);
      _note.text = s.note;
      _promised = s.promisedAt;
      _choice = switch (_promised) {
        null => null,
        final d => switch (daysBetween(now, d)) {
          0 => _Promise.today,
          1 => _Promise.tomorrow,
          _ => _Promise.pick,
        },
      };
      return;
    }
    if (book.customer(widget.customerId ?? '') case final c?) {
      _name.text = c.name;
      _phone.text = displayWhatsapp(c.phone);
    }
    // Setelah toko tutup, paling cepat besok.
    final today = _closing(now);
    _choice = today.isAfter(now) ? _Promise.today : _Promise.tomorrow;
    _promised = _choice == _Promise.today
        ? today
        : _closing(DateTime(now.year, now.month, now.day + 1));
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _racket,
      _string,
      _tension,
      _price,
      _note,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(ShopService s) {
    _racket.text = s.racket;
    _string.text = s.item;
    _tension.text = s.tensionText;
    _price.text = s.price == null ? '' : groupRupiah(s.price!);
  }

  /// Jam tutup toko hari itu; 17.00 kalau jamnya tidak diisi.
  DateTime _closing(DateTime day) {
    final hours = ref
        .read(ownShopProvider)
        .shop
        ?.openingHours
        ?.days[day.weekday - 1];
    final minute = hours?.close ?? 17 * 60;
    return DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);
  }

  Future<void> _promise(_Promise choice) async {
    final now = ref.read(nowProvider)();
    final today = DateTime(now.year, now.month, now.day);
    var day = switch (choice) {
      _Promise.today => today,
      _Promise.tomorrow => DateTime(now.year, now.month, now.day + 1),
      _Promise.pick => null,
    };
    if (day == null) {
      FocusScope.of(context).unfocus();
      final old = _promised;
      day = await pickYbDate(
        context,
        title: 'Janji jadi',
        initial: old == null || old.isBefore(today) ? today : old,
        first: today,
        last: DateTime(now.year, now.month + 3, now.day),
      );
      if (day == null || !mounted) return;
    }
    setState(() {
      _choice = choice;
      _promised = _closing(day!);
      _dirty = true;
    });
  }

  Future<void> _save(ShopCustomer? known) async {
    if (!_form.currentState!.validate()) return showFirstError(_form);
    setState(() => _busy = true);
    final notifier = ref.read(customerBookProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final price = parseRupiah(_price.text);
    final paid = price == null || price == 0 ? null : price;
    final tension = parseTension(_tension.text)!;
    final name = _name.text.trim();
    final ok = await saveRecord(
      context,
      () => switch (_original) {
        final s? => notifier.saveService(
          s.copyWith(
            item: _string.text.trim(),
            racket: _racket.text.trim(),
            tension: tension,
            price: paid,
            clearPrice: paid == null,
            note: _note.text.trim(),
            promisedAt: _promised,
          ),
        ),
        null => notifier.addService(
          name: name,
          phone: normalizeWhatsapp(_phone.text)!,
          promoOk: _promo ?? known?.promoOk ?? false,
          item: _string.text.trim(),
          tension: tension,
          racket: _racket.text.trim(),
          price: paid,
          note: _note.text.trim(),
          promisedAt: _promised,
        ),
      },
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _dirty = false;
    });
    if (!ok) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            _original == null ? 'Raket $name dicatat' : 'Catatan disimpan',
          ),
        ),
      );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(customerBookProvider);
    final shop = ref.watch(ownShopProvider.select((s) => s.shop));
    final editing = widget.serviceId != null;
    if (shop == null || (editing && _original == null)) {
      return ShopUnavailablePage(
        editing ? 'Ubah catatan' : 'Catat raket masuk',
      );
    }
    final known = editing
        ? book.customer(_original!.customerId)
        : _known(book, _name.text, _phone.text);
    final last = !editing && known != null && ref.watch(shopHistoryProvider)
        ? book.lastString(known.id)
        : null;
    final renamed =
        known != null &&
        normalizeWhatsapp(_phone.text) != null &&
        _name.text.trim().isNotEmpty &&
        known.name != _name.text.trim();

    final string = LabeledField(
      label: 'Senar',
      child: TextFormField(
        controller: _string,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.next,
        inputFormatters: [LengthLimitingTextInputFormatter(40)],
        decoration: const InputDecoration(hintText: 'Misal: BG-66'),
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        validator: (v) => (v ?? '').trim().isEmpty ? 'Isi senarnya.' : null,
      ),
    );
    final tension = LabeledField(
      label: 'Tarikan',
      child: TextFormField(
        controller: _tension,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.next,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
          LengthLimitingTextInputFormatter(4),
        ],
        decoration: InputDecoration(
          hintText: '24',
          suffixIcon: Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Text(
              'lbs',
              style: YbText.body(size: 15, color: YbColors.muted),
            ),
          ),
          suffixIconConstraints: const BoxConstraints(),
          errorMaxLines: 2,
        ),
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        validator: (v) =>
            parseTension(v ?? '') == null ? 'Isi 10 sampai 40.' : null,
      ),
    );

    return _RecordForm(
      title: editing ? 'Ubah catatan' : 'Catat raket masuk',
      subtitle: editing ? known?.name : null,
      formKey: _form,
      dirty: _dirty,
      busy: _busy,
      onChanged: () => setState(() => _dirty = true),
      onSave: () => _save(known),
      children: [
        if (!editing)
          _PersonFields(
            name: _name,
            phone: _phone,
            owner: renamed ? known : null,
            between: last == null
                ? null
                : _LastUsed(
                    last: last,
                    onSame: () => setState(() {
                      _phone.text = displayWhatsapp(known!.phone);
                      _fill(last);
                      _dirty = true;
                    }),
                  ),
          ),
        LabeledField(
          label: 'Raket',
          optional: true,
          child: TextFormField(
            controller: _racket,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            inputFormatters: [LengthLimitingTextInputFormatter(60)],
            decoration: const InputDecoration(
              hintText: 'Misal: Yonex Astrox 77',
            ),
          ),
        ),
        if (ybCompact(context)) ...[
          string,
          tension,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(flex: 3, child: string),
              Expanded(flex: 2, child: tension),
            ],
          ),
        LabeledField(
          label: 'Harga',
          optional: true,
          child: TextFormField(
            controller: _price,
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahInputFormatter()],
            decoration: rupiahDecoration(hint: 'Misal: 45.000'),
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            validator: _validPrice,
          ),
        ),
        LabeledField(
          label: 'Catatan',
          optional: true,
          child: TextFormField(
            controller: _note,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [LengthLimitingTextInputFormatter(200)],
            decoration: const InputDecoration(
              hintText: 'Misal: grip jangan diganti',
            ),
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            const YbSectionTitle('Janji jadi'),
            if (_promised case final d?)
              Text(
                formatFullDate(d),
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (choice, label) in const [
              (_Promise.today, 'Hari ini'),
              (_Promise.tomorrow, 'Besok'),
              (_Promise.pick, 'Pilih tanggal'),
            ])
              YbChoiceChip(
                label: label,
                selected: _choice == choice,
                onTap: () => _promise(choice),
              ),
          ],
        ),
        if (!editing) ...[
          const SizedBox(height: 16),
          _Consent(
            title: 'Mau menerima promosi',
            subtitle: 'Kabar raket jadi tetap dikirim.',
            value: _promo ?? known?.promoOk ?? false,
            onChanged: (v) => setState(() {
              _promo = v;
              _dirty = true;
            }),
          ),
        ],
      ],
    );
  }
}

/// Setelan senar terakhir pelanggan itu, dengan tombol untuk menyamakannya.
class _LastUsed extends StatelessWidget {
  const _LastUsed({required this.last, required this.onSame});

  final ShopService last;
  final VoidCallback onSame;

  @override
  Widget build(BuildContext context) {
    final button = FilledButton(
      style: YbButtons.blue.merge(YbButtons.small),
      onPressed: onSame,
      child: const Text('Samakan'),
    );
    final below = ybCompact(context);
    final small = YbText.body(size: 13, color: YbColors.muted);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: YbColors.primarySoft,
        borderRadius: BorderRadius.circular(YbRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              TensionBox(last.tensionText, dark: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Terakhir ${last.item}',
                      style: YbText.body(size: 15, weight: FontWeight.w600),
                    ),
                    if (last.racket.isNotEmpty) Text(last.racket, style: small),
                    Text(formatFullDate(last.receivedAt), style: small),
                  ],
                ),
              ),
              if (!below) ...[const SizedBox(width: 10), button],
            ],
          ),
          if (below) ...[const SizedBox(height: 10), button],
        ],
      ),
    );
  }
}

// ---------------- Yang menunggu stok ----------------

/// Mencatat orang yang menunggu barang habis.
class WaitFormPage extends ConsumerStatefulWidget {
  const WaitFormPage({super.key});

  @override
  ConsumerState<WaitFormPage> createState() => _WaitFormPageState();
}

class _WaitFormPageState extends ConsumerState<WaitFormPage> {
  final _form = GlobalKey<FormState>();
  final _item = TextEditingController();
  final _variant = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String? _productId;

  /// "Barang lain": ditulis sendiri.
  bool _other = false;
  bool _tell = true;
  bool? _promo;
  bool _dirty = false;
  bool _busy = false;
  String? _itemError;
  String? _tellError;

  @override
  void dispose() {
    for (final c in [_item, _variant, _name, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(ShopCustomer? known) async {
    final valid = _form.currentState!.validate();
    setState(() {
      _itemError = _productId == null && !_other ? 'Pilih barangnya.' : null;
      _tellError = _tell
          ? null
          : 'Tanpa izin ini, pelanggan tidak bisa dikabari saat stoknya ada.';
    });
    if (!valid || _itemError != null || _tellError != null) {
      return showFirstError(_form);
    }
    final name = _name.text.trim();
    final phone = normalizeWhatsapp(_phone.text)!;
    final product = ref
        .read(ownShopProvider)
        .products
        .where((p) => p.id == _productId)
        .firstOrNull;
    final item = product?.name ?? _item.text.trim();
    final variant = _variant.text.trim();
    final messenger = ScaffoldMessenger.of(context);

    final book = ref.read(customerBookProvider);
    final twice =
        known != null &&
        book.waits.any(
          (w) =>
              w.customerId == known.id &&
              w.notifiedAt == null &&
              w.productId == product?.id &&
              w.item.toLowerCase() == item.toLowerCase() &&
              w.variant.toLowerCase() == variant.toLowerCase(),
        );
    if (twice) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('$name sudah menunggu barang ini.')),
        );
      return;
    }

    setState(() => _busy = true);
    final ok = await saveRecord(
      context,
      () => ref
          .read(customerBookProvider.notifier)
          .addWait(
            name: name,
            phone: phone,
            promoOk: _promo ?? known?.promoOk ?? false,
            item: item,
            productId: product?.id,
            variant: variant,
          ),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _dirty = false;
    });
    if (!ok) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$name masuk daftar tunggu')));
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final own = ref.watch(ownShopProvider);
    if (own.shop == null) {
      return const ShopUnavailablePage('Catat yang menunggu');
    }
    final book = ref.watch(customerBookProvider);
    final known = _known(book, _name.text, _phone.text);
    final renamed =
        known != null &&
        normalizeWhatsapp(_phone.text) != null &&
        _name.text.trim().isNotEmpty &&
        known.name != _name.text.trim();
    // Sepatu yang masih ada pun bisa habis di satu ukuran.
    final products = [
      for (final p in own.products)
        if (!p.category.isService &&
            (!p.inStock || p.category == GearCategory.sepatu))
          p,
    ]..sort((a, b) => (a.inStock ? 1 : 0).compareTo(b.inStock ? 1 : 0));
    void edit(VoidCallback change) => setState(() {
      change();
      _itemError = null;
      _dirty = true;
    });

    return _RecordForm(
      title: 'Catat yang menunggu',
      formKey: _form,
      dirty: _dirty,
      busy: _busy,
      onChanged: () => setState(() => _dirty = true),
      onSave: () => _save(known),
      children: [
        const YbSectionTitle('Barang yang habis'),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            const gap = 10.0;
            final columns = ybCompact(context) ? 2 : 3;
            final width = (box.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final p in products)
                  _ItemBox(
                    width: width,
                    product: p,
                    title: p.name,
                    note: switch (book.waits
                        .where(
                          (w) => w.productId == p.id && w.notifiedAt == null,
                        )
                        .length) {
                      0 => p.inStock ? 'Ukuran tertentu' : 'Stok habis',
                      final n => '$n menunggu',
                    },
                    selected: _productId == p.id,
                    onTap: () => edit(() {
                      _productId = p.id;
                      _other = false;
                    }),
                  ),
                _ItemBox(
                  width: width,
                  title: 'Barang lain',
                  note: 'Tulis sendiri',
                  selected: _other,
                  onTap: () => edit(() {
                    _productId = null;
                    _other = true;
                  }),
                ),
              ],
            );
          },
        ),
        if (_itemError case final error?) FieldError(error),
        const SizedBox(height: 18),
        if (_other)
          LabeledField(
            label: 'Nama barang',
            child: TextFormField(
              controller: _item,
              textCapitalization: TextCapitalization.words,
              inputFormatters: [LengthLimitingTextInputFormatter(80)],
              decoration: const InputDecoration(
                hintText: 'Misal: Tas raket hitam',
              ),
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              validator: (v) =>
                  (v ?? '').trim().length < 3 ? 'Isi nama barangnya.' : null,
            ),
          ),
        LabeledField(
          label: 'Ukuran atau warna',
          optional: true,
          child: TextFormField(
            controller: _variant,
            inputFormatters: [LengthLimitingTextInputFormatter(40)],
            decoration: const InputDecoration(hintText: 'Misal: 39'),
          ),
        ),
        _PersonFields(
          name: _name,
          phone: _phone,
          owner: renamed ? known : null,
        ),
        const SizedBox(height: 6),
        const YbSectionTitle('Izin pelanggan'),
        const SizedBox(height: 8),
        _Consent(
          title: 'Dikabari saat stok ada',
          subtitle: 'Sekali saja, untuk barang ini.',
          value: _tell,
          onChanged: (v) => setState(() {
            _tell = v;
            if (v) _tellError = null;
            _dirty = true;
          }),
        ),
        if (_tellError case final error?) FieldError(error),
        _Consent(
          title: 'Mau menerima promosi',
          subtitle: 'Tanyakan dulu. Boleh tidak.',
          value: _promo ?? known?.promoOk ?? false,
          onChanged: (v) => setState(() {
            _promo = v;
            _dirty = true;
          }),
        ),
      ],
    );
  }
}

/// Kotak barang: foto, nama, dan berapa yang sudah menunggu.
class _ItemBox extends StatelessWidget {
  const _ItemBox({
    required this.width,
    this.product,
    required this.title,
    required this.note,
    required this.selected,
    required this.onTap,
  });

  final double width;

  /// Null: "Barang lain".
  final Product? product;
  final String title;
  final String note;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: '$title, $note',
    excludeSemantics: true,
    onTap: onTap,
    child: SizedBox(
      width: width,
      child: Material(
        color: YbColors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? YbColors.primary : YbColors.edge,
            width: selected ? 2.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 104,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (product case final p?)
                      WaitImage(product: p, size: 104)
                    else
                      ColoredBox(
                        color: YbColors.primarySoft,
                        child: Icon(
                          Icons.add_rounded,
                          size: 32,
                          color: YbColors.primary,
                        ),
                      ),
                    if (selected)
                      Positioned(
                        top: 7,
                        right: 7,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: YbColors.accent,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 17,
                            color: YbColors.onAccent,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: YbText.display(size: 14),
                    ),
                    Text(
                      note,
                      style: YbText.body(size: 12.5, color: YbColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// ---------------- Pembelian grip dan shuttlecock ----------------

/// Mencatat grip atau shuttlecock yang dibeli, supaya pelanggannya bisa
/// ditawari lagi saat waktunya.
class PurchaseFormPage extends ConsumerStatefulWidget {
  const PurchaseFormPage({super.key, required this.customerId});

  final String customerId;

  @override
  ConsumerState<PurchaseFormPage> createState() => _PurchaseFormPageState();
}

class _PurchaseFormPageState extends ConsumerState<PurchaseFormPage> {
  final _form = GlobalKey<FormState>();
  final _item = TextEditingController();
  final _price = TextEditingController();
  var _kind = CareKind.grip;
  late int _months = _kind.months;
  bool _dirty = false;
  bool _busy = false;

  @override
  void dispose() {
    _item.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save(ShopCustomer customer) async {
    if (!_form.currentState!.validate()) return showFirstError(_form);
    setState(() => _busy = true);
    final price = parseRupiah(_price.text);
    final ok = await saveRecord(
      context,
      () => ref
          .read(customerBookProvider.notifier)
          .addPurchase(
            customer: customer,
            kind: _kind,
            item: _item.text.trim(),
            remindMonths: _months,
            price: price == 0 ? null : price,
          ),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _dirty = false;
    });
    if (ok) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final customer = ref
        .watch(customerBookProvider)
        .customer(widget.customerId);
    if (customer == null) return const ShopUnavailablePage('Catat pembelian');
    return _RecordForm(
      title: 'Catat pembelian',
      subtitle: customer.name,
      formKey: _form,
      dirty: _dirty,
      busy: _busy,
      onChanged: () => setState(() => _dirty = true),
      onSave: () => _save(customer),
      children: [
        const FieldLabel('Barang'),
        const SizedBox(height: 8),
        OptionBoxes<CareKind>(
          perRow: 2,
          values: const [CareKind.grip, CareKind.shuttlecock],
          label: (k) => (k.label, null),
          selected: {_kind},
          onTap: (k) => setState(() {
            _kind = k;
            _months = k.months;
            _dirty = true;
          }),
        ),
        const SizedBox(height: 16),
        LabeledField(
          label: 'Nama barang',
          child: TextFormField(
            controller: _item,
            textCapitalization: TextCapitalization.words,
            inputFormatters: [LengthLimitingTextInputFormatter(40)],
            decoration: InputDecoration(
              hintText: _kind == CareKind.grip
                  ? 'Misal: Grip karet'
                  : 'Misal: Shuttlecock, 4 slop',
            ),
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            validator: (v) =>
                (v ?? '').trim().length < 3 ? 'Isi nama barangnya.' : null,
          ),
        ),
        LabeledField(
          label: 'Harga',
          optional: true,
          child: TextFormField(
            controller: _price,
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahInputFormatter()],
            decoration: rupiahDecoration(hint: 'Misal: 35.000'),
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            validator: _validPrice,
          ),
        ),
        FieldLabel('Ingatkan ${_kind.action}'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in const [1, 2, 3, 0])
              YbChoiceChip(
                label: m == 0 ? 'Jangan' : '$m bulan',
                selected: _months == m,
                onTap: () => setState(() {
                  _months = m;
                  _dirty = true;
                }),
              ),
          ],
        ),
        if (!customer.promoOk) ...[
          const SizedBox(height: 12),
          Text(
            '${customer.shortName} belum mau menerima promosi, jadi tidak '
            'muncul di Waktunya ganti.',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
        ],
      ],
    );
  }
}

// ---------------- Data pelanggan ----------------

/// Mengubah nama, nomor, dan izin promosi, atau menghapus pelanggan.
class CustomerFormPage extends ConsumerStatefulWidget {
  const CustomerFormPage({super.key, required this.customerId});

  final String customerId;

  @override
  ConsumerState<CustomerFormPage> createState() => _CustomerFormPageState();
}

class _CustomerFormPageState extends ConsumerState<CustomerFormPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _promo = false;
  bool _dirty = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final c = ref.read(customerBookProvider).customer(widget.customerId);
    if (c == null) return;
    _name.text = c.name;
    _phone.text = displayWhatsapp(c.phone);
    _promo = c.promoOk;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, VoidCallback done) async {
    setState(() => _busy = true);
    final ok = await saveRecord(context, action);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _dirty = false;
    });
    if (ok) done();
  }

  void _save(ShopCustomer customer) {
    if (!_form.currentState!.validate()) return showFirstError(_form);
    _run(
      () => ref
          .read(customerBookProvider.notifier)
          .saveCustomer(
            customer.copyWith(
              name: _name.text.trim(),
              phone: normalizeWhatsapp(_phone.text),
              promoOk: _promo,
            ),
          ),
      () => context.pop(),
    );
  }

  Future<void> _delete(ShopCustomer customer) async {
    final ok = await confirmDestructive(
      context,
      title: 'Hapus ${customer.name}?',
      message:
          'Nomor, riwayat servis, dan daftar tunggunya ikut terhapus. Tidak '
          'bisa dikembalikan.',
      confirmLabel: 'Hapus',
    );
    if (!ok || !mounted) return;
    await _run(
      () => ref.read(customerBookProvider.notifier).deleteCustomer(customer.id),
      () => context.go('/toko-saya/pelanggan'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customer = ref
        .watch(customerBookProvider)
        .customer(widget.customerId);
    if (customer == null) return const ShopUnavailablePage('Ubah pelanggan');
    return _RecordForm(
      title: 'Ubah pelanggan',
      formKey: _form,
      dirty: _dirty,
      busy: _busy,
      onChanged: () => setState(() => _dirty = true),
      onSave: () => _save(customer),
      children: [
        _PersonFields(name: _name, phone: _phone),
        _Consent(
          title: 'Mau menerima promosi',
          subtitle: 'Kabar raket jadi tetap dikirim.',
          value: _promo,
          onChanged: (v) => setState(() {
            _promo = v;
            _dirty = true;
          }),
        ),
        const SizedBox(height: 16),
        Center(
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: YbColors.error),
            onPressed: _busy ? null : () => _delete(customer),
            child: const YbFitLabel('Hapus pelanggan'),
          ),
        ),
      ],
    );
  }
}

/// Saklar izin: judul tebal dan akibatnya di bawahnya.
class _Consent extends StatelessWidget {
  const _Consent({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => YbSwitchTile(
    title: Text(title, style: YbText.body(size: 15, weight: FontWeight.w600)),
    subtitle: Text(
      subtitle,
      style: YbText.body(size: 13, color: YbColors.muted),
    ),
    value: value,
    onChanged: onChanged,
  );
}
