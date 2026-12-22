import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/date_picker.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../../core/data/load_state.dart';
import '../../manage/data/manage_models.dart'
    show displayWhatsapp, normalizeWhatsapp;
import '../../manage/pages/location_field.dart';
import '../../manage/pages/manage_widgets.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../payment/payment.dart';
import '../../../core/data/photo_upload.dart';
import '../../../core/widgets/photo.dart' show YbPhoto, changePhoto;
import '../data/competition_models.dart';
import '../state/competition_providers.dart';

/// Kota lomba dari lokasi peta. Wilayah Surabaya (misalnya "Surabaya
/// Timur") disingkat jadi "Surabaya".
String cityOf(PbLocation l) {
  final area = l.area.trim();
  if (area.startsWith('Surabaya')) return 'Surabaya';
  final city = area.isNotEmpty ? area : l.label.split(',').last.trim();
  return city.length > 40 ? city.substring(0, 40).trim() : city;
}

/// Formulir lomba.
/// - Penyelenggara (bawaan): lomba baru menunggu pembayaran, lalu dibawa ke
///   detailnya untuk membayar.
/// - Admin tanpa [competitionId]: lomba langsung tayang, tanpa bayar.
/// - Admin dengan [competitionId]: ubah, turunkan, atau tayangkan lagi.
class CompetitionFormPage extends ConsumerStatefulWidget {
  const CompetitionFormPage({
    super.key,
    this.competitionId,
    this.admin = false,
  });

  final String? competitionId;
  final bool admin;

  @override
  ConsumerState<CompetitionFormPage> createState() =>
      _CompetitionFormPageState();
}

class _CompetitionFormPageState extends ConsumerState<CompetitionFormPage> {
  final _form = GlobalKey<FormState>();

  /// Data yang diubah sudah termuat, jadi [_original] dan kolomnya boleh
  /// dibuat.
  bool _ready = false;
  bool _dirty = false;

