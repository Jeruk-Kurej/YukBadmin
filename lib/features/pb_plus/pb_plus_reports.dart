import '../../core/data/spreadsheet.dart';
import '../manage/data/manage_models.dart';
import '../pb/data/pb_models.dart' show PbSession;

/// Uang yang belum masuk dari satu orang di satu bulan.
typedef Debtor = ({String memberId, int sessions, int amount});

/// Kas satu bulan, dari semua sesi di bulan itu.
class CashMonth {
  CashMonth({required this.year, required this.month, this.events = const []});

  final int year;
  final int month;

  /// Sesi yang punya iuran atau pengeluaran, dari yang terbaru.
  final List<SessionEvent> events;

  int get sessions => events.length;

  /// Total tagihan yang masih berlaku.
  late final int billed = events.fold(0, (sum, e) => sum + e.billed);

  /// Uang yang sudah jadi milik PB (lunas, termasuk batal mendadak yang
  /// tidak dikembalikan).
  late final int collected = events.fold(0, (sum, e) => sum + e.collected);

  /// Tagihan yang belum lunas.
  late final int outstanding = events.fold(0, (sum, e) => sum + e.outstanding);

  /// Pengeluaran yang dicatat pengurus.
  late final int spent = events.fold(0, (sum, e) => sum + e.spent);

  /// Sisa kas bulan ini. Minus kalau pengeluarannya lebih besar.
  int get balance => collected - spent;

  /// Pengeluaran per jenis, terbesar dulu.
  late final Map<ExpenseKind, int> expenses = () {
    final sums = <ExpenseKind, int>{};
    for (final e in events) {
      for (final x in e.expenses) {
        sums[x.kind] = (sums[x.kind] ?? 0) + x.amount;
      }
    }
    return Map.fromEntries(
      sums.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
    );
  }();

  /// Yang belum bayar, terbesar dulu.
  late final List<Debtor> debtors = () {
    final sums = <String, (int, int)>{};
    for (final e in events) {
      for (final MapEntry(key: id, value: due) in e.dues.entries) {
        if (!due.billable || due.remaining == 0) continue;
        final (n, amount) = sums[id] ?? (0, 0);
        sums[id] = (n + 1, amount + due.remaining);
      }
    }
    return [
      for (final MapEntry(key: id, value: (n, amount)) in sums.entries)
        (memberId: id, sessions: n, amount: amount),
    ]..sort((a, b) => b.amount.compareTo(a.amount));
  }();

  String get label => monthLabel(year, month);
}

/// "Desember 2026"
String monthLabel(int year, int month) => '${monthNames[month - 1]} $year';

/// Bulan ke-[n] sesudah bulan ini. Minus untuk bulan sebelumnya.
(int, int) _shift(int year, int month, int n) {
  final d = DateTime(year, month + n);
  return (d.year, d.month);
}

/// Laporan kas per bulan, dari yang terbaru. Hanya sesi yang punya iuran atau
/// pengeluaran.
List<CashMonth> cashReport(List<SessionEvent> events) {
  final byMonth = <(int, int), List<SessionEvent>>{};
  for (final e in events) {
    if (e.dues.isEmpty && e.expenses.isEmpty) continue;
    byMonth.putIfAbsent((e.start.year, e.start.month), () => []).add(e);
  }
  return [
    for (final MapEntry(key: (year, month), value: list) in byMonth.entries)
      CashMonth(
        year: year,
        month: month,
        events: list..sort((a, b) => b.start.compareTo(a.start)),
      ),
  ]..sort((a, b) => (b.year * 12 + b.month).compareTo(a.year * 12 + a.month));
}

