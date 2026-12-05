import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart'
    show displayWhatsapp, normalizeWhatsapp;
import '../../manage/pages/manage_widgets.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../payment/payment.dart';
import '../data/competition_models.dart';
import '../state/competition_providers.dart';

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
  late final Competition? _original = widget.competitionId == null
      ? null
      : ref.read(competitionByIdProvider(widget.competitionId!)).value;
  late final _title = TextEditingController(text: _original?.title ?? '');
  late final _organizer = TextEditingController(
    text: _original?.organizer ?? '',
  );
  late final _city = TextEditingController(text: _original?.city ?? '');
  late final _venue = TextEditingController(text: _original?.venue ?? '');
  late final _categories = TextEditingController(
    text: _original?.categories ?? '',
  );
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

  bool get _editing => widget.competitionId != null;

  @override
  void dispose() {
    for (final c in [
      _title,
      _organizer,
      _city,
      _venue,
      _categories,
      _fee,
      _whatsapp,
      _url,
    ]) {
      c.dispose();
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
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(first) ? first : initial,
      firstDate: first,
      lastDate: _today.add(const Duration(days: 730)),
      helpText: help,
    );
    if (picked == null) return;
    setState(() {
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

  String? _required(String? v, String message) =>
      (v ?? '').trim().isEmpty ? message : null;

  Future<void> _save() async {
    final dates = _checkDates();
    setState(() => _dateError = dates);
    if (!_form.currentState!.validate() || dates != null) return;
    final me = ref.read(myUserKeyProvider) ?? '';
    final url = _url.text.trim();
    final competition = Competition(
      id: _original?.id ?? '',
      title: _title.text.trim(),
      organizer: _organizer.text.trim(),
      city: _city.text.trim(),
      venue: _venue.text.trim(),
      startDate: _start!,
      endDate: _end!,
      registrationDeadline: _deadline!,
      categories: _categories.text.trim(),
      entryFee: parseRupiah(_fee.text) ?? 0,
      contactWhatsapp: normalizeWhatsapp(_whatsapp.text)!,
      registrationUrl: url.isEmpty ? null : webUri(url).toString(),
      status:
          _original?.status ??
          (widget.admin
              ? CompetitionStatus.tayang
              : CompetitionStatus.menungguBayar),
      promoted: _original?.promoted ?? false,
      createdBy: _original?.createdBy ?? me,
      createdAt: _original?.createdAt ?? ref.read(nowProvider)(),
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
    final current = _editing
        ? ref.watch(competitionByIdProvider(widget.competitionId!)).value
        : null;

    if (_editing && _original == null) {
      return Scaffold(
        body: YbNightLayout(
          header: const YbNightHeader(title: 'Ubah lomba'),
          body: const Padding(
            padding: EdgeInsets.all(16),
            child: YbEmptyState(
              icon: Icons.emoji_events_outlined,
              title: 'Lomba tidak ditemukan',
              message: 'Kembali ke daftar Lomba.',
            ),
          ),
        ),
      );
    }

    final title = widget.admin ? 'Tambah lomba' : 'Promosikan lomba';
    // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
    final fields = Builder(
      builder: (context) => Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, ybScrollBottom(context, 20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_editing) ...[
                PageHeader(title: title),
                const SizedBox(height: 8),
                Text(
                  widget.admin
                      ? 'Lomba dari admin langsung tayang tanpa bayar. Isi '
                            'penyelenggara sesuai sumber aslinya.'
                      : 'Lombamu tampil di Info lomba dan Beranda pemain '
                            'setelah biaya promosi '
                            '${formatRupiah(Pricing.competitionPromo)} dibayar.',
                  style: YbText.body(size: 14, color: YbColors.muted),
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
                label: 'Kota',
                child: TextFormField(
                  controller: _city,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: (v) => _required(v, 'Isi kotanya.'),
                ),
              ),
              LabeledField(
                label: 'Tempat',
                helper: 'Nama GOR dan daerahnya.',
                child: TextFormField(
                  controller: _venue,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: (v) => _required(v, 'Isi tempat lombanya.'),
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
              LabeledField(
                label: 'Kategori',
                helper: 'Misalnya: ganda putra umum, tunggal putri U-15.',
                child: TextFormField(
                  controller: _categories,
                  maxLength: 300,
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  validator: (v) =>
                      _required(v, 'Isi kategori yang dipertandingkan.'),
                ),
              ),
              LabeledField(
                label: 'Biaya pendaftaran',
                helper: 'Kosongkan kalau gratis.',
                child: TextFormField(
                  controller: _fee,
                  keyboardType: TextInputType.number,
                  inputFormatters: [RupiahInputFormatter()],
                  decoration: const InputDecoration(prefixText: 'Rp '),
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
                label: 'Tautan pendaftaran (opsional)',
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
                  ? 'Simpan'
                  : widget.admin
                  ? 'Tayangkan'
                  : 'Lanjut ke pembayaran',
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
