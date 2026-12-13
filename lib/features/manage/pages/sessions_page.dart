import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/pb_models.dart' show dayNames, dayShort;
import '../data/manage_models.dart';
import '../data/repeat.dart';
import '../state/manage_providers.dart';
import 'manage_shell.dart' show formatSessionDate, rsvpSummary;
import 'pb_picker.dart';
import 'manage_widgets.dart';

/// K7 Jadwal sesi.
class SchedulePage extends ConsumerStatefulWidget {
  const SchedulePage({super.key});

  @override
  ConsumerState<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends ConsumerState<SchedulePage> {
  var _showPast = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final now = ref.watch(nowProvider)();
    final list = _showPast ? state.past(now) : state.upcoming(now);

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Jadwal',
        back: false,
        trailing: YbNightPill(
          key: TourKeys.scheduleCreate,
          icon: Icons.add_rounded,
          label: 'Buat sesi',
          onPressed: () => showCreateSessionSheet(context),
        ),
        bottom: PbModeLine(
          detail: '${state.upcoming(now).length} sesi mendatang',
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
          children: [
            YbSegmented<bool>(
              options: const [
                (false, 'Mendatang', null),
                (true, 'Riwayat', null),
              ],
              selected: _showPast,
              onChanged: (v) => setState(() => _showPast = v),
            ),
            const SizedBox(height: 12),
            if (list.isEmpty)
              YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.calendar_today_outlined,
                title: _showPast
                    ? 'Belum ada sesi yang lewat'
                    : 'Belum ada sesi mendatang',
                message: _showPast
                    ? 'Sesi yang sudah selesai akan muncul di sini.'
                    : 'Buat sesi supaya kehadiran dan iurannya bisa dicatat.',
                actionLabel: _showPast ? null : 'Buat sesi',
                onAction: () => showCreateSessionSheet(context),
              ),
            for (final (i, e) in list.indexed) ...[
              if (!_showPast &&
                  (i == 0 ||
                      _weekGroup(list[i - 1].start, now) !=
                          _weekGroup(e.start, now)))
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                  child: Semantics(
                    header: true,
                    child: Text(
                      _weekGroup(e.start, now),
                      style: YbText.body(size: 14, weight: FontWeight.w700),
                    ),
                  ),
                ),
              _SessionCard(
                event: e,
                memberCount: state.members.length,
                now: now,
                tourTarget: i == 0 && !_showPast,
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

/// Judul kelompok sesi mendatang. Minggu dimulai hari Senin.
String _weekGroup(DateTime start, DateTime now) {
  final monday = DateTime.utc(now.year, now.month, now.day - now.weekday + 1);
  final days = DateTime.utc(
    start.year,
    start.month,
    start.day,
  ).difference(monday).inDays;
  if (days < 7) return 'Minggu ini';
  return days < 14 ? 'Minggu depan' : 'Setelahnya';
}

class _SessionCard extends ConsumerWidget {
  const _SessionCard({
    required this.event,
    required this.memberCount,
    required this.now,
    this.tourTarget = false,
  });

  /// Kartu pertama disorot tur pengurus.
  final bool tourTarget;
  final SessionEvent event;
  final int memberCount;
  final DateTime now;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(manageProvider.notifier);
    final message = event.attendanceSaved || event.dues.isNotEmpty
        ? 'Catatan kehadiran dan iuran sesi ini, termasuk yang sudah dibayar, ikut terhapus dan tidak bisa dikembalikan.'
        : 'Sesi ${event.title} akan dihapus dari jadwal.';
    final later = notifier.laterInSeries(event);
    if (later.isEmpty) {
      final ok = await confirmDestructive(
        context,
        title: 'Hapus sesi ini?',
        message: message,
        confirmLabel: 'Hapus',
      );
      if (ok) notifier.removeEvent(event.id);
      return;
    }
    var alsoLater = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => YbAlertCard(
          title: const Text('Hapus sesi berulang?'),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  YbChoiceChip(
                    label: 'Sesi ini saja',
                    selected: !alsoLater,
                    onTap: () => setState(() => alsoLater = false),
                  ),
                  YbChoiceChip(
                    label: 'Ini dan ${later.length} berikutnya',
                    selected: alsoLater,
                    onTap: () => setState(() => alsoLater = true),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Batal', textAlign: TextAlign.center),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: YbColors.error),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Hapus', textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    notifier.removeEvents({event.id, if (alsoLater) ...later.map((e) => e.id)});
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = formatSessionDate(event.start, now);
    final today = label == 'Hari ini';
    final perOrang = ref.watch(
      manageProvider.select((s) => s.duesSystem.timing == DuesTiming.perOrang),
    );
    final status = event.attendanceSaved
        ? '${event.attendees.length} dari $memberCount member hadir'
        : event.rsvps.isNotEmpty
        ? 'Konfirmasi: ${rsvpSummary(event)}'
        : 'Kehadiran belum dicatat';

    return YbCard(
      look: YbCardLook.edged,
      highlight: today,
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DateTile(date: event.start),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      today ? 'Hari ini · ${event.title}' : event.title,
                      style: YbText.body(size: 16, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${event.timeRange} · ${event.venue}'
                      '${seriesOf(event.id) == null ? '' : ' · Berulang'}',
                      style: YbText.body(size: 14, color: YbColors.muted),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      status,
                      style: YbText.body(size: 13, weight: FontWeight.w500),
                    ),
                    if (!event.start.isBefore(now)) _QuotaLink(event: event),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Hapus sesi',
                onPressed: () => _delete(context, ref),
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: YbColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton(
                    key: tourTarget ? TourKeys.firstSessionAttendance : null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      // Bantalan bawaan terlalu lebar untuk setengah kartu.
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () =>
                        context.push('/sesi/${event.id}/kehadiran'),
                    child: Text(
                      event.attendanceSaved
                          ? 'Ubah kehadiran'
                          : 'Catat kehadiran',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => context.push(
                      perOrang && event.attendanceSaved && !event.billsSent
                          ? '/sesi/${event.id}/pemakaian'
                          : '/sesi/${event.id}/iuran',
                    ),
                    child: Text(
                      perOrang && event.attendanceSaved && !event.billsSent
                          ? 'Pemakaian'
                          : 'Iuran',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Kuota 16 · Ubah" atau "Atur kuota" di kartu sesi mendatang.
class _QuotaLink extends ConsumerWidget {
  const _QuotaLink({required this.event});

  final SessionEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quota = event.quota;
    return Semantics(
      button: true,
      label: quota == null
          ? 'Atur kuota pemain'
          : 'Ubah kuota pemain, sekarang $quota',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(YbRadius.sm),
        onTap: () => _editQuota(context, ref),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.groups_outlined, size: 16, color: YbColors.primary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  quota == null ? 'Atur kuota' : 'Kuota $quota · Ubah',
                  style: YbText.body(
                    size: 13,
                    weight: FontWeight.w600,
                    color: YbColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editQuota(BuildContext context, WidgetRef ref) async {
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<({int? quota})>(
      context: context,
      builder: (_) => TextControllerScope(
        initialText: event.quota?.toString() ?? '',
        builder: (context, controller) => YbAlertCard(
          title: Text('Kuota pemain', style: YbText.display(size: 18)),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                hintText: 'Misal: 16. Kosongkan kalau tanpa batas',
                helperText:
                    'Kalau ditambah, daftar tunggu otomatis masuk. Yang sudah '
                    'ikut tidak dikeluarkan walaupun kuota dikurangi.',
                helperMaxLines: 3,
              ),
              validator: quotaError,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Batal', style: YbText.body(weight: FontWeight.w700)),
            ),
            TextButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.of(context)
                      .pop((quota: parseQuota(controller.text)));
                }
              },
              child: Text(
                'Simpan',
                style: YbText.body(
                  color: YbColors.primary,
                  weight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      ref.read(manageProvider.notifier).setQuota(event.id, result.quota);
    }
  }
}

/// Kotak tanggal hijau limau seperti di kartu sesi Beranda.
class _DateTile extends StatelessWidget {
  const _DateTile({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: YbColors.accent,
        borderRadius: BorderRadius.circular(YbRadius.md),
      ),
      child: Column(
        children: [
          Text(
            dayNames[date.weekday]!.substring(0, 3).toUpperCase(),
            style: YbText.body(
              size: 11,
              weight: FontWeight.w700,
              color: YbColors.onAccent,
            ),
          ),
          Text(
            '${date.day}',
            style: YbText.score(size: 22, color: YbColors.onAccent),
          ),
        ],
      ),
    );
  }
}

/// Jenis sesi yang umum di PB. Nama sesi tetap bisa ditulis bebas.
const sessionKinds = ['Latihan rutin', 'Sparing', 'Main bareng'];

/// Pilihan "Sampai" untuk sesi berulang, dalam bulan. Paling jauh 1 tahun
/// supaya jadwal tidak menumpuk tanpa ujung.
enum _Span {
  month1(1, '1 bulan'),
  month3(3, '3 bulan'),
  month6(6, '6 bulan'),
  year1(12, '1 tahun'),
  date(0, 'Pilih tanggal…');

  const _Span(this.months, this.label);
  final int months;
  final String label;
}

/// K15 Buat sesi.
Future<void> showCreateSessionSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (_) => const _CreateSessionSheet(),
    );

class _CreateSessionSheet extends ConsumerStatefulWidget {
  const _CreateSessionSheet();

  @override
  ConsumerState<_CreateSessionSheet> createState() =>
      _CreateSessionSheetState();
}

class _CreateSessionSheetState extends ConsumerState<_CreateSessionSheet> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(text: 'Latihan rutin');
  late final _venue = TextEditingController(
    text: ref.read(manageProvider).pb?.venue ?? '',
  );
  final _quota = TextEditingController();
  late DateTime _date = _today.add(const Duration(days: 1));
  var _start = const TimeOfDay(hour: 19, minute: 0);
  var _end = const TimeOfDay(hour: 21, minute: 0);
  String? _timeError;
  var _rule = RepeatRule.none;
  var _span = _Span.month1;
  DateTime? _endDate;
  final _every = TextEditingController(text: '1');
  var _unit = RepeatUnit.week;
  var _days = <int>{};

  /// Hari terpilih untuk pengulangan khusus; bawaannya hari tanggal mulai.
  Set<int> get _chosenDays => _days.isEmpty ? {_date.weekday} : _days;

  DateTime get _until =>
      _span == _Span.date ? _endDate ?? _date : addMonths(_date, _span.months);

  List<DateTime> get _dates => repeatDates(
    start: _date,
    rule: _rule,
    until: _until,
    every: int.tryParse(_every.text) ?? 1,
    unit: _unit,
    days: _chosenDays,
  );

  String? get _repeatError {
    if (_rule == RepeatRule.none) return null;
    final count = _dates.length;
    if (count == 0) {
      return 'Tidak ada tanggal yang cocok. Pilih hari lain atau majukan "Sampai".';
    }
    if (count > maxRepeat) {
      return 'Lebih dari $maxRepeat sesi. Dekatkan "Sampai" atau jarangkan pengulangannya.';
    }
    return null;
  }

  Future<void> _pickEndDate() async {
    final current = _until;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isBefore(_date) ? _date : current,
      firstDate: _date,
      lastDate: addMonths(_date, 12),
      helpText: 'Ulangi sampai',
    );
    if (picked != null) {
      setState(() {
        _endDate = picked;
        _span = _Span.date;
      });
    }
  }

  /// Pilihan yang langsung terbuka ke bawah.
  Widget _dropdown<T>({
    required Key key,
    required T value,
    required Map<T, String> items,
    required ValueChanged<T> onChanged,
  }) => InputDecorator(
    decoration: const InputDecoration(
      contentPadding: EdgeInsets.symmetric(horizontal: 14),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        key: key,
        value: value,
        isExpanded: true,
        itemHeight: null,
        dropdownColor: YbColors.surface,
        borderRadius: BorderRadius.circular(YbRadius.md),
        style: YbText.body(size: 15),
        selectedItemBuilder: (context) => [
          for (final label in items.values)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
        ],
        items: [
          for (final e in items.entries)
            DropdownMenuItem(
              value: e.key,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(e.value),
              ),
            ),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    ),
  );

  List<Widget> _repeatFields() => [
    LabeledField(
      label: 'Ulangi',
      child: _dropdown<RepeatRule>(
        key: const Key('ulangi'),
        value: _rule,
        items: {
          for (final rule in RepeatRule.values) rule: repeatLabel(rule, _date),
        },
        onChanged: (rule) => setState(() {
          _rule = rule;
          // Setahun sekali baru berarti kalau rentangnya setahun.
          if (rule == RepeatRule.yearly) _span = _Span.year1;
        }),
      ),
    ),
    if (_rule == RepeatRule.custom) ...[
      LabeledField(
        label: 'Ulangi setiap',
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 80,
              child: TextFormField(
                key: const Key('jarak'),
                controller: _every,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final n = int.tryParse(v ?? '') ?? 0;
                  return n >= 1 && n <= 30 ? null : 'Isi 1–30';
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _dropdown<RepeatUnit>(
                key: const Key('satuan'),
                value: _unit,
                items: {for (final u in RepeatUnit.values) u: u.label},
                onChanged: (u) => setState(() => _unit = u),
              ),
            ),
          ],
        ),
      ),
      if (_unit == RepeatUnit.week)
        LabeledField(
          label: 'Pada hari',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final day in dayNames.keys)
                YbChoiceChip(
                  label: dayShort[day]!,
                  selected: _chosenDays.contains(day),
                  onTap: () => setState(() {
                    final next = {..._chosenDays};
                    if (!next.remove(day)) next.add(day);
                    _days = next;
                  }),
                ),
            ],
          ),
        ),
    ],
    if (_rule != RepeatRule.none) ...[
      LabeledField(
        label: 'Sampai',
        child: _dropdown<_Span>(
          key: const Key('sampai'),
          value: _span,
          items: {
            for (final span in _Span.values)
              span: span == _Span.date && _span == _Span.date
                  ? '${formatDate(_until)} ${_until.year}'
                  : span.label,
          },
          onChanged: (span) {
            if (span == _Span.date) {
              _pickEndDate();
            } else {
              setState(() => _span = span);
            }
          },
        ),
      ),
      if (_repeatError != null)
        FieldError(_repeatError!)
      else
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Akan dibuat ${_dates.length} sesi, '
            '${formatDate(_dates.first)} sampai ${formatDate(_dates.last)}.',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
        ),
    ],
  ];

  DateTime get _today {
    final n = ref.read(nowProvider)();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void dispose() {
    _title.dispose();
    _venue.dispose();
    _quota.dispose();
    _every.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: _today.subtract(const Duration(days: 60)),
      lastDate: _today.add(const Duration(days: 365)),
      helpText: 'Tanggal sesi',
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime({required bool start}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: start ? _start : _end,
      helpText: start ? 'Jam mulai' : 'Jam selesai',
    );
    if (picked == null) return;
    setState(() {
      if (start) {
        _start = picked;
      } else {
        _end = picked;
      }
      _timeError = null;
    });
  }

  void _save() {
    final minutes =
        (_end.hour * 60 + _end.minute) - (_start.hour * 60 + _start.minute);
    setState(
      () => _timeError = minutes > 0
          ? null
          : 'Jam selesai harus setelah jam mulai.',
    );
    if (!_form.currentState!.validate() ||
        _timeError != null ||
        _repeatError != null) {
      return;
    }
    ref
        .read(manageProvider.notifier)
        .addEvents(
          title: _title.text,
          starts: [
            for (final d in _dates)
              DateTime(d.year, d.month, d.day, _start.hour, _start.minute),
          ],
          durationMinutes: minutes,
          venue: _venue.text,
          quota: parseQuota(_quota.text),
        );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          12 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Lembar bawah: ditutup dengan geser, jadi tanpa tombol kembali.
              const YbFormHeader(title: 'Buat sesi', back: false),
              const SizedBox(height: 16),
              LabeledField(
                label: 'Jenis sesi',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final kind in sessionKinds)
                      YbChoiceChip(
                        label: kind,
                        selected: _title.text.trim() == kind,
                        onTap: () => setState(() => _title.text = kind),
                      ),
                  ],
                ),
              ),
              LabeledField(
                label: 'Nama sesi',
                child: TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(
                    hintText: 'Pilih jenis di atas, atau tulis sendiri',
                  ),
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Isi nama sesi.' : null,
                ),
              ),
              LabeledField(
                label: 'Tanggal',
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                    alignment: Alignment.centerLeft,
                  ),
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today_outlined, size: 18),
                  label: Text('${formatDate(_date)} ${_date.year}'),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: LabeledField(
                      label: 'Mulai',
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                        ),
                        onPressed: () => _pickTime(start: true),
                        child: Text(formatTimeOfDay(_start)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LabeledField(
                      label: 'Selesai',
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                        ),
                        onPressed: () => _pickTime(start: false),
                        child: Text(formatTimeOfDay(_end)),
                      ),
                    ),
                  ),
                ],
              ),
              if (_timeError != null) FieldError(_timeError!),
              ..._repeatFields(),
              LabeledField(
                label: 'Tempat',
                child: TextFormField(
                  controller: _venue,
                  textCapitalization: TextCapitalization.words,
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Isi tempat sesi.' : null,
                ),
              ),
              LabeledField(
                label: 'Kuota pemain',
                optional: true,
                child: TextFormField(
                  controller: _quota,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    hintText: 'Misal: 16. Kosongkan kalau tanpa batas',
                    helperText:
                        'Kalau penuh, yang mau ikut masuk daftar tunggu dan '
                        'otomatis masuk saat ada yang batal.',
                    helperMaxLines: 3,
                  ),
                  validator: quotaError,
                ),
              ),
              FilledButton(onPressed: _save, child: const Text('Simpan sesi')),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tampilan saat sesi yang dibuka sudah tidak ada.