/// Bulan-bulan untuk grafik, dari yang lama sampai bulan ini. Bulan tanpa sesi
/// ikut supaya jaraknya benar. Paling sedikit 3 dan paling banyak 6 bulan.
List<CashMonth> cashTimeline(List<CashMonth> report, DateTime now) {
  final byMonth = {for (final m in report) (m.year, m.month): m};
  final this_ = now.year * 12 + now.month;
  final oldest = report.fold(
    this_,
    (min, m) => m.year * 12 + m.month < min ? m.year * 12 + m.month : min,
  );
  final back = (this_ - oldest).clamp(2, 5);
  return [
    for (var i = -back; i <= 0; i++)
      if (_shift(now.year, now.month, i) case (final y, final m))
        byMonth[(y, m)] ?? CashMonth(year: y, month: m),
  ];
}

/// Perkiraan kas satu bulan. Untuk bulan ini hanya sesi yang belum main.
class ForecastMonth {
  const ForecastMonth({
    required this.year,
    required this.month,
    required this.sessions,
    required this.income,
    required this.spent,
  });

  final int year;
  final int month;

  /// Sesi yang akan ada, dari jadwal rutin dan sesi tambahan.
  final int sessions;
  final int income;
  final int spent;

  int get balance => income - spent;
  String get label => monthLabel(year, month);
}

/// Perkiraan kas ke depan: rata-rata per sesi dikali jumlah sesinya.
class CashForecast {
  const CashForecast({
    required this.sample,
    required this.incomePerSession,
    required this.spentPerSession,
    required this.months,
  });

  /// Jumlah sesi yang dirata-rata.
  final int sample;
  final int incomePerSession;
  final int spentPerSession;

  /// Bulan ini, lalu bulan-bulan berikutnya.
  final List<ForecastMonth> months;
}

/// Lama riwayat yang dipakai rata-rata dan rekap.
const reportDays = 90;

/// Rata-rata dari sesi yang terlalu sedikit lebih sering salah daripada
/// membantu.
const minForecastSessions = 3;

/// Perkiraan kas sampai [ahead] bulan ke depan, dari rata-rata sesi yang
/// sudah selesai dalam [reportDays] hari. [routine] adalah jadwal rutin PB.
/// Null kalau sesinya belum cukup.
CashForecast? cashForecast(
  List<SessionEvent> events,
  List<PbSession> routine,
  DateTime now, {
  int ahead = 2,
}) {
  final since = now.subtract(const Duration(days: reportDays));
  final sample = [
    for (final e in events)
      if (!e.end.isAfter(now) &&
          !e.start.isBefore(since) &&
          (e.dues.isNotEmpty || e.expenses.isNotEmpty))
        e,
  ];
  if (sample.length < minForecastSessions) return null;
  int average(int Function(SessionEvent) of) =>
      (sample.fold(0, (sum, e) => sum + of(e)) / sample.length / 1000).round() *
      1000;
  final income = average((e) => e.collected);
  final spent = average((e) => e.spent);

  final planned = <DateTime, int>{};
  for (final e in events) {
    if (!e.start.isAfter(now)) continue;
    final day = DateTime(e.start.year, e.start.month, e.start.day);
    planned[day] = (planned[day] ?? 0) + 1;
  }
  int sessionsIn(int year, int month) {
    var count = 0;
    final days = DateTime(year, month + 1, 0).day;
    for (var d = 1; d <= days; d++) {
      final day = DateTime(year, month, d);
      final usual = routine
          .where(
            (s) =>
                s.weekday == day.weekday &&
                day
                    .add(Duration(hours: s.startHour, minutes: s.startMinute))
                    .isAfter(now),
          )
          .length;
      // Sesi di hari rutin sudah termasuk; yang lebih dari itu tambahan.
      final onCalendar = planned[day] ?? 0;
      count += usual > onCalendar ? usual : onCalendar;
    }
    return count;
  }

  return CashForecast(
    sample: sample.length,
    incomePerSession: income,
    spentPerSession: spent,
    months: [
      for (var i = 0; i <= ahead; i++)
        if (_shift(now.year, now.month, i) case (final y, final m))
          if (sessionsIn(y, m) case final n)
            ForecastMonth(
              year: y,
              month: m,
              sessions: n,
              income: n * income,
              spent: n * spent,
            ),
    ],
  );
}

