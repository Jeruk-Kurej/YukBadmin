import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/action_sheet.dart';
import '../../../core/widgets/date_picker.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/pull_down.dart';
import '../../../core/widgets/time_wheel.dart';
import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/pb_models.dart' show dayNames, dayShort;
import '../data/manage_models.dart';
import '../data/repeat.dart';
import '../state/manage_providers.dart';
import 'manage_controls.dart';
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
            if (state.events.isEmpty &&
                ref.watch(manageLoadErrorProvider) != null)
              const ManageLoadFailed()
            else if (list.isEmpty)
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
              YbCollapse(
                key: ValueKey(e.id),
                builder: (context, remove) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _SessionCard(
                    event: e,
                    memberCount: state.members.length,
                    now: now,
                    tourTarget: i == 0 && !_showPast,
                    remove: remove,
                  ),
                ),
              ),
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
    required this.remove,
    this.tourTarget = false,
  });

  /// Animasi keluar kartu sebelum datanya dihapus.
  final Future<void> Function(FutureOr<void> Function() commit) remove;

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
      if (ok) await remove(() => notifier.removeEvent(event.id));
      return;
    }
    final withLater = await showYbActionSheet<bool>(
      context,
      title: 'Hapus sesi berulang?',
      message:
          later.any((e) => e.attendanceSaved || e.dues.isNotEmpty) ||
              event.attendanceSaved ||
              event.dues.isNotEmpty
          ? 'Catatan kehadiran dan iuran pada sesi yang dihapus, termasuk yang sudah dibayar, ikut terhapus dan tidak bisa dikembalikan.'
          : message,
      destructive: true,
      actions: [
        (label: 'Hapus sesi ini saja', icon: YbDeleteButton.icon, value: false),
        (
          label: 'Hapus ini dan ${later.length} sesi berikutnya',
          icon: Icons.delete_sweep_outlined,
          value: true,
        ),
      ],
    );
    if (withLater == null) return;
    await remove(
      () => notifier.removeEvents({
        event.id,
        if (withLater) ...later.map((e) => e.id),
      }),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = formatSessionDate(event.start, now);
    final today = label == 'Hari ini';
    // Sebelum harinya, belum ada yang bisa dicatat hadir atau tidak.
    final upcoming = !today && event.start.isAfter(now);
    final perOrang = ref.watch(
      manageProvider.select((s) => s.duesSystem.timing == DuesTiming.perOrang),
    );
    final status = event.attendanceSaved
        ? '${event.attendees.length} dari $memberCount member hadir'
        : event.rsvps.isNotEmpty
        ? 'Konfirmasi: ${rsvpSummary(event)}'
        : upcoming
        ? 'Belum ada yang menjawab'
        : 'Kehadiran belum dicatat';
    final attendance = YbFitLabel(attendanceAction(event, now));
    void openAttendance() => context.push('/sesi/${event.id}/kehadiran');
    final attendanceKey = tourTarget ? TourKeys.firstSessionAttendance : null;
    final delete = YbDeleteButton(
      tooltip: 'Hapus sesi',
      quiet: true,
      onPressed: () => _delete(context, ref),
    );
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          today ? 'Hari ini · ${event.title}' : event.title,
          style: YbText.body(size: 16, weight: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        Text(
          '${event.timeRange} · ${event.venue}',
          style: YbText.body(size: 14, color: YbColors.muted),
        ),
        Text(
          [
            '${event.courts}\u00A0lapangan',
            if (event.quota case final quota?) 'Kuota\u00A0$quota',
            if (seriesOf(event.id) != null) 'Berulang',
          ].join(' · '),
          style: YbText.body(size: 14, color: YbColors.muted),
        ),
        if (event.coachFee case final coach?)
          Text(
            coach == 0
                ? 'Ada pelatih'
                : 'Pelatih ${formatRupiah(coach)} per orang',
            style: YbText.body(size: 14, color: YbColors.muted),
          ),
        const SizedBox(height: 6),
        Text(status, style: YbText.body(size: 13, weight: FontWeight.w500)),
        _EditLink(event: event),
      ],
    );

    return YbCard(
      look: YbCardLook.edged,
      highlight: today,
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (ybStacked(context)) ...[
            // Huruf HP yang sangat besar: tanggalnya di atas, supaya
            // tulisannya tidak terjepit di sampingnya.
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _DateTile(date: event.start, wide: true),
                  ),
                ),
                delete,
              ],
            ),
            const SizedBox(height: 10),
            Padding(padding: const EdgeInsets.only(right: 8), child: info),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DateTile(date: event.start),
                const SizedBox(width: 12),
                Expanded(child: info),
                delete,
              ],
            ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: YbButtonRow([
              // Tombol penuh hanya untuk yang memang sudah waktunya dicatat,
              // supaya kartu yang lain tidak ikut menonjol.
              if (upcoming || event.attendanceSaved)
                OutlinedButton(
                  key: attendanceKey,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: openAttendance,
                  child: attendance,
                )
              else
                FilledButton(
                  key: attendanceKey,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    // Bantalan bawaan terlalu lebar untuk setengah kartu.
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: openAttendance,
                  child: attendance,
                ),
              OutlinedButton(
                onPressed: () => context.push(
                  perOrang && event.attendanceSaved && !event.billsSent
                      ? '/sesi/${event.id}/pemakaian'
                      : '/sesi/${event.id}/iuran',
                ),
                child: YbFitLabel(
                  perOrang && event.attendanceSaved && !event.billsSent
                      ? 'Pemakaian'
                      : 'Iuran',
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// "Kuota 16" dan tautan "Ubah sesi" di kartu sesi.
class _EditLink extends StatelessWidget {
  const _EditLink({required this.event});

  final SessionEvent event;

  @override
  Widget build(BuildContext context) {
    void open() => showEditSessionSheet(context, event);
    return Semantics(
      button: true,
      label: 'Ubah sesi ${event.title}',
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        borderRadius: BorderRadius.circular(YbRadius.sm),
        onTap: open,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: ybMinTap),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.edit_outlined, size: 16, color: YbColors.primary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Ubah sesi',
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
}

/// Kotak tanggal hijau limau: hari, tanggal, lalu bulan dan tahunnya.
class _DateTile extends StatelessWidget {
  const _DateTile({required this.date, this.wide = false});

  final DateTime date;

  /// Satu baris, untuk ditaruh di atas tulisannya.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final small = YbText.body(
      size: 11,
      weight: FontWeight.w700,
      color: YbColors.onAccent,
    );
    final parts = [
      Text(dayShort[date.weekday]!.toUpperCase(), style: small),
      Text(
        '${date.day}',
        style: YbText.score(size: 24, color: YbColors.onAccent),
      ),
      Text(
        '${monthNames[date.month - 1].substring(0, 3).toUpperCase()} '
        '${date.year}',
        softWrap: false,
        style: small,
      ),
    ];
    return Semantics(
      label: formatFullDate(date),
      excludeSemantics: true,
      child: Container(
        width: wide ? null : ybWithText(context, 66),
        padding: wide
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
            : const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: YbColors.accent,
          borderRadius: BorderRadius.circular(YbRadius.md),
        ),
        child: wide
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: parts,
                ),
              )
            : Column(children: parts),
      ),
    );
  }
}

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
    _showSessionSheet(context, null);

