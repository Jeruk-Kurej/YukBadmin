import '../../pb/data/pb_models.dart' show dayNames;
import 'manage_models.dart' show monthNames;

/// Pilihan "Ulangi" saat membuat sesi.
enum RepeatRule { none, daily, weekly, monthly, yearly, weekdays, custom }

/// Satuan untuk pengulangan "Khusus".
enum RepeatUnit {
  day('hari'),
  week('minggu'),
  month('bulan');

  const RepeatUnit(this.label);
  final String label;
}

/// Sesi paling banyak yang dibuat sekali simpan.
const maxRepeat = 100;

/// Urutan hari itu di bulannya: 1 sampai 5.
int _nthOf(DateTime d) => (d.day - 1) ~/ 7 + 1;

/// Label pilihan "Ulangi", mengikuti tanggal mulai.
String repeatLabel(RepeatRule rule, DateTime start) {
  final day = dayNames[start.weekday]!;
  const ordinals = ['pertama', 'kedua', 'ketiga', 'keempat', 'terakhir'];
  return switch (rule) {
    RepeatRule.none => 'Tidak berulang',
    RepeatRule.daily => 'Setiap hari',
    RepeatRule.weekly => 'Setiap 1 minggu, pada hari $day',
    RepeatRule.monthly =>
      'Setiap bulan pada $day ${ordinals[_nthOf(start) - 1]}',
    RepeatRule.yearly =>
      'Setiap tahun pada ${start.day} ${monthNames[start.month - 1]}',
    RepeatRule.weekdays => 'Setiap hari kerja (Senin–Jumat)',
    RepeatRule.custom => 'Khusus…',
  };
}

/// [months] bulan setelah [d]; tanggal yang tidak ada dipotong ke akhir bulan.
DateTime addMonths(DateTime d, int months) {
  final last = DateTime(d.year, d.month + months + 1, 0).day;
  return DateTime(d.year, d.month + months, d.day < last ? d.day : last);
}

/// Hari ke-[nth] bernama [weekday] di bulan itu; 5 berarti yang terakhir.
DateTime _nthWeekday(int year, int month, int weekday, int nth) {
  final first = DateTime(year, month);
  var day = 1 + (weekday - first.weekday) % 7 + (nth - 1) * 7;
  if (day > DateTime(year, month + 1, 0).day) day -= 7;
  return DateTime(year, month, day);
}

/// Tanggal-tanggal sesi dari [start] sampai [until] (keduanya termasuk).
/// Berhenti setelah [maxRepeat] + 1 supaya pemanggil tahu kalau kebanyakan.
///
/// [every], [unit], dan [days] hanya dipakai pengulangan "Khusus".
List<DateTime> repeatDates({
  required DateTime start,
  required RepeatRule rule,
  required DateTime until,
  int every = 1,
  RepeatUnit unit = RepeatUnit.week,
  Set<int> days = const {},
}) {
  final first = DateTime(start.year, start.month, start.day);
  if (rule == RepeatRule.none) return [first];

  final step = every < 1 ? 1 : every;
  final (kind, interval) = switch (rule) {
    RepeatRule.custom => (unit, step),
    RepeatRule.daily || RepeatRule.weekdays => (RepeatUnit.day, 1),
    RepeatRule.weekly => (RepeatUnit.week, 1),
    _ => (RepeatUnit.month, rule == RepeatRule.yearly ? 12 : 1),
  };
  final dates = <DateTime>[];
  bool add(DateTime d) {
    if (d.isAfter(until)) return false;
    if (!d.isBefore(first)) dates.add(d);
    return dates.length <= maxRepeat;
  }

  // Dibangun dari komponen tanggal, bukan Duration, supaya jam tidak bergeser.
  DateTime plus(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

  if (kind == RepeatUnit.day) {
    for (var d = first; add(d); d = plus(d, interval)) {
      if (rule == RepeatRule.weekdays && d.weekday > DateTime.friday) {
        if (dates.isNotEmpty && dates.last == d) dates.removeLast();
      }
    }
  } else if (kind == RepeatUnit.week) {
    final chosen = rule == RepeatRule.custom && days.isNotEmpty
        ? (days.toList()..sort())
        : [first.weekday];
    var monday = plus(first, 1 - first.weekday);
    var more = true;
    while (more && !monday.isAfter(until)) {
      for (final day in chosen) {
        more = more && add(plus(monday, day - 1));
      }
      monday = plus(monday, 7 * interval);
    }
  } else if (rule == RepeatRule.yearly) {
    // 29 Februari hanya ada di tahun kabisat.
    for (var i = 0; ; i++) {
      final d = DateTime(first.year + i, first.month, first.day);
      if (d.month != first.month) continue;
      if (!add(d)) break;
    }
  } else {
    for (var i = 0; ; i += interval) {
      final d = _nthWeekday(
        first.year,
        first.month + i,
        first.weekday,
        _nthOf(first),
      );
      if (!add(d)) break;
    }
  }
  return dates;
}

final _seriesId = RegExp(r'^s-r([a-z0-9]+)-');

/// Penanda seri di id sesi berulang, atau null untuk sesi tunggal. Disimpan
/// di id supaya tidak perlu kolom baru di database.
String? seriesOf(String eventId) => _seriesId.firstMatch(eventId)?.group(1);