/// Kehadiran satu member pada sesi yang kehadirannya sudah dicatat.
class AttendanceRow {
  const AttendanceRow({
    required this.member,
    required this.attended,
    required this.sessions,
    this.last,
  });

  final Member member;
  final int attended;

  /// Kapan terakhir hadir. Null kalau belum pernah dalam periode ini.
  final DateTime? last;

  /// Jumlah sesi tercatat dalam periode.
  final int sessions;

  int get percent => sessions == 0 ? 0 : (attended * 100 / sessions).round();
}

/// Rekap kehadiran per member untuk sesi yang sudah berlalu dalam [days] hari
/// dan kehadirannya sudah dicatat. Urut dari yang paling sering hadir, lalu
/// nama.
List<AttendanceRow> attendanceRecap({
  required List<Member> members,
  required List<SessionEvent> events,
  required DateTime now,
  int days = reportDays,
}) {
  final recorded = _recorded(events, now, days);
  return [
    for (final m in members)
      AttendanceRow(
        member: m,
        attended: recorded.where((e) => e.attendees.contains(m.id)).length,
        sessions: recorded.length,
        last: recorded
            .where((e) => e.attendees.contains(m.id))
            .lastOrNull
            ?.start,
      ),
  ]..sort((a, b) {
    final c = b.attended.compareTo(a.attended);
    return c != 0
        ? c
        : a.member.name.toLowerCase().compareTo(b.member.name.toLowerCase());
  });
}

/// Sesi yang kehadirannya sudah dicatat dalam [days] hari, dari yang lama.
List<SessionEvent> _recorded(
  List<SessionEvent> events,
  DateTime now, [
  int days = reportDays,
]) {
  final since = now.subtract(Duration(days: days));
  return [
    for (final e in events)
      if (e.attendanceSaved &&
          !e.start.isAfter(now) &&
          !e.start.isBefore(since))
        e,
  ]..sort((a, b) => a.start.compareTo(b.start));
}

/// Sesi mendatang dan perkiraan jumlah yang hadir.
typedef ExpectedSession = ({SessionEvent event, int expected});

/// Ringkasan kehadiran [reportDays] hari terakhir.
class AttendanceSummary {
  const AttendanceSummary({
    required this.sessions,
    required this.average,
    required this.busiest,
    required this.next,
  });

  /// Sesi yang sudah dicatat, dari yang lama.
  final List<SessionEvent> sessions;

  /// Rata-rata yang hadir per sesi.
  final int average;
  final SessionEvent busiest;

  /// Sesi terdekat yang belum main, paling banyak dua.
  final List<ExpectedSession> next;
}

/// Null kalau belum ada kehadiran yang dicatat. Perkiraan sesi berikutnya
/// memakai rata-rata hari yang sama, karena sesi Sabtu dan sesi Rabu biasanya
/// beda ramainya. Tanpa riwayat di hari itu, dipakai rata-rata semuanya.
AttendanceSummary? attendanceSummary(List<SessionEvent> events, DateTime now) {
  final recorded = _recorded(events, now);
  if (recorded.isEmpty) return null;
  int average(Iterable<SessionEvent> of) =>
      (of.fold(0, (sum, e) => sum + e.attendees.length) / of.length).round();
  final coming = [
    for (final e in events)
      if (e.start.isAfter(now)) e,
  ]..sort((a, b) => a.start.compareTo(b.start));
  return AttendanceSummary(
    sessions: recorded,
    average: average(recorded),
    busiest: recorded.reduce(
      (a, b) => b.attendees.length > a.attendees.length ? b : a,
    ),
    next: [
      for (final e in coming.take(2))
        (
          event: e,
          expected: average(switch (recorded.where(
            (r) => r.start.weekday == e.start.weekday,
          )) {
            final same when same.isNotEmpty => same,
            _ => recorded,
          }),
        ),
    ],
  );
}

