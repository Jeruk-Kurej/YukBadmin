import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/select_mark.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../payment/payment.dart' show PaymentKind;
import '../../payment/purchase_channel.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/state/providers.dart';
import '../../pb_plus/pb_plus_models.dart';
import '../../pb_plus/pb_plus_providers.dart' show pbPlusConfigProvider;
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'location_field.dart';
import 'venue_field.dart';
import 'manage_widgets.dart';
import '../../pb/pages/fee_cards.dart' show FeeNotes;
import '../../pb/pages/pb_card.dart' show PbPhotoCard;
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/pull_down.dart';
import '../../../core/widgets/time_wheel.dart';

/// K1–K3 Daftarkan PB: data dasar, jadwal dan biaya, lalu periksa.
class RegisterPbPage extends ConsumerStatefulWidget {
  const RegisterPbPage({super.key});

  @override
  ConsumerState<RegisterPbPage> createState() => _RegisterPbPageState();
}

class _ScheduleDraft {
  int weekday = 3;
  TimeOfDay start = const TimeOfDay(hour: 19, minute: 0);
  TimeOfDay end = const TimeOfDay(hour: 22, minute: 0);

  bool get valid => end.hour * 60 + end.minute > start.hour * 60 + start.minute;
}

class _RegisterPbPageState extends ConsumerState<RegisterPbPage> {
  static const _stepHints = [
    'Isi data yang dilihat calon member di Cari PB. Nomor WhatsApp dipakai pemain untuk bertanya, jadi pakai nomor yang aktif.',
    'Tulis jadwal rutin dan iuran yang biasa kamu tagih. Semua bisa diubah lagi nanti di Profil PB.',
    'Cek sekali lagi. Tekan baris untuk mengubah. Setelah didaftarkan, PB-mu langsung muncul di Cari PB.',
  ];

  final _basicForm = GlobalKey<FormState>();
  final _feeForm = GlobalKey<FormState>();
  var _step = 0;

  /// Ada data yang sudah diisi. Menutup layar bertanya dulu; mundur antar
  /// langkah tidak, karena isiannya tetap ada.
  var _dirty = false;

