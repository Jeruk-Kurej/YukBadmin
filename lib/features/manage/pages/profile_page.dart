import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../pb/data/pb_models.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'location_field.dart';
import 'venue_field.dart';
import 'manage_widgets.dart';
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';

/// K14 Edit profil PB.
class PbProfilePage extends ConsumerStatefulWidget {
  const PbProfilePage({super.key});

  @override
  ConsumerState<PbProfilePage> createState() => _PbProfilePageState();
}

class _PbProfilePageState extends ConsumerState<PbProfilePage> {
  /// Ada isian yang diubah dan belum disimpan.
  var _dirty = false;

  void _edit(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });

  final _form = GlobalKey<FormState>();
  late final Pb _pb = ref.read(manageProvider).pb!;
  late final _name = TextEditingController(text: _pb.name);
  late final _venue = TextEditingController(text: _pb.venue);
  late final _district = TextEditingController(text: _pb.district);

  /// Lokasi PB. PB lama tanpa titik tetap punya kecamatan dan wilayah.
  late PbLocation? _location = PbLocation(
    latitude: _pb.latitude ?? 0,
    longitude: _pb.longitude ?? 0,
    district: _pb.district,
    area: _pb.area,
  );
  bool get _hasPoint =>
      _location != null &&
      (_location!.latitude != 0 || _location!.longitude != 0);
  late final _about = TextEditingController(text: _pb.about);
  late final _rules = TextEditingController(text: _pb.rules.join('\n'));
  late final _fee = TextEditingController(text: groupRupiah(_pb.feePerSession));
  late final _whatsapp = TextEditingController(
    text: displayWhatsapp(_pb.manager.whatsapp),
  );
  late bool _open = _pb.openForNewMembers;
  late bool _levelTest = _pb.levelTest;
  late String? _logoPath = _pb.logoPath;
  late List<String> _photos = _pb.photoPaths;
  late final _foundedYear = TextEditingController(
    text: _pb.foundedYear?.toString() ?? '',
  );
  late final _paymentInfo = TextEditingController(text: _pb.paymentInfo ?? '');

  @override
  void dispose() {
    for (final c in [
      _name,
      _venue,
      _district,
      _about,
      _rules,
      _fee,
      _whatsapp,
      _foundedYear,
      _paymentInfo,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final current = ref.read(manageProvider).pb!;
    final venue = _venue.text.trim();
    ref
        .read(manageProvider.notifier)
        .updatePb(
          copyPb(
            current,
            name: _name.text.trim(),
            venue: venue,
            district: _location?.district ?? _district.text.trim(),
            area: _location?.area,
            about: _about.text.trim(),
            rules: _rules.text
                .split('\n')
                .map((r) => r.trim())
                .where((r) => r.isNotEmpty)
                .toList(),
            feePerSession: parseRupiah(_fee.text) ?? current.feePerSession,
            manager: PbManager(
              name: current.manager.name,
              whatsapp: normalizeWhatsapp(_whatsapp.text)!,
              photoPath: current.manager.photoPath,
            ),
            openForNewMembers: _open,
            levelTest: _levelTest,
            logoPath: _logoPath,
            clearLogo: _logoPath == null,
            photoPaths: _photos,
            foundedYear: int.tryParse(_foundedYear.text.trim()),
            clearFoundedYear: _foundedYear.text.trim().isEmpty,
            paymentInfo: _paymentInfo.text.trim(),
            clearPaymentInfo: _paymentInfo.text.trim().isEmpty,
            latitude: _hasPoint ? _location!.latitude : null,
            longitude: _hasPoint ? _location!.longitude : null,
            clearLocation: !_hasPoint,
            sessions: [
              for (final s in current.sessions)
                PbSession(
                  weekday: s.weekday,
                  startHour: s.startHour,
                  startMinute: s.startMinute,
                  endHour: s.endHour,
                  endMinute: s.endMinute,
                  venue: venue,
                ),
            ],
          ),
        );
    setState(() => _dirty = false);
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Profil PB disimpan'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  /// Sampul = foto pertama. Ganti menimpa foto pertama, hapus membuangnya
  /// sehingga sampul kembali ke ilustrasi lapangan (atau foto berikutnya).
  Future<void> _changeCover() async {
    final change = await changePhoto(
      context,
      ref,
      title: 'Foto sampul PB',
      current: _photos.firstOrNull,
    );
    if (change == null) return;
    final path = change.path;
    _edit(() {
      _photos = path == null
          ? _photos.skip(1).toList()
          : [path, ..._photos.skip(1)];
    });
  }

  /// Pindah mode menutup layar ini tanpa lewat tombol kembali, jadi isian yang
  /// belum disimpan ditanyakan di sini.
  Future<void> _leave() async {
    if (_dirty && !await confirmDiscard(context)) return;
    if (mounted) context.go('/beranda');
  }

  @override
  Widget build(BuildContext context) {
    final pb = ref.watch(manageProvider.select((s) => s.pb));
    if (pb == null) return const SizedBox.shrink();

    return DiscardGuard(dirty: _dirty, child: _page(pb));
  }

  Widget _page(Pb pb) {
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Profil PB',
          trailing: YbNightTextButton(
            key: TourKeys.profilePreview,
            label: 'Lihat',
            onPressed: () => context.push('/pb/${pb.id}'),
          ),
        ),
        body: YbGlassBottomLayout(
          bar: BottomActionBar(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: _save,
                  child: const Text('Simpan perubahan'),
                ),
              ),
            ],
          ),
          // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
          body: Builder(
            builder: (context) => Form(
              key: _form,
              onChanged: () => _edit(() {}),
              // Bukan ListView, supaya bagian bawah sudah dibangun dan bisa
              // disorot tur pengurus.
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  ybScrollBottom(context, 20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Sampul yang sama dengan hero Detail PB: foto pertama,
                    // atau ilustrasi lapangan kalau belum ada foto.
                    ClipRRect(
                      borderRadius: BorderRadius.circular(YbRadius.md),
                      child: SizedBox(
                        height: 150,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            PbCover(pb: copyPb(pb, photoPaths: _photos)),
                            Positioned(
                              right: 10,
                              bottom: 10,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: YbColors.night.withValues(
                                    alpha: 0.7,
                                  ),
                                  foregroundColor: YbColors.onNight,
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                ),
                                onPressed: _changeCover,
                                icon: const Icon(
                                  Icons.photo_camera_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  _photos.isEmpty
                                      ? 'Pasang sampul'
                                      : 'Ganti sampul',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const FormSection(1, 'Identitas PB', first: true),
                    Row(
                      children: [
                        PhotoCircle(
                          path: _logoPath,
                          size: 64,
                          fallback: const PhotoPlaceholder(),
                          tooltip: 'Ubah logo PB',
                          onTap: () async {
                            final change = await changePhoto(
                              context,
                              ref,
                              title: 'Logo PB',
                              current: _logoPath,
                            );
                            if (change != null) {
                              _edit(() => _logoPath = change.path);
                            }
                          },
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Logo PB tampil di halaman PB.',
                            style: YbText.label(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    LabeledField(
                      label: 'Foto PB',
                      helper: 'Foto pertama jadi sampul di halaman PB. Maksimal 6 foto.',
                      child: PhotoStrip(
                        paths: _photos,
                        onChanged: (paths) => _edit(() => _photos = paths),
                      ),
                    ),
                    LabeledField(
                      label: 'Nama PB',
                      child: TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.words,
                        validator: (v) => (v ?? '').trim().length < 3
                            ? 'Isi nama PB, minimal 3 huruf.'
                            : null,
                      ),
                    ),
                    LabeledField(
                      label: 'Tempat main',
                      child: VenueField(
                        name: _venue,
                        location: _location,
                        markerPath: _logoPath,
                        onNameChanged: () => _edit(() {}),
                        onChanged: (v) => _edit(() => _location = v),
                      ),
                    ),
                    const FormSection(2, 'Tentang PB'),
                    LabeledField(
                      label: 'Deskripsi',
                      optional: true,
                      child: TextFormField(
                        controller: _about,
                        decoration: const InputDecoration(
                          hintText: 'Misal: Main santai tiap Rabu malam, cocok untuk pemula yang ingin rutin.',
                        ),
                        minLines: 3,
                        maxLines: 6,
                        maxLength: 300,
                        textCapitalization: TextCapitalization.sentences,
                      ),
                    ),
                    LabeledField(
                      label: 'Aturan main',
                      optional: true,
                      child: TextFormField(
                        controller: _rules,
                        minLines: 3,
                        maxLines: 6,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          hintText: 'Satu aturan per baris, misal:\nBawa raket sendiri\nDatang 10 menit sebelum sesi',
                        ),
                      ),
                    ),
                    LabeledField(
                      label: 'Tahun berdiri',
                      optional: true,
                      child: TextFormField(
                        controller: _foundedYear,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(4),
                        ],
                        decoration: const InputDecoration(
                          hintText: 'Misal: 2019',
                        ),
                        validator: (v) =>
                            foundedYearError(v ?? '', DateTime.now().year),
                      ),
                    ),
                    const FormSection(3, 'Iuran dan kontak'),
                    LabeledField(
                      label: 'Iuran per sesi',
                      child: TextFormField(
                        controller: _fee,
                        keyboardType: TextInputType.number,
                        inputFormatters: [RupiahInputFormatter()],
                        decoration: rupiahDecoration(),
                        validator: (v) {
                          final amount = parseRupiah(v ?? '');
                          if (amount == null) return 'Isi iuran per sesi.';
                          if (amount > 5000000) {
                            return 'Nominal terlalu besar, cek lagi.';
                          }
                          return null;
                        },
                      ),
                    ),
                    LabeledField(
                      label: 'Cara bayar iuran',
                      optional: true,
                      helper: 'Hanya tampil untuk member, di halaman iuran mereka. Pembayaran tetap di luar app.',
                      child: TextFormField(
                        controller: _paymentInfo,
                        minLines: 2,
                        maxLines: 4,
                        maxLength: 200,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          hintText: 'Misal: Transfer BCA 1234567890 a.n. Bryan, atau tunai saat sesi',
                        ),
                      ),
                    ),
                    LabeledField(
                      label: 'Nomor WhatsApp pengurus',
                      child: TextFormField(
                        controller: _whatsapp,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'[0-9+ -]'),
                          ),
                        ],
                        validator: (v) => normalizeWhatsapp(v ?? '') == null
                            ? 'Isi nomor ponsel yang benar, misalnya 0812 3456 7890.'
                            : null,
                      ),
                    ),
                    YbSwitchTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Terima member baru',
                        style: YbText.body(size: 15, weight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'Kalau dimatikan, halaman PB menampilkan "Slot penuh".',
                        style: YbText.label(),
                      ),
                      value: _open,
                      onChanged: (v) => _edit(() => _open = v),
                    ),
                    const SizedBox(height: 14),
                    YbSwitchTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        'Pakai tes level',
                        style: YbText.body(size: 15, weight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        'Calon member main sekali dulu supaya levelnya cocok.',
                        style: YbText.label(),
                      ),
                      value: _levelTest,
                      onChanged: (v) => _edit(() => _levelTest = v),
                    ),
                    const SizedBox(height: 20),
                    Consumer(
                      builder: (context, ref, _) {
                        final count = ref.watch(
                          manageProvider.select((s) => s.coManagers.length),
                        );
                        return YbCard(
                          key: TourKeys.profileManagers,
                          onTap: () => context.push('/kelola/pengurus'),
                          child: Row(
                            children: [
                              Icon(
                                Icons.admin_panel_settings_outlined,
                                color: YbColors.primary,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Pengurus PB',
                                      style: YbText.body(
                                        size: 15,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      count == 0
                                          ? 'Hanya kamu. Undang pengurus lain.'
                                          : 'Kamu dan $count pengurus lain',
                                      style: YbText.label(),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right, color: YbColors.muted),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: _leave,
                      icon: const Icon(Icons.swap_horiz, size: 20),
                      label: const YbFitLabel('Kembali ke mode pemain'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