/// Member yang mulai jarang datang: absen di beberapa sesi terakhir padahal
/// sebelumnya pernah hadir.
typedef QuietMember = ({Member member, int missed, SessionEvent last});

/// Berapa sesi berturut-turut absen sampai disebut mulai jarang datang.
const quietAfter = 3;

/// Yang paling lama tidak datang dulu.
List<QuietMember> goneQuiet({
  required List<Member> members,
  required List<SessionEvent> events,
  required DateTime now,
}) {
  final recorded = _recorded(events, now);
  return [
    for (final m in members)
      if (recorded.lastIndexWhere((e) => e.attendees.contains(m.id))
          case final i when i >= 0 && recorded.length - 1 - i >= quietAfter)
        (member: m, missed: recorded.length - 1 - i, last: recorded[i]),
  ]..sort((a, b) => b.missed.compareTo(a.missed));
}

String _dueStatus(Due d) => switch (d) {
  _ when d.refund != null => 'Batal, tidak dikembalikan',
  _ when d.paid => 'Lunas',
  _ when d.awaitingCheck => 'Menunggu dicek',
  _ when d.received > 0 => 'Kurang',
  _ => 'Belum bayar',
};

/// Laporan kas sebagai lembar-lembar Excel. Yang pertama ringkasannya, sisanya
/// rincian yang jumlahnya sama dengan ringkasan itu.
List<SheetTable> cashSheets(
  List<CashMonth> months, {
  required String Function(String memberId) nameOf,
  CashForecast? forecast,
}) {
  const money = CellKind.rupiah;
  final events = [for (final m in months) ...m.events];
  final debts = <String, (int, int)>{};
  for (final d in [for (final m in months) ...m.debtors]) {
    final (sessions, amount) = debts[d.memberId] ?? (0, 0);
    debts[d.memberId] = (sessions + d.sessions, amount + d.amount);
  }
  return [
    SheetTable(
      name: 'Per bulan',
      columns: const [
        SheetColumn('Bulan'),
        SheetColumn('Sesi', kind: CellKind.number, total: true),
        SheetColumn('Tagihan', kind: money, total: true),
        SheetColumn('Masuk', kind: money, total: true),
        SheetColumn('Belum masuk', kind: money, total: true),
        SheetColumn('Keluar', kind: money, total: true),
        SheetColumn('Sisa kas', kind: money, total: true),
      ],
      rows: [
        for (final m in months)
          [
            m.label,
            m.sessions,
            m.billed,
            m.collected,
            m.outstanding,
            m.spent,
            m.balance,
          ],
      ],
    ),
    SheetTable(
      name: 'Per sesi',
      columns: const [
        SheetColumn('Tanggal', kind: CellKind.date),
        SheetColumn('Sesi'),
        SheetColumn('Tempat'),
        SheetColumn('Tagihan', kind: money, total: true),
        SheetColumn('Masuk', kind: money, total: true),
        SheetColumn('Belum masuk', kind: money, total: true),
        SheetColumn('Keluar', kind: money, total: true),
        SheetColumn('Sisa kas', kind: money, total: true),
      ],
      rows: [
        for (final e in events)
          [
            e.start,
            e.title,
            e.venue,
            e.billed,
            e.collected,
            e.outstanding,
            e.spent,
            e.balance,
          ],
      ],
    ),
    SheetTable(
      name: 'Iuran member',
      columns: const [
        SheetColumn('Tanggal', kind: CellKind.date),
        SheetColumn('Sesi'),
        SheetColumn('Member'),
        SheetColumn('Tagihan', kind: money, total: true),
        SheetColumn('Dibayar', kind: money, total: true),
        SheetColumn('Belum dibayar', kind: money, total: true),
        SheetColumn('Status'),
      ],
      rows: [
        for (final e in events)
          for (final MapEntry(key: id, value: d) in e.dues.entries)
            if (d.billable || d.refund?.status == RefundStatus.tidakKembali)
              [
                e.start,
                e.title,
                nameOf(id),
                d.amount,
                d.moneyIn,
                d.billable ? d.remaining : 0,
                _dueStatus(d),
              ],
      ],
    ),
    SheetTable(
      name: 'Belum bayar',
      columns: const [
        SheetColumn('Member'),
        SheetColumn('Sesi', kind: CellKind.number, total: true),
        SheetColumn('Belum dibayar', kind: money, total: true),
      ],
      rows: [
        for (final MapEntry(key: id, value: (sessions, amount))
            in debts.entries.toList()
              ..sort((a, b) => b.value.$2.compareTo(a.value.$2)))
          [nameOf(id), sessions, amount],
      ],
    ),
    SheetTable(
      name: 'Pengeluaran',
      columns: const [
        SheetColumn('Tanggal', kind: CellKind.date),
        SheetColumn('Sesi'),
        SheetColumn('Jenis'),
        SheetColumn('Catatan'),
        SheetColumn('Jumlah', kind: money, total: true),
      ],
      rows: [
        for (final e in events)
          for (final x in e.expenses)
            [e.start, e.title, x.kind.label, x.note, x.amount],
      ],
    ),
    if (forecast != null)
      SheetTable(
        name: 'Perkiraan',
        columns: const [
          SheetColumn('Bulan'),
          SheetColumn('Sesi', kind: CellKind.number),
          SheetColumn('Perkiraan masuk', kind: money),
          SheetColumn('Perkiraan keluar', kind: money),
          SheetColumn('Perkiraan sisa kas', kind: money),
        ],
        rows: [
          for (final m in forecast.months)
            [m.label, m.sessions, m.income, m.spent, m.balance],
        ],
      ),
  ];
}

