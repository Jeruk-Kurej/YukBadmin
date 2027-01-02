import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/action_sheet.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/date_chip.dart';
import '../../../core/widgets/date_picker.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/half_sheet.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/people.dart';
import '../../../core/widgets/pull_down.dart';
import '../../../core/widgets/time_wheel.dart';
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

  /// Bulan riwayat yang tampil; sisanya dibuka lewat tautan di bawah.
  static const _someMonths = 3;
  var _months = _someMonths;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final now = ref.watch(nowProvider)();
    final list = _showPast ? state.past(now) : state.upcoming(now);

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Jadwal',
        back: false,
        flush: true,
        trailing: YbNightPill(
          key: TourKeys.scheduleCreate,
          icon: Icons.add_rounded,
          label: 'Buat sesi',
          onPressed: () => showCreateSessionSheet(context),
        ),
        bottom: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PbSwitcher(),
            YbNightSegmented<bool>(
              options: const [(false, 'Mendatang'), (true, 'Riwayat')],
              selected: _showPast,
              onChanged: (v) => setState(() => _showPast = v),
            ),
          ],
        ),
      ),
      body: state.events.isEmpty && ref.watch(manageLoadErrorProvider) != null
          ? const ManageLoadFailed()
          : list.isEmpty
          ? YbCourtEmpty(
              title: _showPast
                  ? 'Belum ada sesi yang lewat'
                  : 'Belum ada sesi mendatang',
              message: _showPast
                  ? 'Sesi yang sudah selesai akan muncul di sini.'
                  : 'Buat sesi supaya kehadiran dan iurannya bisa dicatat.',
            )
          : ListView(
              padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
              children: _showPast
                  ? _past(list, state.members.length)
                  : _upcoming(list, now),
            ),
    );
  }

  List<Widget> _upcoming(List<SessionEvent> list, DateTime now) {
    return [
      for (final (i, e) in list.indexed)
        _UpcomingSession(
          key: ValueKey(e.id),
          event: e,
          // Judul minggunya hanya di sesi pertamanya.
          heading:
              i == 0 ||
                  _weekGroup(list[i - 1].start, now) != _weekGroup(e.start, now)
              ? _weekGroup(e.start, now)
              : null,
          nearest: i == 0,
        ),
    ];
  }

  List<Widget> _past(List<SessionEvent> list, int members) {
    final months = <(int, int), List<SessionEvent>>{};
    for (final e in list) {
      (months[(e.start.year, e.start.month)] ??= []).add(e);
    }
    return [
      for (final MapEntry(key: (year, month), value: events)
          in months.entries.take(_months)) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Semantics(
                header: true,
                child: Text(
                  '${monthNames[month - 1]} $year',
                  style: YbText.display(size: 20),
                ),
              ),
              Text(
                '${events.length} sesi',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: YbFlatList(
            children: [
              for (final e in events)
                _PastSession(key: ValueKey(e.id), event: e, members: members),
            ],
          ),
        ),
      ],
      if (months.length > _months)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: YbTextLink(
            label: 'Lihat bulan sebelumnya',
            onPressed: () => setState(() => _months += _someMonths),
          ),
        ),
    ];
  }
}

/// Judul kelompok sesi mendatang.
String _weekGroup(DateTime start, DateTime now) =>
    switch (sessionWeek(start, now)) {
      <= 0 => 'Minggu ini',
      1 => 'Minggu depan',
      _ => 'Setelahnya',
    };

/// Satu sesi mendatang: tanggalnya besar, jamnya, siapa yang ikut, dan seberapa
/// penuh. Ditekan untuk membuka sesinya.
class _UpcomingSession extends ConsumerWidget {
  const _UpcomingSession({
    super.key,
    required this.event,
    required this.heading,
    required this.nearest,
  });

  final SessionEvent event;
  final String? heading;

