import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart' show ybMinTap, ybOverlay;
import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../competition/state/competition_providers.dart'
    show myUserKeyProvider;
import '../../pb/data/pb_models.dart';
import '../../pb/state/providers.dart' show sessionProvider;
import '../../pb_plus/pb_plus_models.dart' show PbPlusConfig;
import '../../pb_plus/pb_plus_providers.dart'
    show managedPlusProvider, pbPlusConfigProvider;
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'location_field.dart';
import 'venue_field.dart';
import 'manage_widgets.dart';
import '../../../core/widgets/covers.dart';
import '../../../core/widgets/level_bar.dart';
import '../../../core/widgets/time_wheel.dart';
import '../../pb/pages/pb_card.dart' show pbCoverShade;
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

  /// PB ini baru diteruskan ke akun ini, dan kontaknya belum diisi.
  bool get _newOwner => _pb.manager.whatsapp.isEmpty;
  late final _name = TextEditingController(text: _pb.name);
  late final _venue = TextEditingController(text: _pb.venue);
  late final _district = TextEditingController(text: _pb.district);

  /// Lokasi PB. PB lama tanpa titik tetap punya kecamatan dan kotanya.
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
    text: displayWhatsapp(_newOwner ? _ownNumber : _pb.manager.whatsapp),
  );

  /// Nomor pemilik baru di daftar member PB ini. Baru dipakai sebagai kontak
  /// PB setelah disimpan sendiri di sini.
  String get _ownNumber {
    final me = ref.read(myUserKeyProvider);
    return ref
            .read(manageProvider)
            .members
            .where((m) => me != null && m.account == me)
            .firstOrNull
            ?.whatsapp ??
        '';
  }

  late final _quota = TextEditingController(text: '${_pb.quota}');
  late int _courts = _pb.courts ?? defaultCourts;
  late Set<Level> _levels = {
    for (final l in Level.values)
      if (l.index >= _pb.minLevel.index && l.index <= _pb.maxLevel.index) l,
  };
  late List<PbSession> _sessions = [..._pb.sessions];
  late Set<FeeItem> _covers = _pb.feeCovers;
  late int? _coachFee = _pb.coachFee;
  late bool _open = _pb.openForNewMembers;
  late bool _levelTest = _pb.levelTest;
  late String? _logoPath = _pb.logoPath;
  late List<String> _photos = _pb.photoPaths;
  late final _foundedYear = TextEditingController(
    text: _pb.foundedYear?.toString() ?? '',
  );
  late final _paymentInfo = TextEditingController(text: _pb.paymentInfo ?? '');

  final _contact = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (!_newOwner) return;
    // Yang perlu diisi pemilik baru ada di bagian bawah.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_contact.currentContext case final part?) _show(part);
    });
  }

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
      _quota,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Menggulir ke bagian yang bisa berada di luar layar. Hanya isinya yang
  /// digulir: `Scrollable.ensureVisible` ikut menggeser kepala halaman, dan
  /// itu mengembalikan isinya ke atas. Gulir beranimasi juga tidak jalan selama
  /// kepalanya terbuka.
  void _show(BuildContext part) =>
      Scrollable.of(part).position
          .ensureVisible(part.findRenderObject()!, alignment: 0.3);

  void _save() {
    final wrong = _form.currentState!.validateGranularly();
    if (wrong.isNotEmpty) {
      _show(wrong.first.context);
      return;
    }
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
              // Nama pemilik baru tampil bersama nomornya.
              name: current.manager.whatsapp.isEmpty
                  ? ref.read(sessionProvider)?.name ?? current.manager.name
                  : current.manager.name,
              whatsapp: normalizeWhatsapp(_whatsapp.text)!,
              photoPath: current.manager.photoPath,
            ),
            quota: int.parse(_quota.text.trim()),
            courts: _courts,
            feeCovers: _covers,
            coachFee: _coachFee,
            clearCoachFee: _coachFee == null,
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
            minLevel: _levels.reduce((a, b) => a.index < b.index ? a : b),
            maxLevel: _levels.reduce((a, b) => a.index > b.index ? a : b),
            sessions: [
              for (final s in _sessions)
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

  /// PB Gratis tidak bisa menaikkan kuotanya melewati batas member. Kuota lama
  /// yang sudah lebih besar dibiarkan, supaya perubahan lain tetap tersimpan.
  String? _quotaError(String? text, int? freeLimit) {
    final wrong = memberQuotaError(text);
    if (wrong != null || freeLimit == null) return wrong;
    final typed = int.parse(text!.trim());
    final saved = ref.read(manageProvider).pb?.quota ?? 0;
    return typed > freeLimit && typed > saved
        ? 'PB Gratis sampai $freeLimit member. Lebih dari itu perlu PB Plus.'
        : null;
  }

  /// Sampul = foto pertama. Ganti menimpanya, hapus memajukan foto berikutnya
  /// atau mengembalikan ilustrasi lapangan.
  Future<void> _changeCover() async {
    final change = await changePhoto(
      context,
      ref,
      title: 'Foto sampul PB',
      current: _photos.firstOrNull,
    );
    if (change == null || !mounted) return;
    _edit(() => _photos = [?change.path, ..._photos.skip(1)]);
  }

  /// PB menerima rentang level, jadi yang dipilih selalu bersambung: menekan
  /// di luar rentang melebarkannya, menekan ujungnya mempersempit.
  void _pickLevel(Level level) => _edit(() {
    var low = _levels.reduce((a, b) => a.index < b.index ? a : b).index;
    var high = _levels.reduce((a, b) => a.index > b.index ? a : b).index;
    final i = level.index;
    if (i < low) {
      low = i;
    } else if (i > high) {
      high = i;
    } else if (low == high) {
      return;
    } else if (i == low) {
      low++;
    } else if (i == high) {
      high--;
    } else {
      low = high = i;
    }
    _levels = {...Level.values.sublist(low, high + 1)};
  });

  /// Hari baru memakai jam jadwal yang sudah ada.
  void _toggleDay(int day) => _edit(() {
    if (_sessions.any((s) => s.weekday == day)) {
      _sessions = [
        for (final s in _sessions)
          if (s.weekday != day) s,
      ];
      return;
    }
    final like = _sessions.firstOrNull;
    _sessions = [
      ..._sessions,
      PbSession(
        weekday: day,
        startHour: like?.startHour ?? 19,
        startMinute: like?.startMinute ?? 0,
        endHour: like?.endHour ?? 22,
        endMinute: like?.endMinute ?? 0,
        venue: _venue.text.trim(),
      ),
    ]..sort((a, b) => a.weekday.compareTo(b.weekday));
  });

  Future<void> _pickTime(PbSession s) async {
    final start = await showYbTimeWheel(
      context,
      title: 'Jam mulai ${s.dayName}',
      initialMinutes: s.startHour * 60 + s.startMinute,
    );
    if (start == null || !mounted) return;
    final end = await showYbTimeWheel(
      context,
      title: 'Jam selesai ${s.dayName}',
      initialMinutes: s.endHour * 60 + s.endMinute,
    );
    if (end == null || !mounted) return;
    if (end <= start) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Jam selesai harus setelah jam mulai.')),
        );
      return;
    }
    _edit(
      () => _sessions = [
        for (final x in _sessions)
          if (!identical(x, s))
            x
          else
            PbSession(
              weekday: s.weekday,
              startHour: start ~/ 60,
              startMinute: start % 60,
              endHour: end ~/ 60,
              endMinute: end % 60,
              venue: s.venue,
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pb = ref.watch(manageProvider.select((s) => s.pb));
    if (pb == null) return const SizedBox.shrink();

    return DiscardGuard(dirty: _dirty, child: _page(pb));
  }

  Widget _page(Pb pb) {
    final plans = ref.watch(pbPlusConfigProvider).value;
    final freeLimit = ref.watch(managedPlusProvider)
        ? null
        : (plans ?? PbPlusConfig.fallback).memberLimit;
    return Scaffold(
      body: YbGlassBottomLayout(
        bar: BottomActionBar(
          form: true,
          children: [
            Expanded(
              child: FilledButton(
                onPressed: _save,
                child: const Text('Simpan perubahan'),
              ),
            ),
          ],
        ),
        body: YbCollapsingTitle(
          title: 'Profil PB',
          back: true,
          // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
          child: Builder(
            builder: (context) => Form(
              key: _form,
              onChanged: () => _edit(() {}),
              // Bukan ListView, supaya bagian bawah sudah dibangun dan bisa
              // disorot tur pengurus.
              child: SingleChildScrollView(
                padding: EdgeInsets.only(bottom: ybScrollBottom(context, 20)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _CoverHeader(
                      pb: copyPb(pb, photoPaths: _photos),
                      name: _name.text.trim(),
                      onCover: _changeCover,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const FormSection(1, 'Identitas PB', first: true),
                          PhotoStrip(
                            paths: _photos,
                            onChanged: (paths) => _edit(() => _photos = paths),
                            leading: PhotoTile(
                              icon: Icons.photo_camera_outlined,
                              label: 'Logo',
                              path: _logoPath,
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
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Foto pertama jadi sampul. Maksimal 6.',
                            style: YbText.label(),
                          ),
                          const SizedBox(height: 16),
                          LabeledField(
                            label: 'Nama PB',
                            child: TextFormField(
                              controller: _name,
                              textCapitalization: TextCapitalization.words,
                              autovalidateMode:
                                  AutovalidateMode.onUserInteractionIfError,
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
                          CourtsField(
                            label: 'Lapangan per sesi',
                            value: _courts,
                            onChanged: (v) => _edit(() => _courts = v),
                          ),
                          MemberQuotaField(
                            controller: _quota,
                            note: freeLimit == null
                                ? null
                                : 'PB Gratis sampai $freeLimit member aktif.',
                            validator: (v) => _quotaError(v, freeLimit),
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
                          Text(
                            'Level yang diterima',
                            style: YbText.display(size: 18),
                          ),
                          const SizedBox(height: 8),
                          YbLevelBar(selected: _levels, onTap: _pickLevel),
                          const SizedBox(height: 20),
                          Text('Jadwal rutin', style: YbText.display(size: 18)),
                          const SizedBox(height: 8),
                          YbEqualChips(
                            children: [
                              for (final d in dayNames.entries)
                                YbChoiceChip(
                                  round: true,
                                  label: dayShort[d.key]!,
                                  semanticLabel: d.value,
                                  selected: _sessions.any(
                                    (s) => s.weekday == d.key,
                                  ),
                                  onTap: () => _toggleDay(d.key),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          YbFlatList(
                            children: [
                              for (final s in _sessions)
                                YbListRow(
                                  flat: true,
                                  title: s.dayName,
                                  trailing: ybCompact(context)
                                      ? null
                                      : Text(
                                          s.timeRange,
                                          style: YbText.score(size: 22),
                                        ),
                                  footer: ybCompact(context)
                                      ? Text(
                                          s.timeRange,
                                          style: YbText.score(size: 22),
                                        )
                                      : null,
                                  chevron: false,
                                  onTap: () => _pickTime(s),
                                ),
                            ],
                          ),
                          const SizedBox(height: 16),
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
                              autovalidateMode:
                                  AutovalidateMode.onUserInteractionIfError,
                              validator: (v) => foundedYearError(
                                v ?? '',
                                DateTime.now().year,
                              ),
                            ),
                          ),
                          FormSection(3, 'Iuran dan kontak', key: _contact),
                          LabeledField(
                            label: 'Iuran per sesi',
                            child: TextFormField(
                              controller: _fee,
                              keyboardType: TextInputType.number,
                              inputFormatters: [RupiahInputFormatter()],
                              decoration: rupiahDecoration(),
                              autovalidateMode:
                                  AutovalidateMode.onUserInteractionIfError,
                              validator: (v) {
                                final amount = parseRupiah(v ?? '');
                                if (amount == null) {
                                  return 'Isi iuran per sesi.';
                                }
                                if (amount > maxDue) {
                                  return 'Nominal terlalu besar, cek lagi.';
                                }
                                return null;
                              },
                            ),
                          ),
                          FeeCoversField(
                            value: _covers,
                            onChanged: (v) => _edit(() => _covers = v),
                          ),
                          CoachField(
                            value: _coachFee,
                            fee: parseRupiah(_fee.text),
                            onChanged: (v) => _edit(() => _coachFee = v),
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
                            helper: pb.manager.whatsapp.isEmpty
                                ? 'Baru tampil di halaman PB setelah kamu simpan.'
                                : null,
                            child: TextFormField(
                              controller: _whatsapp,
                              keyboardType: TextInputType.phone,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9+ -]'),
                                ),
                              ],
                              autovalidateMode:
                                  AutovalidateMode.onUserInteractionIfError,
                              validator: (v) =>
                                  normalizeWhatsapp(v ?? '') == null
                                  ? 'Isi nomor ponsel yang benar, misalnya 0812 3456 7890.'
                                  : null,
                            ),
                          ),
                          YbSwitchTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'Terima member baru',
                              style: YbText.body(
                                size: 15,
                                weight: FontWeight.w700,
                              ),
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
                              style: YbText.body(
                                size: 15,
                                weight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              'Calon member main sekali dulu supaya levelnya cocok.',
                              style: YbText.label(),
                            ),
                            value: _levelTest,
                            onChanged: (v) => _edit(() => _levelTest = v),
                          ),
                        ],
                      ),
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

/// Kepala Profil PB: sampulnya seperti di halaman PB, dengan tombol Lihat dan
/// ganti sampul di atasnya.
class _CoverHeader extends StatelessWidget {
  const _CoverHeader({
    required this.pb,
    required this.name,
    required this.onCover,
  });

  final Pb pb;
  final String name;
  final VoidCallback onCover;

  @override
  Widget build(BuildContext context) {
    final white = TextButton.styleFrom(
      foregroundColor: Colors.white,
      textStyle: YbText.body(size: 13, weight: FontWeight.w600),
      minimumSize: Size(48, ybMinTap),
      padding: const EdgeInsets.only(left: 8),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ybOverlay(lightStatus: true, lightNav: YbColors.isDark),
      child: Stack(
        children: [
          Positioned.fill(
            child: ExcludeSemantics(child: PbCover(pb: pb, showLamps: false)),
          ),
          Positioned.fill(child: DecoratedBox(decoration: pbCoverShade())),
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.paddingOf(context).top + 8,
              16,
              10,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 156),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        tooltip: 'Kembali',
                        onPressed: () => Navigator.of(context).maybePop(),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black.withValues(alpha: 0.4),
                          fixedSize: const Size(44, 44),
                        ),
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          size: 22,
                          color: Colors.white,
                        ),
                      ),
                      TextButton(
                        key: TourKeys.profilePreview,
                        style: white,
                        onPressed: () => context.push('/pb/${pb.id}'),
                        child: const Text('Lihat'),
                      ),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: YbFitText(
                            name.isEmpty ? pb.name : name,
                            minSize: 20,
                            maxLines: 3,
                            style: YbText.score(size: 34, color: Colors.white),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        style: white,
                        onPressed: onCover,
                        icon: const Icon(Icons.photo_camera_outlined, size: 20),
                        label: const Text('Sampul'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
