import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../../gear/data/gear_models.dart';
import '../../gear/pages/product_art.dart';
import '../../gear/state/gear_providers.dart';
import '../../location/data/place_name.dart';
import '../../manage/data/geocoding.dart' show coordsFromMapsUrl;
import '../../manage/data/manage_models.dart';
import '../../manage/pages/location_field.dart';
import '../../manage/pages/manage_widgets.dart';
import '../data/shop_backend.dart' show ShopBackendException;
import 'opening_hours_field.dart';

/// Yang tertulis sebagai tempat toko: kecamatan dan kotanya.
String shopDistrict(PbLocation l) => placeLabel(l.district, l.area);

/// Kolom-kolom profil toko, dipakai bersama oleh T1 (daftar) dan T2 (profil).
class ShopFields extends ConsumerStatefulWidget {
  const ShopFields({
    super.key,
    required this.formKey,
    this.initial,
    required this.onChanged,
  });

  final GlobalKey<FormState> formKey;
  final Shop? initial;

  /// Dipanggil setiap kali isian atau foto diubah pengguna.
  final VoidCallback onChanged;

  @override
  ConsumerState<ShopFields> createState() => ShopFieldsState();
}

class ShopFieldsState extends ConsumerState<ShopFields> {
  late String? _logoPath = widget.initial?.logoPath;
  late String? _coverPath = widget.initial?.coverPath;

  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _whatsapp = TextEditingController(
    text: widget.initial == null
        ? ''
        : displayWhatsapp(widget.initial!.whatsapp),
  );
  late final _address = TextEditingController(
    text: widget.initial?.address ?? '',
  );

  /// Lokasi dari kolom "Lokasi toko": titik, kecamatan, dan link peta.
  late PbLocation? _location = _initialLocation();

  PbLocation? _initialLocation() {
    final shop = widget.initial;
    if (shop == null) return null;
    // Sebelum titiknya disimpan sendiri, titiknya hanya ada di link panjang.
    final point = coordsFromMapsUrl(shop.mapsUrl ?? '');
    return PbLocation(
      latitude: shop.latitude ?? point?.$1 ?? 0,
      longitude: shop.longitude ?? point?.$2 ?? 0,
      district: shop.district,
      area: '',
      label: shop.address,
      link: shop.mapsUrl,
    );
  }

  /// Toko lama tanpa jam per hari mulai dari Senin–Sabtu 09.00–20.00.
  late OpeningHours _hours =
      widget.initial?.openingHours ?? OpeningHours.starter;
  late final _description = TextEditingController(
    text: widget.initial?.description ?? '',
  );

  /// Membaca isian sebagai [Shop]. Panggil setelah form lolos validasi.
  Shop read(String id) {
    final location = _location;
    final onMap = location != null && location.hasPoint;
    return Shop(
      id: id,
      name: _name.text.trim(),
      address: _address.text.trim(),
      district: location == null ? '' : shopDistrict(location),
      whatsapp: normalizeWhatsapp(_whatsapp.text)!,
      hours: _hours.summary,
      openingHours: _hours,
      description: _description.text.trim(),
      mapsUrl: location?.mapsLink,
      latitude: onMap ? location.latitude : null,
      longitude: onMap ? location.longitude : null,
      logoPath: _logoPath,
      coverPath: _coverPath,
    );
  }

  Future<void> _pickLogo() async {
    final change = await changePhoto(
      context,
      ref,
      title: 'Logo toko',
      current: _logoPath,
    );
    if (change == null || !mounted) return;
    setState(() => _logoPath = change.path);
    widget.onChanged();
  }

  void _setCover(String? path) {
    setState(() => _coverPath = path);
    widget.onChanged();
  }

  Future<void> _pickCover() async {
    final change = await changePhoto(
      context,
      ref,
      title: 'Foto sampul toko',
      current: _coverPath,
    );
    if (change != null && mounted) _setCover(change.path);
  }