/// Mengubah [event] di lembar yang sama dengan Buat sesi, tanpa pengulangan.
Future<void> showEditSessionSheet(BuildContext context, SessionEvent event) =>
    _showSessionSheet(context, event);

Future<void> _showSessionSheet(BuildContext context, SessionEvent? event) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      // Tidak bisa ditarik turun, karena itu menutup lembar tanpa bertanya.
      // Lembar ditutup lewat tombol Tutup, tombol kembali, atau menekan di
      // luarnya.
      enableDrag: false,
      // Lembar panjang tidak sampai ke bawah bilah status, supaya tombol
      // Tutup tetap bisa ditekan.
      useSafeArea: true,
      builder: (_) => _SessionSheet(event: event),
    );

class _SessionSheet extends ConsumerStatefulWidget {
  const _SessionSheet({required this.event});

  /// Sesi yang diubah. Null berarti membuat sesi baru.
  final SessionEvent? event;

  @override
  ConsumerState<_SessionSheet> createState() => _SessionSheetState();
}

class _SessionSheetState extends ConsumerState<_SessionSheet> {
  SessionEvent? get _old => widget.event;

  /// Kehadirannya sudah dicatat, jadi tanggal dan jamnya tidak diubah lagi.
  bool get _locked => _old?.attendanceSaved ?? false;

  /// Ada isian yang diubah dan belum disimpan.
  var _dirty = false;