  /// Sesi terdekat: kotak tanggalnya gelap dan punya tombol Buka sesi.
  final bool nearest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = event;
    final going = ref.watch(manageProvider).answers(e).going;
    final narrow = ybNarrow(context);
    final tile = _DateTile(date: e.start, night: nearest, wide: narrow);
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(e.timeRange, style: YbText.score(size: 35)),
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded, size: 22, color: YbColors.muted),
          ],
        ),
        Text(e.title, style: YbText.display(size: 16)),
        const SizedBox(height: 3),
        Text(
          '${e.venue}, ${e.courts}\u00A0lapangan',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
      ],
    );
    final count = Text.rich(
      TextSpan(
        text: '${going.length}',
        style: YbText.score(size: 28),
        children: [
          TextSpan(
            text: e.quota == null ? ' pemain ikut' : ' dari ${e.quota} pemain',
            style: YbText.body(size: 14, color: YbColors.muted),
          ),
        ],
      ),
    );
    void open() => context.push('/sesi/${e.id}');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!nearest) Divider(height: 1, color: YbColors.line),
        InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (heading case final heading?) ...[
                  YbSectionTitle(heading),
                  const SizedBox(height: 12),
                ],
                if (narrow) ...[
                  Align(alignment: Alignment.centerLeft, child: tile),
                  const SizedBox(height: 10),
                  info,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      tile,
                      const SizedBox(width: 16),
                      Expanded(child: info),
                    ],
                  ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    if (going.isEmpty)
                      Text(
                        'Belum ada yang ikut',
                        style: YbText.body(size: 14, color: YbColors.muted),
                      )
                    else
                      YbFaces(
                        initials: [for (final m in going) m.initials],
                        photos: [for (final m in going) m.photoPath],
                        max: going.length > 4 ? 3 : 4,
                        size: 40,
                        ring: YbColors.bg,
                      ),
                    count,
                  ],
                ),
                if (e.quota case final quota? when quota > 0) ...[
                  const SizedBox(height: 10),
                  FillBar(filled: going.length, of: quota),
                ],
                if (nearest) ...[
                  const SizedBox(height: 16),
                  FilledButton(
                    key: TourKeys.firstSessionAttendance,
                    style: YbButtons.blue.merge(YbButtons.small),
                    onPressed: open,
                    child: const Text('Buka sesi'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Satu sesi yang sudah lewat.
class _PastSession extends StatelessWidget {
  const _PastSession({super.key, required this.event, required this.members});

  final SessionEvent event;
  final int members;

  /// Titik sebanyak ini masih muat di ujung baris.
  static const _maxDots = 8;

  @override
  Widget build(BuildContext context) {
    final came = event.attendees.length;
    final saved = event.attendanceSaved;
    final status = Column(
      crossAxisAlignment: ybNarrow(context)
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        if (saved && members <= _maxDots && members > 0) ...[
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              for (var i = 0; i < members; i++)
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: i < came ? YbColors.success : YbColors.edge,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
        ],
        Text(
          saved ? '$came hadir' : 'Belum dicatat',
          style: YbText.body(
            size: 13,
            weight: FontWeight.w600,
            color: saved ? YbColors.ink : YbColors.warning,
          ),
        ),
      ],
    );
    final narrow = ybNarrow(context);
    return InkWell(
      onTap: () => context.push('/sesi/${event.id}'),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: narrow ? 0 : 14,
          vertical: 11,
        ),
        child: Row(
          children: [
            YbDateChip(event.start),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: YbText.display(size: 16),
                  ),
                  Text(
                    event.timeRange,
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                  if (narrow) ...[const SizedBox(height: 4), status],
                ],
              ),
            ),
            if (!narrow) ...[const SizedBox(width: 12), status],
            const SizedBox(width: 10),
            Icon(Icons.chevron_right_rounded, size: 20, color: YbColors.muted),
          ],
        ),
      ),
    );
  }
}

/// Kotak tanggal sesi: hari, angkanya besar, lalu bulan dan tahunnya.
class _DateTile extends StatelessWidget {
  const _DateTile({required this.date, required this.night, this.wide = false});

  final DateTime date;
  final bool night;