  void _edit(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });

  final _name = TextEditingController();
  final _venue = TextEditingController();
  final _district = TextEditingController();

  /// Lokasi dari kolom "Tempat main": titik, kecamatan, dan kotanya.
  PbLocation? _location;
  final _whatsapp = TextEditingController();
  final _sessionFee = TextEditingController();
  final _monthlyFee = TextEditingController();
  final _foundedYear = TextEditingController();
  final _quota = TextEditingController(text: '30');

  final _levels = <Level>{};
  String? _levelError;
  final _schedules = [_ScheduleDraft()];
  String? _scheduleError;
  var _courts = defaultCourts;
  final _types = <MemberType>{MemberType.tetap, MemberType.insidental};
  var _covers = const {FeeItem.lapangan};
  int? _coachFee;

  /// Paket yang dipilih kalau kuotanya melebihi batas PB Gratis.
  bool _wantPlus = true;
  bool _open = true;
  bool _levelTest = false;
  String? _logoPath;

  Future<void> _pickLogo() async {
    final change = await changePhoto(
      context,
      ref,
      title: 'Logo PB',
      current: _logoPath,
    );
    if (change != null) _edit(() => _logoPath = change.path);
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _venue,
      _district,
      _whatsapp,
      _sessionFee,
      _monthlyFee,
      _foundedYear,
      _quota,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _fee => parseRupiah(_sessionFee.text) ?? 0;
  int? get _monthly => parseRupiah(_monthlyFee.text);

  PbPlusConfig get _plans =>
      ref.read(pbPlusConfigProvider).value ?? PbPlusConfig.fallback;

  /// PB Plus bisa dibeli di app ini.
  bool get _canBuyPlus =>
      ref.read(purchaseChannelProvider(PaymentKind.pbPlusBulan)) ==
      PurchaseChannel.inApp;

  int get _typedQuota => int.tryParse(_quota.text.trim()) ?? 0;

  /// Kuota yang diketik melebihi batas member PB Gratis.
  bool get _overLimit => _typedQuota > _plans.memberLimit;

  /// Mendaftar sambil memilih PB Plus. Paketnya dibayar setelah PB terdaftar.
  bool get _choosesPlus => _overLimit && _canBuyPlus && _wantPlus;

  String get _quotaNote {
    final limit = _plans.memberLimit;
    if (!_overLimit) return 'PB Gratis sampai $limit member aktif.';
    return _canBuyPlus
        ? 'Di atas $limit member perlu PB Plus. Paketnya dipilih nanti.'
        : 'PB Gratis sampai $limit member aktif, jadi kuotanya $limit dulu.';
  }

  void _next() {
    if (_step == 0) {
      if (!_basicForm.currentState!.validate()) {
        return showFirstError(_basicForm);
      }
    } else if (_step == 1) {
      final feesOk = _feeForm.currentState!.validate();
      setState(() {
        _levelError = _levels.isEmpty ? 'Pilih minimal satu level.' : null;
        _scheduleError = _schedules.every((s) => s.valid)
            ? null
            : 'Jam selesai harus setelah jam mulai.';
      });
      if (!feesOk || _levelError != null || _scheduleError != null) {
        return showFirstError(_feeForm);
      }
    }
    setState(() => _step++);
  }

  Future<void> _back() async {
    if (_step > 0) return setState(() => _step--);
    if (_dirty && !await confirmDiscard(context)) return;
    if (mounted) context.pop();
  }

  Pb _build() {
    final user = ref.read(sessionProvider);
    // Tanpa PB Plus, kuota tidak menjanjikan tempat yang tidak bisa diisi.
    final quota = _overLimit && !_choosesPlus
        ? _plans.memberLimit
        : _typedQuota;
    final sorted = _levels.toList()..sort((a, b) => a.index.compareTo(b.index));
    final venue = _venue.text.trim();
    return Pb(
      id: 'pb-milikku',
      name: _name.text.trim(),
      venue: venue,
      district: _location?.district ?? _district.text.trim(),
      area: _location?.area ?? '',
      memberCount: 0,
      quota: quota,
      minLevel: sorted.first,
      maxLevel: sorted.last,
      memberTypes: {..._types},
      feePerSession: _fee,
      monthlyFee: _types.contains(MemberType.tetap) ? _monthly : null,
      sessions: [
        for (final s in _schedules)
          PbSession(
            weekday: s.weekday,
            startHour: s.start.hour,
            startMinute: s.start.minute,
            endHour: s.end.hour,
            endMinute: s.end.minute,
            venue: venue,
          ),
      ],
      about: '',
      rules: const [],
      manager: PbManager(
        name: user?.name ?? 'Pengurus',
        whatsapp: normalizeWhatsapp(_whatsapp.text)!,
      ),
      openForNewMembers: _open,
      latitude: _location?.latitude,
      longitude: _location?.longitude,
      artSeed: _name.text.trim().length,
      foundedYear: int.tryParse(_foundedYear.text.trim()),
      levelTest: _levelTest,
      logoPath: _logoPath,
      courts: _courts,
      // Iuran yang belum diisi tidak mengaku mencakup apa pun.
      feeCovers: _fee == 0 ? const {} : _covers,
      coachFee: _coachFee,
    );
  }

  void _submit() {
    final toPlus = _choosesPlus;
    final router = GoRouter.of(context);
    ref.read(manageProvider.notifier).registerPb(_build());
    router.go('/kelola/beranda');
    if (toPlus) router.push('/kelola/paket');
  }

  /// Membuat PB hanya dengan profil. Level, jadwal, dan iuran memakai nilai
  /// awal dan bisa dilengkapi nanti dari Kelola PB.
  void _createNow() {
    if (!_basicForm.currentState!.validate()) {
      return showFirstError(_basicForm);
    }
    if (_levels.isEmpty) _levels.addAll(Level.values);
    _schedules.removeWhere((s) => !s.valid);
    // Paketnya belum dipilih, jadi mulai dari PB Gratis.
    _wantPlus = false;
    if (memberQuotaError(_quota.text) != null) _quota.text = '30';
    ref.read(manageProvider.notifier).registerPb(_build());
    final router = GoRouter.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _fee == 0
              ? 'PB dibuat. Iurannya masih Rp0, lengkapi dulu.'
              : 'PB dibuat. Periksa lagi jadwal dan iurannya.',
        ),
        persist: false,
        action: SnackBarAction(
          label: 'Lengkapi',
          onPressed: () => router.push('/kelola/profil'),
        ),
      ),
    );
    context.go('/kelola/beranda');
  }

  @override
  Widget build(BuildContext context) {
    // Batas PB Gratis dibaca dari server, jadi layarnya ikut saat angkanya tiba.
    ref.watch(pbPlusConfigProvider);
    const titles = ['Daftarkan PB', 'Jadwal dan biaya', 'Periksa data PB'];
    const steps = ['Profil PB', 'Jadwal dan biaya', 'Periksa'];
    return PopScope(
      canPop: _step == 0 && !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    YbFormHeader(title: titles[_step], onBack: _back),
                    const SizedBox(height: 12),
                    Semantics(
                      label: 'Langkah ${_step + 1} dari 3',
                      excludeSemantics: true,
                      child: Row(
                        children: [
                          for (var i = 0; i < 3; i++) ...[
                            if (i > 0) const SizedBox(width: 6),
                            Expanded(
                              child: Container(
                                height: 6,
                                decoration: BoxDecoration(
                                  // Biru malam tidak terlihat di latar
                                  // gelap.
                                  color: i > _step
                                      ? YbColors.line
                                      : YbColors.isDark
                                      ? YbColors.primary
                                      : YbColors.night,
                                  borderRadius: BorderRadius.circular(
                                    YbRadius.pill,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Langkah ${_step + 1} dari 3 · ${steps[_step]}',
                      style: YbText.body(
                        size: 13,
                        color: YbColors.muted,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: YbGlassBottomLayout(
                  // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
                  body: Builder(
                    builder: (context) {
                      final bottom = ybScrollBottom(context, 20);
                      return IndexedStack(
                        index: _step,
                        children: [
                          _basicStep(bottom),
                          _scheduleStep(bottom),
                          _reviewStep(bottom),
                        ],
                      );
                    },
                  ),
                  bar: BottomActionBar(
                    children: [
                      // Langkah pertama: PB bisa langsung dibuat, sisanya diisi
                      // nanti.
                      if (_step == 0) ...[
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                            ),
                            onPressed: _createNow,
                            child: const YbFitLabel('Buat sekarang'),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      if (_step == 1) ...[
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                            ),
                            onPressed: _back,
                            child: const Text('Kembali'),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton(
                          onPressed: _step == 2 ? _submit : _next,
                          child: Text(_step == 2 ? 'Daftarkan PB' : 'Lanjut'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _basicStep(double bottom) {
    final user = ref.watch(sessionProvider);
    final stacked = ybStacked(context);
    const linked = YbTag(
      'Terhubung',
      tone: YbTagTone.success,
      icon: Icons.check_rounded,
    );
    return Form(
      key: _basicForm,
      onChanged: () => _edit(() {}),
      child: SingleChildScrollView(
        // Bukan ListView: kolom yang belum terlihat harus tetap dibangun
        // supaya ikut divalidasi.
        padding: EdgeInsets.fromLTRB(16, 20, 16, bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StepHint(_stepHints[0]),
            const SizedBox(height: 16),
            Row(
              children: [
                PhotoCircle(
                  path: _logoPath,
                  fallback: const PhotoPlaceholder(),
                  tooltip: 'Unggah logo PB',
                  onTap: _pickLogo,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          text: _logoPath == null
                              ? 'Unggah logo PB'
                              : 'Logo PB',
                          children: [
                            TextSpan(
                              text: ' (opsional)',
                              style: YbText.label(),
                            ),
                          ],
                        ),
                        style: YbText.body(size: 15, weight: FontWeight.w700),
                      ),
                      Text(
                        'Logo membantu calon member mengenali PB-mu.',
                        style: YbText.label(),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            YbCard(
              look: YbCardLook.soft,
              child: Row(
                children: [
                  YbAvatar(user?.initials ?? '?'),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.name ?? '-',
                          style: YbText.body(size: 15, weight: FontWeight.w700),
                        ),
                        Text('Masuk sebagai pengurus', style: YbText.label()),
                        if (stacked) ...[const SizedBox(height: 8), linked],
                      ],
                    ),
                  ),
                  if (!stacked) linked,
                ],
              ),
            ),
            const SizedBox(height: 18),
            LabeledField(
              label: 'Nama PB',
              child: TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  hintText: 'Misal: PB Garuda Muda',
                ),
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
            LabeledField(
              label: 'Nomor WhatsApp pengurus',
              helper: 'Pemain menghubungi nomor ini untuk bergabung.',
              child: TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _whatsapp,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+ -]')),
                ],
                decoration: const InputDecoration(
                  hintText: 'Misal: 0812 3456 7890',
                ),
                validator: (v) => normalizeWhatsapp(v ?? '') == null
                    ? 'Isi nomor ponsel yang benar, misalnya 0812 3456 7890.'
                    : null,
              ),
            ),
            LabeledField(
              label: 'Tahun berdiri',
              optional: true,
              child: TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _foundedYear,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: const InputDecoration(hintText: 'Misal: 2019'),
                validator: (v) =>
                    foundedYearError(v ?? '', DateTime.now().year),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scheduleStep(double bottom) {
    return Form(
      key: _feeForm,
      onChanged: () => _edit(() {}),
      child: SingleChildScrollView(
        // Bukan ListView: kolom yang belum terlihat harus tetap dibangun
        // supaya ikut divalidasi.
        padding: EdgeInsets.fromLTRB(16, 20, 16, bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _StepHint(_stepHints[1]),
            const SizedBox(height: 16),
            const FieldLabel('Level pemain di PB'),
            const SizedBox(height: 8),
            YbEqualChips(
              letters: 1,
              children: [
                for (final level in Level.values)
                  YbChoiceChip(
                    round: true,
                    label: level.label,
                    semanticLabel: 'Level ${level.label}',
                    selected: _levels.contains(level),
                    onTap: () => _edit(() {
                      if (!_levels.add(level)) _levels.remove(level);
                      _levelError = null;
                    }),
                  ),
              ],
            ),
            if (_levelError != null) FieldError(_levelError!),
            const SizedBox(height: 6),
            Text(
              'Pilih level terendah dan tertinggi. F untuk yang baru mulai, S paling mahir.',
              style: YbText.label(),
            ),
            const SizedBox(height: 18),
            Text('Jadwal rutin', style: YbText.display(size: 17)),
            const SizedBox(height: 10),
            for (final (i, s) in _schedules.indexed) ...[
              _ScheduleRow(
                draft: s,
                onChanged: () => _edit(() => _scheduleError = null),
                onRemove: _schedules.length == 1
                    ? null
                    : () => _edit(() => _schedules.removeAt(i)),
              ),
              const SizedBox(height: 8),
            ],
            if (_scheduleError != null) FieldError(_scheduleError!),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _schedules.length >= 7
                  ? null
                  : () => _edit(() => _schedules.add(_ScheduleDraft())),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Tambah jadwal lain'),
            ),
            const SizedBox(height: 18),
            LabeledField(
              label: 'Jumlah lapangan per sesi',
              helper:
                  'Kuota tiap sesi jadi ${idealPlayers(_courts)} orang, '
                  '$idealPerCourt orang per lapangan.\n'
                  'Keduanya bisa diganti di tiap sesi.',
              child: CourtsField(
                label: 'Jumlah lapangan per sesi',
                value: _courts,
                onChanged: (v) => _edit(() => _courts = v),
              ),
            ),
            Text('Biaya', style: YbText.display(size: 17)),
            const SizedBox(height: 10),
            const FieldLabel('Jenis member yang diterima'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final type in MemberType.values)
                  YbChoiceChip(
                    label: type.label,
                    selected: _types.contains(type),
                    onTap: () => _edit(() {
                      // Minimal satu jenis harus tetap terpilih.
                      if (_types.contains(type)) {
                        if (_types.length > 1) _types.remove(type);
                      } else {
                        _types.add(type);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Iuran per sesi',
              child: TextFormField(
                autovalidateMode: AutovalidateMode.onUserInteraction,
                controller: _sessionFee,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter()],
                decoration: rupiahDecoration(hint: 'Misal: 150.000'),
                validator: (v) {
                  final amount = parseRupiah(v ?? '');
                  if (amount == null) {
                    return 'Isi iuran per sesi. Tulis 0 kalau gratis.';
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
              fee: parseRupiah(_sessionFee.text),
              onChanged: (v) => _edit(() => _coachFee = v),
            ),
            if (_types.contains(MemberType.tetap))
              LabeledField(
                label: 'Iuran bulanan member tetap',
                optional: true,
                child: TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _monthlyFee,
                  keyboardType: TextInputType.number,
                  inputFormatters: [RupiahInputFormatter()],
                  decoration: rupiahDecoration(hint: 'Misal: 300.000'),
                  validator: (v) => (parseRupiah(v ?? '') ?? 0) > 50000000
                      ? 'Nominal terlalu besar, cek lagi.'
                      : null,
                ),
              ),
            MemberQuotaField(controller: _quota, note: _quotaNote),
            YbSwitchTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Terima member baru',
                style: YbText.body(size: 15, weight: FontWeight.w700),
              ),
              subtitle: Text(
                'Matikan kalau kuota sedang penuh.',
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
          ],
        ),
      ),
    );
  }

  Widget _reviewStep(double bottom) {
    // Langkah ini baru dibangun setelah dua langkah sebelumnya lolos validasi.
    if (_step < 2) return const SizedBox.shrink();
    final pb = _build();
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 20, 16, bottom),
      children: [
        _StepHint(_stepHints[2]),
        const SizedBox(height: 20),
        if (_overLimit && _canBuyPlus) ...[
          const YbSectionTitle('Pilih paket'),
          const SizedBox(height: 10),
          _PlanPicker(
            config: _plans,
            quota: _typedQuota,
            plus: _wantPlus,
            onChanged: (plus) => _edit(() => _wantPlus = plus),
          ),
          const SizedBox(height: 8),
          Text(
            _wantPlus
                ? 'Dibayar sesudah PB terdaftar.'
                : 'Bisa naik ke PB Plus kapan saja.',
            style: YbText.label(),
          ),
          const SizedBox(height: 24),
        ],
        YbSectionTitle('Pratinjau di Cari PB'),
        const SizedBox(height: 10),
        // Kartu sama dengan di Cari PB; belum bisa dibuka sebelum didaftarkan.
        IgnorePointer(child: PbPhotoCard(pb: pb)),
        const SizedBox(height: 24),
        YbSectionTitle('Ringkasan'),
        const SizedBox(height: 10),
        YbGroup(
          look: YbCardLook.soft,
          children: [
            _ReviewRow(
              label: 'Lokasi',
              value: '${pb.venue}, ${pb.district}',
              onEdit: () => setState(() => _step = 0),
            ),
            _ReviewRow(
              label: 'Level dan kuota',
              value: 'Level ${pb.levelRange} · kuota ${pb.quota} member',
              onEdit: () => setState(() => _step = 1),
            ),
            _ReviewRow(
              label: 'Jadwal',
              value: [
                for (final s in pb.sessions) '${s.dayName} · ${s.timeRange}',
                '$_courts lapangan, kuota ${idealPlayers(_courts)} '
                    'per sesi',
              ].join('\n'),
              onEdit: () => setState(() => _step = 1),
            ),
            _ReviewRow(
              label: 'Biaya',
              value: [
                '${formatRupiah(pb.feePerSession)} per sesi',
                if (pb.monthlyFee != null)
                  '${formatRupiah(pb.monthlyFee!)} per bulan (member tetap)',
                ...pb.feeNotes,
              ].join('\n'),
              onEdit: () => setState(() => _step = 1),
            ),
            _ReviewRow(
              label: 'Lainnya',
              value: [
                if (pb.foundedYear != null) 'Berdiri sejak ${pb.foundedYear}',
                pb.levelTest ? 'Pakai tes level' : 'Tanpa tes level',
              ].join('\n'),
              onEdit: () => setState(() => _step = 1),
            ),
            _ReviewRow(
              label: 'Kontak',
              value: displayWhatsapp(pb.manager.whatsapp),
              onEdit: () => setState(() => _step = 0),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: YbColors.surface,
            borderRadius: BorderRadius.circular(YbRadius.lg),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tampil di Cari PB',
                      style: YbText.body(weight: FontWeight.w700),
                    ),
                    Text(
                      'Setelah didaftarkan, pemain bisa menemukan PB-mu.',
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              YbTag(
                pb.openForNewMembers ? 'Buka' : 'Slot penuh',
                tone: pb.openForNewMembers
                    ? YbTagTone.success
                    : YbTagTone.neutral,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// PB Plus atau PB Gratis, untuk PB yang kuotanya melebihi batas PB Gratis.
class _PlanPicker extends StatelessWidget {
  const _PlanPicker({
    required this.config,
    required this.quota,
    required this.plus,
    required this.onChanged,
  });

  final PbPlusConfig config;

  /// Kuota yang diketik.
  final int quota;
  final bool plus;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final tiles = [
      _tile(true, 'PB Plus', quota, config.priceMonth),
      _tile(false, 'PB Gratis', config.memberLimit, 0),
    ];
    // Huruf HP sangat besar: ditumpuk, supaya tulisannya tidak terpotong.
    if (ybStacked(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: tiles,
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [for (final t in tiles) Expanded(child: t)],
      ),
    );
  }

  Widget _tile(bool value, String name, int members, int price) {
    final on = value == plus;
    final amount = formatRupiah(price);
    void tap() => onChanged(value);
    return Semantics(
      container: true,
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: on,
      label: '$name, kuota $members member, $amount per bulan',
      excludeSemantics: true,
      onTap: tap,
      child: Material(
        color: on ? YbColors.accentSoft : YbColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(YbRadius.lg),
          side: BorderSide(
            color: on ? YbDepth.popEdge : YbColors.line,
            width: on ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: YbText.body(size: 15, weight: FontWeight.w700),
                      ),
                    ),
                    SelectMark(selected: on, single: true, size: 22),
                  ],
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    amount,
                    softWrap: false,
                    style: YbText.score(size: 30),
                  ),
                ),
                Text('per bulan', style: YbText.label()),
                const SizedBox(height: 6),
                Text(
                  'Kuota $members member',
                  style: YbText.body(size: 14, weight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow({
    required this.draft,
    required this.onChanged,
    this.onRemove,
  });

  final _ScheduleDraft draft;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  Future<void> _pick(BuildContext context, {required bool start}) async {
    final current = start ? draft.start : draft.end;
    final minutes = await showYbTimeWheel(
      context,
      title: start ? 'Jam mulai' : 'Jam selesai',
      initialMinutes: current.hour * 60 + current.minute,
    );
    if (minutes == null) return;
    final picked = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
    if (start) {
      draft.start = picked;
    } else {
      draft.end = picked;
    }
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return YbCard(
      look: YbCardLook.soft,
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Align(
              alignment: Alignment.centerLeft,
              child: YbPullDown<int>(
                value: draft.weekday,
                style: YbPullDownStyle.pill,
                semanticLabel: 'Hari',
                options: [for (final d in dayNames.entries) (d.key, d.value)],
                onChanged: (d) {
                  draft.weekday = d;
                  onChanged();
                },
              ),
            ),
          ),
          TextButton(
            onPressed: () => _pick(context, start: true),
            child: Text(
              formatTimeOfDay(draft.start),
              style: YbText.body(size: 15, weight: FontWeight.w700),
              semanticsLabel: 'Jam mulai ${formatTimeOfDay(draft.start)}',
            ),
          ),
          Text('–', style: YbText.body(color: YbColors.muted)),
          TextButton(
            onPressed: () => _pick(context, start: false),
            child: Text(
              formatTimeOfDay(draft.end),
              style: YbText.body(size: 15, weight: FontWeight.w700),
              semanticsLabel: 'Jam selesai ${formatTimeOfDay(draft.end)}',
            ),
          ),
          if (onRemove != null)
            YbDeleteButton(
              tooltip: 'Hapus jadwal ini',
              quiet: true,
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({
    required this.label,
    required this.value,
    required this.onEdit,
  });

  final String label;
  final String value;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      hint: 'Tekan untuk mengubah $label',
      child: YbListRow(
        title: label,
        subtitle: value,
        // Semua yang akan didaftarkan harus terbaca utuh.
        subtitleMaxLines: null,
        onTap: onEdit,
      ),
    );
  }
}

/// Petunjuk singkat di awal tiap langkah. Hasil UAT: pendaftaran PB adalah
/// task yang paling butuh bantuan. Ditaruh di dalam area gulir supaya tidak
/// memakan ruang form saat keyboard terbuka.
class _StepHint extends StatelessWidget {
  const _StepHint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: YbColors.surface,
        borderRadius: BorderRadius.circular(YbRadius.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 20, color: YbColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
          ),
        ],
      ),
    );
  }
}
