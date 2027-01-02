import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/date_picker.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/court_scene.dart';
import '../../../core/widgets/fit_text.dart' show YbFitLabel, ybNarrow;
import '../../../core/widgets/mascot.dart' show MascotPose;
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/yb_brand.dart' show YbCollapsingTitle;
import '../../../core/widgets/yb_widgets.dart';
import '../../../core/data/load_state.dart';
import '../../manage/data/manage_models.dart'
    show displayWhatsapp, normalizeWhatsapp;
import '../../manage/pages/location_field.dart';
import '../../manage/pages/venue_field.dart';
import '../../manage/pages/manage_widgets.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../payment/payment.dart';
import '../../payment/purchase_channel.dart';
import '../../../core/data/photo_upload.dart';
import '../../../core/widgets/photo.dart'
    show YbPhoto, ZoomablePhoto, changePhoto;
import '../data/competition_models.dart';
import '../state/competition_providers.dart';
import '../widgets/competition_poster.dart';
import 'category_field.dart';
import 'competition_review.dart' show deleteCompetition;
import '../../../core/widgets/delete_button.dart' show YbDeleteButton;

/// Kota lomba dari lokasi peta.
String cityOf(PbLocation l) {
  final city = l.area.isNotEmpty ? l.area : l.label.split(',').last.trim();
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
  late List<CompetitionCategory> _categories = splitCompetitionCategories(
    _original?.categories ?? '',
  );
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
      for (final c in [_title, _organizer, _venue, _fee, _whatsapp, _url]) {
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
    if (_categories.isEmpty) {
      return 'Tambahkan minimal satu kategori yang dipertandingkan.';
    }
    return joinCompetitionCategories(_categories).length > maxCategoriesLength
        ? 'Kategorinya terlalu banyak. Kurangi beberapa.'
        : null;
  }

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
      showFirstError(_form);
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
      categories: joinCompetitionCategories(_categories),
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

  Future<void> _delete(Competition current) async {
    if (await deleteCompetition(context, ref, current, mine: false) &&
        mounted) {
      context.pop();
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
      label:
          '$help, '
          '${value == null ? 'belum dipilih' : competitionDateRange(value, value)}',
      excludeSemantics: true,
      onTap: () => _pick(help, value, set),
      child: PickerField(
        icon: Icons.calendar_month_outlined,
        text: value == null
            ? 'Pilih tanggal'
            : competitionDateRange(value, value),
        empty: value == null,
        onTap: () => _pick(help, value, set),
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
    body: SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: YbFormHeader(title: 'Ubah lomba'),
          ),
          Expanded(
            child: loadFailed(async)
                ? YbOffline(onRetry: () => ref.invalidate(competitionsProvider))
                : !async.hasValue
                ? const Center(child: YbLoading())
                : const YbCourtEmpty(
                    title: 'Lomba tidak ditemukan',
                    message: 'Mungkin sudah dihapus.',
                    pose: MascotPose.jelasin,
                  ),
          ),
        ],
      ),
    ),
  );

  Future<void> _changePoster() async {
    final change = await changePhoto(
      context,
      ref,
      title: 'Poster lomba',
      current: _poster,
    );
    if (change == null || !mounted) return;
    _edit(() {
      _poster = change.path;
      _posterError = null;
    });
  }

  /// Poster dan isian yang sudah ada, seperti nanti terlihat di Info lomba.
  Widget _preview(BuildContext context) {
    final start = _start;
    final end = _end;
    final title = _title.text.trim();
    final place = _location == null
        ? ''
        : [
            _venue.text.trim(),
            cityOf(_location!),
          ].where((t) => t.isNotEmpty).join(', ');
    // Lomba lama yang belum punya poster memakai poster bawaan.
    final drawn = _poster == null && _editing && start != null && end != null;
    final filled = _poster != null || drawn;
    final ink = filled ? YbColors.onNight : YbColors.muted;
    final soft = filled ? YbBrand.nightMuted : YbColors.muted;
    final small = ybNarrow(context);
    final size = small ? const Size(112, 162) : const Size(148, 214);
    final radius = BorderRadius.circular(12);
    final picture = SizedBox.fromSize(
      size: size,
      child: filled
          ? ZoomablePhoto(
              paths: [_poster],
              label: 'Lihat poster',
              child: ClipRRect(
                borderRadius: radius,
                child: drawn
                    ? ExcludeSemantics(
                        child: CompetitionArt(
                          title: title,
                          start: start,
                          end: end,
                        ),
                      )
                    : YbPhoto(
                        path: _poster,
                        alignment: Alignment.topCenter,
                        fallback: ColoredBox(color: YbBrand.nightRaised),
                      ),
              ),
            )
          : Semantics(
              button: true,
              child: Material(
                color: YbColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: radius,
                  side: BorderSide(
                    color: _posterError == null
                        ? YbColors.edge
                        : YbColors.error,
                    width: 1.5,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: _busy ? null : _changePoster,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 40,
                          color: YbColors.primary,
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Tambah poster',
                            style: YbText.display(
                              size: 15,
                              color: YbColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
    final when = start == null
        ? 'Tanggal'
        : competitionDateRange(start, end ?? start);
    return Container(
      color: filled ? YbColors.night : YbColors.primarySoft,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          picture,
          const SizedBox(width: 16),
          Expanded(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: size.height),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Salinan isian di bawahnya, jadi tidak dibacakan lagi.
                  ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Begini di Info lomba',
                          style: YbText.body(size: 12.5, color: soft),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          title.isEmpty ? 'Nama lomba' : title,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: YbText.display(
                            size: small ? 17 : 21,
                            height: 1.2,
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            when,
                            style: YbText.score(
                              size: 27,
                              color: filled && start != null
                                  ? YbColors.accent
                                  : ink,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          place.isEmpty ? 'Tempat lomba' : place,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: YbText.body(size: 13, color: ink),
                        ),
                      ],
                    ),
                  ),
                  if (filled) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _busy ? null : _changePoster,
                      style: YbButtons.onNight
                          .merge(YbButtons.small)
                          .merge(
                            const ButtonStyle(
                              padding: WidgetStatePropertyAll(
                                EdgeInsets.symmetric(horizontal: 10),
                              ),
                            ),
                          ),
                      icon: const Icon(
                        Icons.add_photo_alternate_outlined,
                        size: 18,
                      ),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _poster == null ? 'Tambah poster' : 'Ganti poster',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _page(Competition? current) {
    final title = _editing
        ? 'Ubah lomba'
        : widget.admin
        ? 'Tambah lomba'
        : 'Promosikan lomba';
    // Rilis App Store di iOS tidak menyebut harga (lihat purchase_channel.dart).
    final canBuy =
        ref.watch(purchaseChannelProvider(PaymentKind.promosiLomba)) ==
        PurchaseChannel.inApp;
    Widget inset(List<Widget> children) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
    // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
    final fields = Builder(
      builder: (context) => Form(
        key: _form,
        onChanged: () => _edit(() {}),
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            top: 12,
            bottom: ybScrollBottom(context, 20),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              inset([
                YbFormHeader(
                  title: title,
                  subtitle: _editing
                      ? null
                      : widget.admin
                      ? 'Langsung tayang, tanpa bayar.'
                      : canBuy
                      ? 'Ditinjau dulu. Bayar '
                            '${formatRupiah(Pricing.competitionPromo)} setelah '
                            'disetujui.'
                      : 'Ditinjau dulu sebelum tayang.',
                  trailing: !widget.admin || current == null
                      ? null
                      : YbDeleteButton(
                          tooltip: 'Hapus lomba',
                          quiet: true,
                          onPressed: _busy ? null : () => _delete(current),
                        ),
                ),
                if (current != null)
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: current.status.label,
                          style: YbText.body(
                            size: 14,
                            weight: FontWeight.w600,
                            color: switch (current.status) {
                              CompetitionStatus.tayang => YbColors.success,
                              CompetitionStatus.ditolak => YbColors.error,
                              _ => YbColors.ink,
                            },
                          ),
                        ),
                        if (current.promoted)
                          const TextSpan(text: ' · Promosi berbayar'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: YbText.body(size: 14, color: YbColors.muted),
                  ),
                const SizedBox(height: 24),
                const FormSection(1, 'Poster dan nama', first: true),
              ]),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _preview(context),
                  // Di dalam kolomnya sendiri, supaya isian di bawahnya tidak
                  // bergeser lalu kehilangan pesan galatnya.
                  if (_posterError case final error?)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: FieldError(error),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              inset([
                LabeledField(
                  label: 'Nama lomba',
                  child: TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: _title,
                    inputFormatters: [LengthLimitingTextInputFormatter(80)],
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      hintText: 'Misal: Gesit Open',
                    ),
                    validator: (v) => _required(v, 'Isi nama lombanya.'),
                  ),
                ),
                LabeledField(
                  label: 'Penyelenggara',
                  child: TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: _organizer,
                    inputFormatters: [LengthLimitingTextInputFormatter(80)],
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      hintText: 'Misal: Panitia Gesit Open',
                    ),
                    validator: (v) =>
                        _required(v, 'Isi nama penyelenggara atau panitia.'),
                  ),
                ),
                const FormSection(2, 'Tempat dan tanggal'),
                LabeledField(
                  label: 'Tempat lomba',
                  child: VenueField(
                    name: _venue,
                    location: _location,
                    searchError: 'Cari tempat lombanya atau tempel link Google Maps, lalu pilih hasilnya.',
                    accept: (v) => cityOf(v).isEmpty
                        ? 'Kotanya belum ketemu. Coba tambahkan nama kotanya.'
                        : null,
                    onNameChanged: () => setState(() {}),
                    onChanged: (v) => setState(() => _location = v),
                  ),
                ),
                () {
                  final first = _dateField(
                    'Mulai',
                    _start,
                    'Tanggal mulai',
                    (d) => _start = d,
                  );
                  final last = _dateField(
                    'Selesai',
                    _end,
                    'Tanggal selesai',
                    (d) => _end = d,
                  );
                  // Di layar sempit tanggalnya patah kalau berdampingan.
                  return ybNarrow(context)
                      ? Column(children: [first, last])
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: first),
                            const SizedBox(width: 12),
                            Expanded(child: last),
                          ],
                        );
                }(),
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
                const FormSection(3, 'Kategori dan biaya'),
                CategoryField(
                  categories: _categories,
                  onChanged: (v) => _edit(() {
                    _categories = v;
                    _categoryError = null;
                  }),
                ),
                Text(
                  'Usia dan level bisa beda per kategori.',
                  style: YbText.label(),
                ),
                const SizedBox(height: 16),
                if (_categoryError != null) ...[
                  FieldError(_categoryError!),
                  const SizedBox(height: 16),
                ],
                LabeledField(
                  label: 'Biaya pendaftaran',
                  child: TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: _fee,
                    keyboardType: TextInputType.number,
                    inputFormatters: [RupiahInputFormatter()],
                    decoration: rupiahDecoration(
                      hint: 'Kosongkan kalau gratis',
                    ),
                  ),
                ),
                const FormSection(4, 'Cara mendaftar'),
                LabeledField(
                  label: 'WhatsApp penyelenggara',
                  child: TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: _whatsapp,
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    decoration: const InputDecoration(
                      hintText: 'Misal: 0812 3456 7890',
                    ),
                    validator: (v) => normalizeWhatsapp(v ?? '') == null
                        ? 'Isi nomor WhatsApp yang aktif, misalnya 0812 3456 7890.'
                        : null,
                  ),
                ),
                LabeledField(
                  label: 'Tautan pendaftaran',
                  optional: true,
                  child: TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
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
              ]),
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
      form: true,
      children: [
        if (canToggle) ...[
          Expanded(
            child: OutlinedButton(
              onPressed: _busy ? null : () => _toggle(current),
              child: YbFitLabel(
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
                        ? 'Ajukan lagi'
                        : 'Simpan')
                  : widget.admin
                  ? 'Tayangkan'
                  : 'Ajukan untuk ditinjau',
            ),
          ),
        ),
      ],
    );

    return Scaffold(
      body: YbCollapsingTitle(
        title: title,
        back: true,
        child: SafeArea(
          bottom: false,
          child: YbGlassBottomLayout(body: fields, bar: bar),
        ),
      ),
    );
  }
}
