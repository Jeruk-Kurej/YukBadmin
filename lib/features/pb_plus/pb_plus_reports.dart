import '../manage/data/manage_models.dart';

/// Ringkasan kas satu bulan, dari iuran semua sesi di bulan itu.
class CashMonth {
  const CashMonth({
    required this.year,
    required this.month,
    required this.sessions,
    required this.billed,
    required this.collected,
    required this.outstanding,
  });

  final int year;
  final int month;
  final int sessions;

  /// Total tagihan yang masih berlaku.
  final int billed;

  /// Uang yang sudah jadi milik PB (lunas, termasuk batal mendadak yang
  /// tidak dikembalikan).
  final int collected;

  /// Tagihan yang belum lunas.
  final int outstanding;

  String get label => '${monthNames[month - 1]} $year';
}

/// Laporan kas per bulan, dari yang terbaru. Hanya sesi yang punya iuran.
List<CashMonth> cashReport(List<SessionEvent> events) {
  final byMonth = <(int, int), List<SessionEvent>>{};
  for (final e in events) {
    if (e.dues.isEmpty) continue;
    byMonth.putIfAbsent((e.start.year, e.start.month), () => []).add(e);
  }
  final months = [
    for (final entry in byMonth.entries)
      CashMonth(
        year: entry.key.$1,
        month: entry.key.$2,
        sessions: entry.value.length,
        billed: entry.value.fold(
          0,
          (sum, e) =>
              sum +
              e.dues.values
                  .where((d) => d.billable)
                  .fold(0, (s, d) => s + d.amount),
        ),
        collected: entry.value.fold(0, (sum, e) => sum + e.collected),
        outstanding: entry.value.fold(0, (sum, e) => sum + e.outstanding),
      ),
  ]..sort((a, b) => (b.year * 12 + b.month).compareTo(a.year * 12 + a.month));
  return months;
}

/// Kehadiran satu member pada sesi yang kehadirannya sudah dicatat.
class AttendanceRow {
  const AttendanceRow({
    required this.member,
    required this.attended,
    required this.sessions,
  });

  final Member member;
  final int attended;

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
  int days = 90,
}) {
  final since = now.subtract(Duration(days: days));
  final recorded = [
    for (final e in events)
      if (e.attendanceSaved &&
          !e.start.isAfter(now) &&
          !e.start.isBefore(since))
        e,
  ];
  return [
    for (final m in members)
      AttendanceRow(
        member: m,
        attended: recorded.where((e) => e.attendees.contains(m.id)).length,
        sessions: recorded.length,
      ),
  ]..sort((a, b) {
    final c = b.attended.compareTo(a.attended);
    return c != 0
        ? c
        : a.member.name.toLowerCase().compareTo(b.member.name.toLowerCase());
  });
}

/// Satu sel CSV, diberi tanda kutip kalau perlu.
String csvCell(Object? value) {
  final text = '${value ?? ''}';
  return text.contains(RegExp(r'[",\n]'))
      ? '"${text.replaceAll('"', '""')}"'
      : text;
}

String _csv(List<List<Object?>> rows) =>
    rows.map((r) => r.map(csvCell).join(',')).join('\n');

String cashCsv(List<CashMonth> months) => _csv([
  ['Bulan', 'Sesi', 'Tagihan', 'Lunas', 'Belum lunas'],
  for (final m in months)
    [m.label, m.sessions, m.billed, m.collected, m.outstanding],
]);

String attendanceCsv(List<AttendanceRow> rows) => _csv([
  ['Member', 'Hadir', 'Sesi', 'Persen'],
  for (final r in rows) [r.member.name, r.attended, r.sessions, r.percent],
]);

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