/// Rekap kehadiran sebagai lembar-lembar Excel.
List<SheetTable> attendanceSheets(
  List<AttendanceRow> rows,
  AttendanceSummary summary,
) => [
  SheetTable(
    name: 'Per member',
    columns: const [
      SheetColumn('Member'),
      SheetColumn('Hadir', kind: CellKind.number),
      SheetColumn('Sesi', kind: CellKind.number),
      SheetColumn('Persen', kind: CellKind.percent),
      SheetColumn('Terakhir hadir', kind: CellKind.date),
    ],
    rows: [
      for (final r in rows)
        [r.member.name, r.attended, r.sessions, r.percent, r.last],
    ],
  ),
  SheetTable(
    name: 'Per sesi',
    columns: const [
      SheetColumn('Tanggal', kind: CellKind.date),
      SheetColumn('Sesi'),
      SheetColumn('Hadir', kind: CellKind.number),
    ],
    rows: [
      for (final e in summary.sessions) [e.start, e.title, e.attendees.length],
    ],
  ),
  SheetTable(
    name: 'Daftar hadir',
    columns: [
      const SheetColumn('Member'),
      for (final e in summary.sessions) SheetColumn(sheetDate(e.start)),
    ],
    rows: [
      for (final r in rows)
        [
          r.member.name,
          for (final e in summary.sessions)
            e.attendees.contains(r.member.id) ? '✓' : null,
        ],
    ],
  ),
];

/// Sesi yang sudah lewat dalam [days] hari dan masih punya iuran belum
/// lunas, untuk pengingat iuran. Dari yang terbaru.
List<SessionEvent> eventsWithUnpaid(
  List<SessionEvent> events,
  DateTime now, {
  int days = 14,
}) {
  final since = now.subtract(Duration(days: days));
  return [
    for (final e in events)
      if (!e.end.isAfter(now) && !e.start.isBefore(since) && e.unpaidCount > 0)
        e,
  ]..sort((a, b) => b.start.compareTo(a.start));
}