class MissingSession extends StatelessWidget {
  const MissingSession({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(title: 'Sesi'),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                YbEmptyState(
                  look: YbCardLook.edged,
                  icon: Icons.event_busy_outlined,
                  title: 'Sesi ini sudah tidak ada',
                  message: 'Mungkin sudah dihapus. Kembali ke jadwal.',
                  actionLabel: 'Kembali',
                  onAction: () => context.pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// K8 Kehadiran sesi.
class AttendancePage extends ConsumerStatefulWidget {
  const AttendancePage({super.key, required this.eventId});

  final String eventId;

  @override
  ConsumerState<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends ConsumerState<AttendancePage> {
  late final SessionEvent? _initial = ref
      .read(manageProvider)
      .eventById(widget.eventId);

  /// Sebelum kehadiran pertama kali disimpan, member yang konfirmasi ikut
  /// sudah dicentang. Pengurus tinggal menyesuaikan yang batal datang.
  late final bool _prefilled =
      _initial != null && !_initial.attendanceSaved && _initial.goingCount > 0;
  late final Set<String> _present = {
    ...?_initial?.attendees,
    if (_prefilled)
      for (final r in _initial!.rsvps.entries)
        if (r.value == Rsvp.ikut) r.key,
  };
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final event = state.eventById(widget.eventId);
    if (event == null) return const MissingSession();

    final q = _search.text.trim().toLowerCase();
    final members =
        state.members
            .where((m) => q.isEmpty || m.name.toLowerCase().contains(q))
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    final allSelected =
        state.members.isNotEmpty && _present.length == state.members.length;

    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Kehadiran',
          bottom: Text('${event.title} · ${event.shortLabel}'),
        ),
        body: SafeArea(
          bottom: false,
          child: YbGlassBottomLayout(
            // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
            body: Builder(
              builder: (context) => ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  ybScrollBottom(context, 20),
                ),
                children: [
                  if (state.members.isEmpty)
                    YbEmptyState(
                      look: YbCardLook.edged,
                      icon: Icons.people_outline,
                      title: 'Belum ada member untuk dicatat',
                      message: 'Tambah member dulu, lalu kembali ke sini untuk mencatat siapa yang hadir.',
                      actionLabel: 'Tambah member',
                      onAction: () => context.push('/member/baru'),
                    )
                  else ...[
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: YbDepth.surface(raised: false),
                      child: IntrinsicHeight(
                        child: Row(
                          children: [
                            _Count('${_present.length}', 'Dicek hadir'),
                            VerticalDivider(width: 1, color: YbColors.line),
                            _Count('${event.goingCount}', 'Bilang ikut'),
                            VerticalDivider(width: 1, color: YbColors.line),
                            _Count('${state.members.length}', 'Member'),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: YbColors.muted,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _prefilled
                                ? 'Yang bilang ikut sudah dicentang. Hapus centang kalau ternyata tidak datang.'
                                : 'Tekan nama saat pemain datang.',
                            style: YbText.body(size: 13, color: YbColors.muted),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      style: YbText.body(size: 15),
                      decoration: InputDecoration(
                        hintText: 'Cari nama member',
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: YbColors.muted,
                        ),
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
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Member',
                            style: YbText.body(size: 14, color: YbColors.muted),
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            if (allSelected) {
                              _present.clear();
                            } else {
                              _present.addAll(state.members.map((m) => m.id));
                            }
                          }),
                          child: Text(
                            allSelected ? 'Kosongkan' : 'Pilih semua',
                          ),
                        ),
                      ],
                    ),
                    if (members.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          'Tidak ada member dengan nama itu.',
                          textAlign: TextAlign.center,
                          style: YbText.body(color: YbColors.muted),
                        ),
                      )
                    else
                      YbGroup(
                        children: [
                          for (final m in members)
                            _AttendanceRow(
                              member: m,
                              rsvp: event.rsvps[m.id],
                              present: _present.contains(m.id),
                              onChanged: (v) => setState(() {
                                if (v) {
                                  _present.add(m.id);
                                } else {
                                  _present.remove(m.id);
                                }
                              }),
                            ),
                        ],
                      ),
                    const SizedBox(height: 14),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/member/baru'),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text('Tambah pemain baru'),
                    ),
                  ],
                ],
              ),
            ),
            bar: state.members.isEmpty
                ? null
                : BottomActionBar(
                    children: [
                      Expanded(
                        child: FilledButton(
                          // Kehadiran yang sudah tersimpan boleh dikosongkan.
                          onPressed: _present.isEmpty && !event.attendanceSaved
                              ? null
                              : () {
                                  // Member yang dihapus saat layar ini terbuka dibuang.
                                  final valid = state.members
                                      .map((m) => m.id)
                                      .toSet();
                                  ref
                                      .read(manageProvider.notifier)
                                      .saveAttendance(
                                        event.id,
                                        _present.intersection(valid),
                                      );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Kehadiran disimpan'),
                                      duration: Duration(seconds: 2),
                                    ),
                                  );
                                  context.pushReplacement(
                                    '/sesi/${event.id}/iuran',
                                  );
                                },
                          child: Text('Simpan ${_present.length} hadir'),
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

class _AttendanceRow extends StatelessWidget {
  const _AttendanceRow({
    required this.member,
    required this.present,
    required this.onChanged,
    this.rsvp,
  });

  final Member member;
  final Rsvp? rsvp;
  final bool present;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final details = [
      member.typeShort,
      if (member.level != null) 'Level ${member.level!.label}',
      if (rsvp == Rsvp.ikut) 'bilang ikut',
      if (rsvp == Rsvp.tidak) 'bilang tidak ikut',
    ].join(' · ');
    return Semantics(
      checked: present,
      label: '${member.name}, $details',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onChanged(!present),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 16, 6),
          child: Row(
            children: [
              Checkbox(value: present, onChanged: (v) => onChanged(v ?? false)),
              YbAvatar(member.initials, photoPath: member.photoPath, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.name,
                      style: YbText.body(size: 16, weight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      details,
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Satu angka di kartu ringkasan kehadiran.
class _Count extends StatelessWidget {
  const _Count(this.value, this.label);

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(value, style: YbText.display(size: 22)),
        Text(
          label,
          style: YbText.body(size: 13, color: YbColors.muted),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    ),
  );
}