  /// Mengubah isian di luar kolom teks; ikut dihitung sebagai perubahan.
  void _edit(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });
  late final Competition? _original = widget.competitionId == null
      ? null
      : ref.read(competitionByIdProvider(widget.competitionId!)).value;
  late final _title = TextEditingController(text: _original?.title ?? '');
  late final _organizer = TextEditingController(
    text: _original?.organizer ?? '',
  );
  late final _venue = TextEditingController(text: _original?.venue ?? '');

  /// Lokasi dari peta. Lomba lama tanpa titik tetap dianggap punya lokasi
  /// (kotanya), supaya bisa diubah tanpa wajib memilih ulang.
  late PbLocation? _location = _original == null
      ? null
      : PbLocation(
          latitude: _original.latitude ?? 0,
          longitude: _original.longitude ?? 0,
          district: '',
          area: _original.city,
          label: _original.city,
          link: _original.mapsUrl,
        );
  late final (Set<String>, String) _splitCategories =
      splitCompetitionCategories(_original?.categories ?? '');
  late final Set<String> _picked = {..._splitCategories.$1};
  late bool _otherOn = _splitCategories.$2.isNotEmpty;
  late final _otherCategory = TextEditingController(text: _splitCategories.$2);
  String? _categoryError;
  late final _fee = TextEditingController(
    text: _original == null || _original.entryFee == 0
        ? ''
        : groupRupiah(_original.entryFee),
  );
  late final _whatsapp = TextEditingController(
    text: _original == null ? '' : displayWhatsapp(_original.contactWhatsapp),
  );
  late final _url = TextEditingController(
    text: _original?.registrationUrl ?? '',
  );
  late DateTime? _start = _original?.startDate;
  late DateTime? _end = _original?.endDate;
  late DateTime? _deadline = _original?.registrationDeadline;
  String? _dateError;
  bool _busy = false;
  late String? _poster = _original?.posterPath;
  String? _posterError;

  bool get _editing => widget.competitionId != null;

  @override
  void dispose() {
    if (_ready) {
      for (final c in [
        _title,
        _organizer,
        _venue,
        _otherCategory,
        _fee,
        _whatsapp,
        _url,
      ]) {
        c.dispose();
      }
    }
    super.dispose();
  }

  DateTime get _today {
    final now = ref.read(nowProvider)();
    return DateTime(now.year, now.month, now.day);
  }

  Future<void> _pick(
    String help,
    DateTime? current,
    ValueChanged<DateTime> set,
  ) async {
    final first = widget.admin
        ? _today.subtract(const Duration(days: 365))
        : _today;
    final initial = current == null || current.isBefore(first)
        ? (_start ?? _today)
        : current;
    final picked = await pickYbDate(
      context,
      title: help,
      initial: initial.isBefore(first) ? first : initial,
      first: first,
      last: _today.add(const Duration(days: 730)),
    );
    if (picked == null || !mounted || picked == current) return;
    _edit(() {
      set(picked);
      _dateError = null;
    });
  }

  String? _checkDates() {
    if (_start == null) return 'Pilih tanggal mulai.';
    if (_end == null) return 'Pilih tanggal selesai.';
    if (_deadline == null) return 'Pilih batas pendaftaran.';
    return competitionDatesError(_start!, _end!, _deadline!);
  }

  String? _checkCategories() {
    if (_picked.isEmpty && !_otherOn) {
      return 'Pilih minimal satu kategori yang dipertandingkan.';
    }
    if (_otherOn && _otherCategory.text.trim().isEmpty) {
      return 'Tulis kategori lainnya, misalnya "Veteran 40+".';
    }
    final joined = _joinedCategories;
    if (joined.length > 300) return 'Kategori terlalu panjang, persingkat.';
    return null;
  }

  String get _joinedCategories =>
      joinCompetitionCategories(_picked, _otherOn ? _otherCategory.text : '');

  String? _required(String? v, String message) =>
      (v ?? '').trim().isEmpty ? message : null;

  Future<void> _save() async {
    final dates = _checkDates();
    final categoryError = _checkCategories();
    final posterError = !widget.admin && _poster == null
        ? 'Tambahkan poster supaya tim bisa meninjau lombamu.'
        : null;
    setState(() {
      _dateError = dates;
      _posterError = posterError;
      _categoryError = categoryError;
    });
    if (!_form.currentState!.validate() ||
        dates != null ||
        categoryError != null ||
        posterError != null) {
      return;
    }
    // Poster diunggah dulu (mode Supabase) supaya terlihat di HP admin.
    if (isLocalPhoto(_poster)) {
      final uploader = ref.read(photoUploaderProvider);
      final me = ref.read(myUserKeyProvider);
      if (uploader != null && me != null) {
        setState(() => _busy = true);
        try {
          _poster = await uploader.upload(
            bucket: 'lomba-media',
            folder: me,
            localPath: _poster!,
          );
        } on Object {
          if (mounted) {
            setState(() => _busy = false);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Poster gagal diunggah. Periksa koneksi, lalu coba lagi.',
                ),
              ),
            );
          }
          return;
        }
      }
    }
    final me = ref.read(myUserKeyProvider) ?? '';
    final url = _url.text.trim();
    // Status bisa berubah selama formulir terbuka, misalnya lewat "Turunkan",
    // jadi yang disimpan status terbaru, bukan status saat formulir dibuka.
    final latest = _original == null
        ? null
        : ref.read(competitionByIdProvider(_original.id)).value ?? _original;
    final competition = Competition(
      id: _original?.id ?? '',
      title: _title.text.trim(),
      organizer: _organizer.text.trim(),
      city: cityOf(_location!),
      venue: _venue.text.trim(),
      latitude: _location!.hasPoint ? _location!.latitude : null,
      longitude: _location!.hasPoint ? _location!.longitude : null,
      mapsUrl: _location!.link,
      startDate: _start!,
      endDate: _end!,
      registrationDeadline: _deadline!,
      categories: _joinedCategories,
      entryFee: parseRupiah(_fee.text) ?? 0,
      contactWhatsapp: normalizeWhatsapp(_whatsapp.text)!,
      registrationUrl: url.isEmpty ? null : webUri(url).toString(),
      // Penyelenggara selalu mengajukan untuk ditinjau; memperbaiki lomba
      // yang ditolak berarti mengajukan ulang.
      status: latest == null
          ? (widget.admin
                ? CompetitionStatus.tayang
                : CompetitionStatus.menungguTinjauan)
          : (!widget.admin && latest.status == CompetitionStatus.ditolak
                ? CompetitionStatus.menungguTinjauan
                : latest.status),
      reviewNote: latest?.reviewNote,
      approvedAt: latest?.approvedAt,
      promoted: latest?.promoted ?? false,
      createdBy: _original?.createdBy ?? me,
      createdAt: _original?.createdAt ?? ref.read(nowProvider)(),
      posterPath: _poster,
    );
    setState(() => _busy = true);
    try {
      final saved = await ref
          .read(competitionsProvider.notifier)
          .save(competition);
      if (!mounted) return;
      if (widget.admin || _editing) {
        // Tanpa pesan mengambang: hasilnya langsung terlihat di daftar, dan
        // pesan itu sempat menutupi tombol bawah halaman berikutnya.
        context.pop();
      } else {
        // Penyelenggara lanjut membayar di detail lombanya.
        context.pushReplacement('/info-lomba/${saved.id}');
      }
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Gagal menyimpan. Periksa koneksi, lalu coba lagi.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle(Competition current) async {
    final takeDown = current.status == CompetitionStatus.tayang;
    if (takeDown) {
      final ok = await confirmDestructive(
        context,
        title: 'Turunkan lomba?',
        message:
            'Lomba ini hilang dari Beranda dan Info lomba. Kamu bisa '
            'menayangkannya lagi kapan saja.',
        confirmLabel: 'Turunkan',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await ref
          .read(competitionsProvider.notifier)
          .setStatus(
            current.id,
            takeDown ? CompetitionStatus.diturunkan : CompetitionStatus.tayang,
          );
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gagal menyimpan. Periksa koneksi, lalu coba lagi.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _dateField(
    String label,
    DateTime? value,
    String help,
    ValueChanged<DateTime> set,
  ) => LabeledField(
    label: label,
    child: Semantics(
      button: true,
      label: '$label, ${value == null ? 'belum dipilih' : shortDate(value)}',
      excludeSemantics: true,
      onTap: () => _pick(help, value, set),
      child: OutlinedButton.icon(
        onPressed: () => _pick(help, value, set),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          foregroundColor: value == null ? YbColors.muted : YbColors.ink,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(YbRadius.md),
          ),
        ),
        icon: const Icon(Icons.event_outlined, size: 20),
        label: Text(
          value == null ? 'Pilih tanggal' : competitionDateRange(value, value),
          style: YbText.body(
            size: 15,
            color: value == null ? YbColors.muted : YbColors.ink,
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final async = _editing
        ? ref.watch(competitionByIdProvider(widget.competitionId!))
        : null;
    if (!_ready) {
      if (async != null && async.value == null) return _unavailable(async);
      _ready = true;
    }
    return DiscardGuard(dirty: _dirty, busy: _busy, child: _page(async?.value));
  }

  /// Lomba yang mau diubah belum bisa ditampilkan: gagal dimuat, masih
  /// memuat, atau memang tidak ada.
  Widget _unavailable(AsyncValue<Competition?> async) => Scaffold(
    body: YbNightLayout(
      header: const YbNightHeader(title: 'Ubah lomba'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (loadFailed(async))
            YbEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Lomba gagal dimuat',
              message: 'Periksa koneksi internet, lalu coba lagi.',
              actionLabel: 'Coba lagi',
              onAction: () => ref.invalidate(competitionsProvider),
            )
          else if (!async.hasValue)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: YbLoading()),
            )
          else
            const YbEmptyState(
              icon: Icons.emoji_events_outlined,
              title: 'Lomba tidak ditemukan',
              message: 'Kembali ke daftar Lomba.',
            ),
        ],
      ),
    ),
  );

  Widget _page(Competition? current) {
    final title = widget.admin ? 'Tambah lomba' : 'Promosikan lomba';
    // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
    final fields = Builder(
      builder: (context) => Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        onChanged: () => _edit(() {}),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, ybScrollBottom(context, 20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_editing) ...[
                YbFormHeader(
                  title: title,
                  subtitle: widget.admin
                      ? 'Lomba dari admin langsung tayang tanpa bayar. Isi '
                            'penyelenggara sesuai sumber aslinya.'
                      : 'Tim YukBadmin meninjau poster dan detailnya dulu. '
                            'Setelah disetujui, bayar promosi '
                            '${formatRupiah(Pricing.competitionPromo)} dan '
                            'lombamu tayang di Info lomba dan Beranda pemain.',
                ),
                const SizedBox(height: 20),
              ],
              if (current != null) ...[
                // Wrap: tag bisa turun ke baris berikut di layar sempit.
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Status', style: YbText.label()),
                    YbTag(
                      current.status.label,
                      tone: current.status == CompetitionStatus.tayang
                          ? YbTagTone.success
                          : YbTagTone.neutral,
                    ),
                    if (current.promoted) const YbTag('Promosi berbayar'),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              LabeledField(
                label: widget.admin ? 'Poster (opsional)' : 'Poster lomba',
                helper: 'Tim memeriksa poster sebelum lomba tayang.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_poster != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(YbRadius.md),
                        child: AspectRatio(
                          aspectRatio: 3 / 4,
                          child: YbPhoto(
                            path: _poster,
                            fallback: ColoredBox(color: YbColors.line),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () async {
                              final change = await changePhoto(
                                context,
                                ref,
                                title: 'Poster lomba',
                                current: _poster,
                              );
                              if (change != null && mounted) {
                                _edit(() {
                                  _poster = change.path;
                                  _posterError = null;
                                });
                              }
                            },
                      icon: const Icon(Icons.image_outlined),
                      label: Text(
                        _poster == null ? 'Pilih poster' : 'Ganti poster',
                      ),
                    ),
                    if (_posterError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          _posterError!,
                          style: YbText.body(size: 13, color: YbColors.error),
                        ),
                      ),
                  ],
                ),
              ),
              LabeledField(
                label: 'Nama lomba',
                child: TextFormField(
                  controller: _title,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: (v) => _required(v, 'Isi nama lombanya.'),
                ),
              ),
              LabeledField(
                label: 'Penyelenggara',
                child: TextFormField(
                  controller: _organizer,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: (v) =>
                      _required(v, 'Isi nama penyelenggara atau panitia.'),
                ),
              ),
              LabeledField(
                label: 'Nama tempat',
                child: TextFormField(
                  controller: _venue,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    hintText: 'Misal: GOR Kertajaya',
                  ),
                  validator: (v) => _required(v, 'Isi nama tempat lombanya.'),
                ),
              ),
              LabeledField(
                label: 'Lokasi',
                child: FormField<PbLocation>(
                  initialValue: _location,
                  validator: (_) =>
                      _location == null || cityOf(_location!).isEmpty
                      ? 'Cari lokasi tempat lomba atau tempel link Google '
                            'Maps, lalu pilih hasilnya.'
                      : null,
                  builder: (field) => LocationField(
                    value: _location,
                    errorText: field.errorText,
                    onChanged: (v) {
                      setState(() {
                        // Nama tempat diisi dari lokasi kalau masih kosong.
                        if (v != null && _venue.text.trim().isEmpty) {
                          _venue.text = v.label.split(',').first.trim();
                        }
                        _location = v;
                      });
                      field.didChange(v);
                    },
                  ),
                ),
              ),
              _dateField(
                'Tanggal mulai',
                _start,
                'Tanggal mulai',
                (d) => _start = d,
              ),
              _dateField(
                'Tanggal selesai',
                _end,
                'Tanggal selesai',
                (d) => _end = d,
              ),
              _dateField(
                'Batas pendaftaran',
                _deadline,
                'Batas pendaftaran',
                (d) => _deadline = d,
              ),
              if (_dateError != null) ...[
                FieldError(_dateError!),
                const SizedBox(height: 16),
              ],
              Text('Kategori', style: YbText.label()),
              const SizedBox(height: 4),
              Text(
                'Pilih semua yang dipertandingkan.',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final o in competitionCategoryOptions)
                    YbChoiceChip(
                      label: o,
                      selected: _picked.contains(o),
                      onTap: () => _edit(() {
                        _picked.contains(o)
                            ? _picked.remove(o)
                            : _picked.add(o);
                        _categoryError = null;
                      }),
                    ),
                  YbChoiceChip(
                    label: 'Lainnya',
                    selected: _otherOn,
                    onTap: () => _edit(() {
                      _otherOn = !_otherOn;
                      _categoryError = null;
                    }),
                  ),
                ],
              ),
              if (_otherOn) ...[
                const SizedBox(height: 12),
                LabeledField(
                  label: 'Kategori lain',
                  child: TextFormField(
                    controller: _otherCategory,
                    decoration: const InputDecoration(
                      hintText:
                          'Misal: Veteran 40+, U-15 (pisahkan dengan koma)',
                    ),
                    maxLength: 150,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) {
                      if (_categoryError != null) {
                        setState(() => _categoryError = null);
                      }
                    },
                  ),
                ),
              ] else
                const SizedBox(height: 18),
              if (_categoryError != null) ...[
                FieldError(_categoryError!),
                const SizedBox(height: 16),
              ],
              LabeledField(
                label: 'Biaya pendaftaran',
                child: TextFormField(
                  controller: _fee,
                  keyboardType: TextInputType.number,
                  inputFormatters: [RupiahInputFormatter()],
                  decoration: const InputDecoration(
                    prefixText: 'Rp ',
                    hintText: 'Kosongkan kalau gratis',
                  ),
                ),
              ),
              LabeledField(
                label: 'WhatsApp penyelenggara',
                helper: 'Pemain menghubungi nomor ini untuk mendaftar.',
                child: TextFormField(
                  controller: _whatsapp,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  validator: (v) => normalizeWhatsapp(v ?? '') == null
                      ? 'Isi nomor WhatsApp yang aktif, misalnya 0812 3456 7890.'
                      : null,
                ),
              ),
              LabeledField(
                label: 'Tautan pendaftaran',
                optional: true,
                child: TextFormField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  validator: (v) {
                    final text = (v ?? '').trim();
                    if (text.isEmpty) return null;
                    return webUri(text) == null
                        ? 'Tautan tidak sah. Salin alamat lengkap dari peramban.'
                        : null;
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final canToggle =
        current != null &&
        (current.status == CompetitionStatus.tayang ||
            current.status == CompetitionStatus.diturunkan);
    final bar = BottomActionBar(
      children: [
        if (canToggle) ...[
          Expanded(
            child: OutlinedButton(
              onPressed: _busy ? null : () => _toggle(current),
              child: Text(
                current.status == CompetitionStatus.tayang
                    ? 'Turunkan'
                    : 'Tayangkan lagi',
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(
              _editing
                  ? (!widget.admin &&
                            _original?.status == CompetitionStatus.ditolak
                        ? 'Ajukan ulang'
                        : 'Simpan')
                  : widget.admin
                  ? 'Tayangkan'
                  : 'Ajukan untuk ditinjau',
            ),
          ),
        ),
      ],
    );

    final content = SafeArea(
      bottom: false,
      child: YbGlassBottomLayout(body: fields, bar: bar),
    );

    return Scaffold(
      body: _editing
          ? YbNightLayout(
              header: const YbNightHeader(title: 'Ubah lomba'),
              body: content,
            )
          : YbCollapsingTitle(title: title, back: true, child: content),
    );
  }
}