  /// Satu baris, untuk ditaruh di atas tulisannya.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final ink = night ? YbColors.onNight : YbColors.ink;
    final parts = [
      Text(
        dayNames[date.weekday]!,
        style: YbText.body(size: 13, weight: FontWeight.w600, color: ink),
      ),
      Text(
        '${date.day}',
        style: YbText.score(size: 46, color: night ? YbColors.accent : ink),
      ),
      Text(
        '${monthNames[date.month - 1].substring(0, 3)} ${date.year}',
        softWrap: false,
        style: YbText.body(size: 12, color: ink),
      ),
    ];
    return Semantics(
      label: formatFullDate(date),
      excludeSemantics: true,
      child: Container(
        width: wide ? null : 78,
        height: wide ? null : 98,
        padding: EdgeInsets.symmetric(horizontal: wide ? 12 : 6, vertical: 4),
        decoration: BoxDecoration(
          color: night ? YbBrand.chipNight : YbColors.quiet,
          borderRadius: BorderRadius.circular(14),
        ),
        // Kotaknya sama besar di semua baris, jadi tulisannya yang mengalah
        // kalau huruf HP besar.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: wide
              ? Row(mainAxisSize: MainAxisSize.min, spacing: 8, children: parts)
              : Column(mainAxisSize: MainAxisSize.min, children: parts),
        ),
      ),
    );
  }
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

  /// Tanggal akhir yang dipilih sendiri. Null: mengikuti seberapa sering
  /// diulang.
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
      _endDate ??
      switch (_rule) {
        RepeatRule.daily || RepeatRule.weekdays => DateTime(
          _date.year,
          _date.month,
          _date.day + 14,
        ),
        RepeatRule.monthly => addMonths(_date, 6),
        RepeatRule.yearly => addMonths(_date, 12),
        _ => DateTime(_date.year, _date.month, _date.day + 56),
      };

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
      return 'Tidak ada tanggal yang cocok. Pilih hari lain atau mundurkan tanggal akhirnya.';
    }
    if (count > maxRepeat) {
      return 'Lebih dari $maxRepeat sesi. Majukan tanggal akhirnya atau jarangkan pengulangannya.';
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
      _edit(() => _endDate = picked);
    }
  }

  /// Seberapa sering sesinya diulang.
  Future<void> _pickRule() async {
    final picked = await showYbActionSheet<RepeatRule>(
      context,
      title: 'Ulangi',
      message: 'Dihitung dari ${formatFullDate(_date)}.',
      actions: [
        for (final rule in RepeatRule.values)
          if (rule != RepeatRule.none)
            (
              label: repeatLabel(rule, _date),
              icon: rule == _rule
                  ? Icons.check_rounded
                  : Icons.event_repeat_outlined,
              value: rule,
            ),
      ],
    );
    if (picked != null && picked != _rule) _edit(() => _rule = picked);
  }

  /// "Setiap 1 minggu, pada hari Sabtu".
  String get _ruleText {
    if (_rule == RepeatRule.none) return 'Buat beberapa sesi sekaligus';
    if (_rule != RepeatRule.custom) return repeatLabel(_rule, _date);
    final every = int.tryParse(_every.text) ?? 1;
    final days = (_chosenDays.toList()..sort())
        .map((d) => dayNames[d])
        .join(', ');
    return 'Setiap $every ${_unit.label}'
        '${_unit == RepeatUnit.week ? ', pada hari $days' : ''}';
  }

  /// Pilihan yang langsung terbuka ke bawah. Memilih yang sudah aktif bukan
  /// perubahan.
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
      if (v != value) onChanged(v);
    },
  );

  List<Widget> _repeatFields() => [
    YbCard(
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              key: const Key('pola'),
              onTap: _rule == RepeatRule.none
                  ? () => _edit(() => _rule = RepeatRule.weekly)
                  : _pickRule,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ulangi',
                    style: YbText.body(size: 15, weight: FontWeight.w600),
                  ),
                  Text.rich(
                    TextSpan(
                      text: _ruleText,
                      children: [
                        if (_rule != RepeatRule.none)
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Icon(
                              Icons.arrow_drop_down_rounded,
                              size: 20,
                              color: YbColors.primary,
                            ),
                          ),
                      ],
                    ),
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Semantics(
            label: 'Ulangi',
            child: YbSwitch(
              key: const Key('ulangi'),
              value: _rule != RepeatRule.none,
              onChanged: (on) =>
                  _edit(() => _rule = on ? RepeatRule.weekly : RepeatRule.none),
            ),
          ),
        ],
      ),
    ),
    const SizedBox(height: 16),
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
        label: 'Ulangi sampai',
        child: PickerField(
          key: const Key('sampai'),
          icon: Icons.calendar_today_outlined,
          text: formatFullDate(_until),
          onTap: _pickEndDate,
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
    return 'Jadi ${free.length} sesi, sampai ${formatLongDate(free.last)}.'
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
    final form = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Form(
        key: _form,
        onChanged: () => _edit(() {}),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const YbSectionTitle('Jenis sesi'),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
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
                label: 'Tanggal sesi',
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
                      label: 'Jam mulai',
                      child: PickerField(
                        text: formatTimeOfDay(_start),
                        onTap: () => _pickTime(start: true),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LabeledField(
                      label: 'Jam selesai',
                      child: PickerField(
                        text: formatTimeOfDay(_end),
                        onTap: () => _pickTime(start: false),
                      ),
                    ),
                  ),
                ],
              ),
              if (_timeError != null) FieldError(_timeError!),
            ],
            CourtsField(
              label: 'Jumlah lapangan',
              value: _courts,
              onChanged: _setCourts,
            ),
            if (_old == null) ..._repeatFields(),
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
          ],
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const YbSheetHandle(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: YbSheetTitle(_old == null ? 'Buat sesi' : 'Ubah sesi'),
          ),
          Flexible(child: form),
          BottomActionBar(
            form: true,
            children: [
              Expanded(
                child: YbSubmitButton(
                  onSubmit: switch (_old) {
                    final old? => () => _saveEdit(old),
                    null => _save,
                  },
                  spinner: false,
                  onDone: _close,
                  child: Text(_old == null ? 'Buat sesi' : 'Simpan perubahan'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