  void _edit(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });

  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(
    text: _old?.title ?? 'Latihan rutin',
  );
  late final _venue = TextEditingController(
    text: _old?.venue ?? ref.read(manageProvider).pb?.venue ?? '',
  );
  late int _courts =
      _old?.courts ?? ref.read(manageProvider).pb?.courts ?? defaultCourts;
  late final _quota = TextEditingController(
    text: switch (_old) {
      final old? => old.quota?.toString() ?? '',
      null => '${idealPlayers(_courts)}',
    },
  );

  late int? _coachFee = switch (_old) {
    final old? => old.coachFee,
    null => ref.read(manageProvider).pb?.coachFee,
  };

  /// Kuotanya mengikuti jumlah lapangan sampai pengurus menggantinya sendiri.
  void _setCourts(int courts) => _edit(() {
    final follows = parseQuota(_quota.text) == idealPlayers(_courts);
    _courts = courts;
    if (follows) _quota.text = '${idealPlayers(courts)}';
  });
  late DateTime _date = switch (_old?.start) {
    final s? => DateTime(s.year, s.month, s.day),
    null => _today.add(const Duration(days: 1)),
  };
  late TimeOfDay _start = switch (_old?.start) {
    final s? => TimeOfDay.fromDateTime(s),
    null => _usualTimes(_date).$1,
  };
  late TimeOfDay _end = switch (_old?.end) {
    final e? => TimeOfDay.fromDateTime(e),
    null => _usualTimes(_date).$2,
  };

  /// Jamnya sudah dipilih sendiri, jadi tidak ikut berganti dengan tanggal.
  late var _timePicked = _old != null;
  String? _timeError;
  var _rule = RepeatRule.none;
  var _span = _Span.month1;
  DateTime? _endDate;
  final _every = TextEditingController(text: '1');
  var _unit = RepeatUnit.week;
  var _days = <int>{};

  /// Jam jadwal rutin PB di hari itu, atau 19.00–21.00 kalau tidak ada.
  (TimeOfDay, TimeOfDay) _usualTimes(DateTime date) {
    final usual = ref
        .read(manageProvider)
        .pb
        ?.sessions
        .where((s) => s.weekday == date.weekday)
        .firstOrNull;
    if (usual == null) {
      return (
        const TimeOfDay(hour: 19, minute: 0),
        const TimeOfDay(hour: 21, minute: 0),
      );
    }
    return (
      TimeOfDay(hour: usual.startHour, minute: usual.startMinute),
      TimeOfDay(hour: usual.endHour, minute: usual.endMinute),
    );
  }

  int get _minutes =>
      (_end.hour * 60 + _end.minute) - (_start.hour * 60 + _start.minute);

  DateTime _startOn(DateTime d) =>
      DateTime(d.year, d.month, d.day, _start.hour, _start.minute);

  /// Tanggal yang belum punya sesi bernama dan berjam sama.
  List<DateTime> _freeDates() {
    final events = ref.read(manageProvider).events;
    return [
      for (final d in _dates)
        if (!sessionExists(
          events,
          title: _title.text,
          start: _startOn(d),
          minutes: _minutes,
        ))
          d,
    ];
  }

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
    final picked = await pickYbDate(
      context,
      title: 'Ulangi sampai',
      initial: current.isBefore(_date) ? _date : current,
      first: _date,
      last: addMonths(_date, 12),
    );
    if (picked != null) {
      _edit(() {
        _endDate = picked;
        _span = _Span.date;
      });
    }
  }

  /// Pilihan yang langsung terbuka ke bawah. Memilih yang sudah aktif bukan
  /// perubahan, kecuali "Pilih tanggal…" yang membuka kalender lagi.
  Widget _dropdown<T>({
    required Key key,
    required String label,
    required T value,
    required Map<T, String> items,
    required ValueChanged<T> onChanged,
  }) => YbPullDown<T>(
    key: key,
    semanticLabel: label,
    value: value,
    options: [for (final e in items.entries) (e.key, e.value)],
    onChanged: (v) {
      if (v != value || v == _Span.date) onChanged(v);
    },
  );

  List<Widget> _repeatFields() => [
    LabeledField(
      label: 'Ulangi',
      child: _dropdown<RepeatRule>(
        key: const Key('ulangi'),
        label: 'Ulangi',
        value: _rule,
        items: {
          for (final rule in RepeatRule.values) rule: repeatLabel(rule, _date),
        },
        onChanged: (rule) => _edit(() {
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
              child: Semantics(
                label: 'Jarak pengulangan',
                child: TextFormField(
                  key: const Key('jarak'),
                  controller: _every,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  validator: (v) {
                    final n = int.tryParse(v ?? '') ?? 0;
                    return n >= 1 && n <= 30 ? null : 'Isi 1–30';
                  },
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _dropdown<RepeatUnit>(
                key: const Key('satuan'),
                label: 'Satuan pengulangan',
                value: _unit,
                items: {for (final u in RepeatUnit.values) u: u.label},
                onChanged: (u) => _edit(() => _unit = u),
              ),
            ),
          ],
        ),
      ),
      if (_unit == RepeatUnit.week)
        LabeledField(
          label: 'Pada hari',
          child: YbEqualChips(
            children: [
              for (final day in dayNames.keys)
                YbChoiceChip(
                  round: true,
                  label: dayShort[day]!,
                  semanticLabel: dayNames[day],
                  selected: _chosenDays.contains(day),
                  onTap: () => _edit(() {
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
          label: 'Sampai',
          value: _span,
          items: {
            for (final span in _Span.values)
              span: span == _Span.date && _span == _Span.date
                  ? formatFullDate(_until)
                  : span.label,
          },
          onChanged: (span) {
            if (span == _Span.date) {
              _pickEndDate();
            } else {
              _edit(() => _span = span);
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
            _repeatSummary(),
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
        ),
    ],
  ];

  /// Berapa sesi yang akan dibuat, dan tanggal yang dilewati karena sesinya
  /// sudah ada.
  String _repeatSummary() {
    final all = _dates.length;
    final free = _freeDates();
    if (free.isEmpty) return 'Semua tanggalnya sudah punya sesi ini.';
    final skipped = all - free.length;
    return 'Akan dibuat ${free.length} sesi, '
        '${formatFullDate(free.first)} sampai ${formatFullDate(free.last)}.'
        '${skipped == 0 ? '' : ' $skipped tanggal dilewati karena sesinya sudah ada.'}';
  }

  /// Iuran per sesi PB ini. Null kalau dihitung per orang.
  int? get _fee {
    final state = ref.read(manageProvider);
    return state.duesSystem.timing == DuesTiming.perOrang
        ? null
        : state.pb?.feePerSession;
  }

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
    final earliest = _today.subtract(const Duration(days: 60));
    final picked = await pickYbDate(
      context,
      title: 'Tanggal sesi',
      initial: _date,
      // Sesi lama yang belum dicatat bisa lebih tua dari itu.
      first: _date.isBefore(earliest) ? _date : earliest,
      last: _today.add(const Duration(days: 365)),
    );
    if (picked == null || picked == _date) return;
    _edit(() {
      _date = picked;
      _timeError = null;
      if (_timePicked) return;
      final (start, end) = _usualTimes(picked);
      _start = start;
      _end = end;
    });
  }

  Future<void> _pickTime({required bool start}) async {
    final current = start ? _start : _end;
    final minutes = await showYbTimeWheel(
      context,
      title: start ? 'Jam mulai' : 'Jam selesai',
      initialMinutes: current.hour * 60 + current.minute,
    );
    if (minutes == null) return;
    final picked = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
    if (picked == current) return;
    _edit(() {
      if (start) {
        _start = picked;
      } else {
        _end = picked;
      }
      _timePicked = true;
      _timeError = null;
    });
  }

  /// True kalau perubahannya tersimpan. Sesi berulang ditanya dulu mana saja
  /// yang ikut diubah.
  Future<bool> _saveEdit(SessionEvent old) async {
    final start = _startOn(_date);
    setState(
      () => _timeError = _locked
          ? null
          : _minutes <= 0
          ? 'Jam selesai harus setelah jam mulai.'
          : sessionExists(
              ref.read(manageProvider).events,
              title: _title.text,
              start: start,
              minutes: _minutes,
              except: {old.id},
            )
          ? '${_title.text.trim()} di tanggal dan jam itu sudah ada.'
          : null,
    );
    if (!_form.currentState!.validate() || _timeError != null) {
      showFirstError(_form);
      return false;
    }
    final notifier = ref.read(manageProvider.notifier);
    final later = _dirty ? notifier.editableLater(old).length : 0;
    final withLater = later == 0
        ? false
        : await showYbActionSheet<bool>(
            context,
            title: 'Ubah sesi berulang?',
            message: 'Hanya bagian yang kamu ubah yang ikut berganti.',
            actions: [
              (label: 'Ubah sesi ini saja', icon: Icons.event, value: false),
              (
                label: 'Ubah ini dan $later sesi berikutnya',
                icon: Icons.date_range_outlined,
                value: true,
              ),
            ],
          );
    if (withLater == null || !mounted) return false;
    notifier.editEvent(
      old.id,
      title: _title.text,
      start: _locked ? old.start : start,
      durationMinutes: _locked ? old.durationMinutes : _minutes,
      venue: _venue.text,
      courts: _courts,
      quota: parseQuota(_quota.text),
      coachFee: () => _coachFee,
      withLater: withLater,
    );
    setState(() => _dirty = false);
    return true;
  }

  /// True kalau sesi tersimpan.
  bool _save() {
    final free = _freeDates();
    setState(
      () => _timeError = _minutes <= 0
          ? 'Jam selesai harus setelah jam mulai.'
          : free.isEmpty && _repeatError == null
          ? '${_title.text.trim()} di tanggal dan jam itu sudah ada.'
          : null,
    );
    if (!_form.currentState!.validate() ||
        _timeError != null ||
        _repeatError != null) {
      showFirstError(_form);
      return false;
    }
    ref
        .read(manageProvider.notifier)
        .addEvents(
          title: _title.text,
          starts: [for (final d in free) _startOn(d)],
          durationMinutes: _minutes,
          venue: _venue.text,
          courts: _courts,
          quota: parseQuota(_quota.text),
          coachFee: () => _coachFee,
        );
    setState(() => _dirty = false);
    return true;
  }

  void _close() {
    if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return DiscardGuard(dirty: _dirty, child: _sheet(context));
  }

  Widget _sheet(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          12 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Form(
          key: _form,
          onChanged: () => _edit(() {}),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YbFormHeader(
                title: _old == null ? 'Buat sesi' : 'Ubah sesi',
                back: false,
                trailing: IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(Icons.close_rounded, color: YbColors.ink),
                ),
              ),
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
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Isi nama sesi.' : null,
                ),
              ),
              if (_locked)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    'Tanggal dan jam terkunci karena kehadirannya sudah '
                    'dicatat.',
                    style: YbText.body(size: 14, color: YbColors.muted),
                  ),
                )
              else ...[
                LabeledField(
                  label: 'Tanggal',
                  child: PickerField(
                    icon: Icons.calendar_today_outlined,
                    text: formatFullDate(_date),
                    onTap: _pickDate,
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: LabeledField(
                        label: 'Mulai',
                        child: PickerField(
                          icon: Icons.schedule_rounded,
                          text: formatTimeOfDay(_start),
                          onTap: () => _pickTime(start: true),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: LabeledField(
                        label: 'Selesai',
                        child: PickerField(
                          icon: Icons.schedule_rounded,
                          text: formatTimeOfDay(_end),
                          onTap: () => _pickTime(start: false),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_timeError != null) FieldError(_timeError!),
                if (_old == null) ..._repeatFields(),
              ],
              LabeledField(
                label: 'Tempat',
                child: TextFormField(
                  controller: _venue,
                  textCapitalization: TextCapitalization.words,
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Isi tempat sesi.' : null,
                ),
              ),
              LabeledField(
                label: 'Jumlah lapangan',
                child: CourtsField(
                  label: 'Jumlah lapangan',
                  value: _courts,
                  onChanged: _setCourts,
                ),
              ),
              LabeledField(
                label: 'Kuota pemain',
                optional: true,
                child: TextFormField(
                  key: const Key('kuota'),
                  controller: _quota,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'Misal: 16. Kosongkan kalau tanpa batas',
                    helperText:
                        'Idealnya maksimal $idealPerCourt orang per '
                        'lapangan.\n'
                        'Kalau penuh, yang mau ikut masuk daftar tunggu.',
                    helperMaxLines: 5,
                  ),
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  validator: quotaError,
                ),
              ),
              if (_quota.text.trim() case final typed
                  when typed.isNotEmpty &&
                      parseQuota(typed) != idealPlayers(_courts))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: YbTextLink(
                    label:
                        'Pakai ${idealPlayers(_courts)} orang untuk '
                        '$_courts lapangan',
                    onPressed: () =>
                        _edit(() => _quota.text = '${idealPlayers(_courts)}'),
                  ),
                ),
              CoachField(
                value: _coachFee,
                fee: _fee,
                onChanged: (v) => _edit(() => _coachFee = v),
              ),
              YbSubmitButton(
                onSubmit: switch (_old) {
                  final old? => () => _saveEdit(old),
                  null => _save,
                },
                spinner: false,
                onDone: _close,
                child: Text(_old == null ? 'Simpan sesi' : 'Simpan perubahan'),
              ),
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
            padding: const EdgeInsets.symmetric(horizontal: 16),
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