  @override
  void dispose() {
    for (final c in [_name, _whatsapp, _address, _description]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: widget.formKey,
      onChanged: widget.onChanged,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ShopCoverHeader(
            coverPath: _coverPath,
            logoPath: _logoPath,
            initials: _name.text.trim().isEmpty ? null : initialsOf(_name.text),
            onPickCover: _pickCover,
            onPickLogo: _pickLogo,
          ),
          const SizedBox(height: 26),
          const FormSection(1, 'Identitas toko', first: true),
          LabeledField(
            label: 'Nama toko',
            child: TextFormField(
              controller: _name,
              // Inisial di logo ikut berubah saat nama diketik.
              onChanged: (_) => setState(() {}),
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                hintText: 'Misal: Toko Gesit Sport',
              ),
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              validator: (v) => (v ?? '').trim().length < 3
                  ? 'Isi nama toko, minimal 3 huruf.'
                  : null,
            ),
          ),
          const FormSection(2, 'Kontak dan lokasi'),
          LabeledField(
            label: 'Nomor WhatsApp toko',
            helper: 'Pemain bertanya stok ke nomor ini.',
            child: TextFormField(
              controller: _whatsapp,
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+ -]')),
              ],
              decoration: const InputDecoration(
                hintText: 'Misal: 0821 5555 0101',
              ),
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              validator: (v) => normalizeWhatsapp(v ?? '') == null
                  ? 'Isi nomor ponsel yang benar, misalnya 0821 5555 0101.'
                  : null,
            ),
          ),
          LabeledField(
            label: 'Lokasi toko',
            child: FormField<PbLocation>(
              initialValue: _location,
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              validator: (_) => _location == null || _location!.district.isEmpty
                  ? 'Cari lokasi toko atau tempel link Google Maps, lalu pilih hasilnya.'
                  : null,
              builder: (field) => LocationField(
                value: _location,
                errorText: field.errorText,
                markerPath: _logoPath,
                onChanged: (v) {
                  setState(() {
                    // Alamat diisi dari lokasi kalau masih kosong.
                    if (v != null && _address.text.trim().isEmpty) {
                      _address.text = v.label.replaceAll(', Indonesia', '');
                    }
                    _location = v;
                  });
                  field.didChange(v);
                },
              ),
            ),
          ),
          LabeledField(
            label: 'Alamat lengkap',
            child: TextFormField(
              controller: _address,
              minLines: 2,
              maxLines: 3,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                hintText: 'Misal: Jl. Merdeka No. 12, Klojen, Malang',
              ),
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              validator: (v) => (v ?? '').trim().length < 10
                  ? 'Isi alamat lengkap, termasuk nama jalan dan nomor.'
                  : null,
            ),
          ),
          const FormSection(3, 'Jam buka dan deskripsi'),
          FormField<OpeningHours>(
            initialValue: _hours,
            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
            validator: (_) => _hours.error,
            builder: (field) => OpeningHoursField(
              value: _hours,
              errorText: field.errorText,
              onChanged: (v) {
                setState(() => _hours = v);
                field.didChange(v);
              },
            ),
          ),
          const SizedBox(height: 18),
          LabeledField(
            label: 'Deskripsi toko',
            optional: true,
            child: TextFormField(
              controller: _description,
              minLines: 2,
              maxLines: 4,
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Misal: raket, sepatu, dan pasang senar',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// T1 Daftarkan toko.
class RegisterShopPage extends ConsumerStatefulWidget {
  const RegisterShopPage({super.key});

  @override
  ConsumerState<RegisterShopPage> createState() => _RegisterShopPageState();
}

class _RegisterShopPageState extends ConsumerState<RegisterShopPage> {
  final _form = GlobalKey<FormState>();
  final _fields = GlobalKey<ShopFieldsState>();

  bool _busy = false;
  bool _dirty = false;
  String? _error;

  /// Pesan galat tampil tepat di atas tombol kirim, yang selalu terlihat.
  void _showError(String message) => setState(() => _error = message);

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return showFirstError(_form);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(ownShopProvider.notifier)
          .register(_fields.currentState!.read('toko-milikku'));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pengajuan terkirim. Tim YukBadmin menghubungimu lewat WhatsApp.',
          ),
        ),
      );
      context.go('/toko-saya/produk');
    } on ShopBackendException catch (e) {
      if (mounted) _showError(e.message);
    } on Exception {
      if (mounted) {
        _showError('Pengajuan gagal dikirim. Periksa koneksi, lalu coba lagi.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      DiscardGuard(dirty: _dirty, busy: _busy, child: _page());

  Widget _page() {
    return Scaffold(
      body: YbCollapsingTitle(
        title: 'Daftarkan toko',
        back: true,
        child: SafeArea(
          bottom: false,
          child: YbGlassBottomLayout(
            // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
            body: Builder(
              builder: (context) => ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  8,
                  20,
                  ybScrollBottom(context, 20),
                ),
                children: [
                  const YbFormHeader(
                    title: 'Daftarkan toko',
                    subtitle: 'Tim kami menghubungimu lewat WhatsApp.',
                  ),
                  const SizedBox(height: 20),
                  ShopFields(
                    key: _fields,
                    formKey: _form,
                    onChanged: () => setState(() => _dirty = true),
                  ),
                ],
              ),
            ),
            bar: BottomActionBar(
              form: true,
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        FieldError(_error!),
                        const SizedBox(height: 8),
                      ],
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: const Text('Ajukan kerja sama'),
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
}

/// Sampul dan logo toko yang bisa diubah (T1, T2). Tanpa foto, sampulnya
/// gambar raket dan logonya inisial toko.
class ShopCoverHeader extends StatelessWidget {
  const ShopCoverHeader({
    super.key,
    required this.coverPath,
    required this.logoPath,
    required this.initials,
    required this.onPickCover,
    required this.onPickLogo,
  });

  final String? coverPath;
  final String? logoPath;

  /// Inisial nama toko; null kalau nama belum diisi (logo memakai ikon toko).
  final String? initials;
  final VoidCallback onPickCover;
  final VoidCallback onPickLogo;

  static const _logo = 56.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 140,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: ZoomablePhoto(
                paths: [coverPath],
                label: 'Lihat sampul',
                place: const PhotoPlace(corner: 14),
                child: YbPhoto(
                  path: coverPath,
                  fallback: const ProductArt(category: GearCategory.raket),
                ),
              ),
            ),
          ),
          Positioned(
            right: 12,
            top: 12,
            child: OutlinedButton.icon(
              // Di atas foto warnanya tetap, juga di mode gelap.
              style: OutlinedButton.styleFrom(
                backgroundColor: YbPalette.light.pendingSoft,
                foregroundColor: YbColors.onAccent,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: onPickCover,
              icon: const Icon(Icons.photo_camera_outlined, size: 18),
              label: Text('Sampul', style: _sampul),
            ),
          ),
          Positioned(
            left: 14,
            bottom: 12,
            child: Semantics(
              button: true,
              label: logoPath == null ? 'Tambah logo toko' : 'Ubah logo toko',
              excludeSemantics: true,
              onTap: onPickLogo,
              child: Material(
                color: YbColors.accent,
                borderRadius: BorderRadius.circular(13),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onPickLogo,
                  child: SizedBox.square(
                    dimension: _logo,
                    child: YbPhoto(
                      path: logoPath,
                      thumb: true,
                      fallback: Center(
                        child: initials == null
                            ? const Icon(
                                Icons.storefront_outlined,
                                color: YbColors.onAccent,
                                size: 26,
                              )
                            : Text(
                                initials!,
                                textScaler: TextScaler.noScaling,
                                style: YbText.score(
                                  size: 24,
                                  color: YbColors.onAccent,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static TextStyle get _sampul =>
      YbText.body(size: 14, weight: FontWeight.w700, color: YbColors.onAccent);
}
