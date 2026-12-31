import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/shop/data/stats_models.dart';

/// Kamis, 17 Desember 2026, tengah hari. Minggu ini mulai Senin 14 Desember.
final _now = DateTime(2026, 12, 17, 12);

WeekStat _week(int month, int day, {int seen = 0, int taps = 0, int wa = 0}) =>
    WeekStat(
      weekStart: DateTime(2026, month, day),
      impressions: seen,
      taps: taps,
      contacts: wa,
    );

void main() {
  test('garis waktu: minggu tanpa kunjungan tetap ada, sampai minggu ini', () {
    final weeks = weekTimeline([
      _week(11, 23, taps: 4),
      _week(12, 7, taps: 6),
    ], _now);
    expect(
      [for (final w in weeks) (w.weekStart.month, w.weekStart.day, w.taps)],
      [(11, 23, 4), (11, 30, 0), (12, 7, 6), (12, 14, 0)],
    );
  });

  test('garis waktu paling banyak 7 minggu, dan tidak pernah kosong', () {
    final long = weekTimeline([
      for (var i = 0; i < 12; i++)
        WeekStat(
          weekStart: DateTime(2026, 12, 14 - 7 * i),
          impressions: 1,
          taps: 1,
          contacts: 0,
        ),
    ], _now);
    expect(long, hasLength(7));
    expect(long.first.weekStart, DateTime(2026, 11, 2));
    expect(long.last.weekStart, DateTime(2026, 12, 14));
    expect(
      weekTimeline(const [], _now).single.weekStart,
      DateTime(2026, 12, 14),
    );
  });

  test('perkiraan: rata-rata empat minggu penuh terakhir', () {
    final f = weekForecast([
      _week(11, 9, seen: 900, taps: 900, wa: 900),
      _week(11, 16, seen: 100, taps: 10, wa: 2),
      _week(11, 23, seen: 200, taps: 20, wa: 2),
      _week(11, 30, seen: 300, taps: 30, wa: 4),
      _week(12, 7, seen: 400, taps: 40, wa: 4),
      // Minggu ini belum penuh, jadi tidak ikut dirata-rata.
      _week(12, 14, seen: 50, taps: 5, wa: 1),
    ], _now)!;
    expect(f.sample, 4);
    expect((f.next.impressions, f.next.taps, f.next.contacts), (250, 25, 3));
    expect(f.next.weekStart, DateTime(2026, 12, 21));
    // Kamis siang: setengah minggu lagi.
    expect((f.rest.impressions, f.rest.taps, f.rest.contacts), (125, 13, 2));
  });

  test('minggu tanpa kunjungan ikut menurunkan rata-rata', () {
    final f = weekForecast([
      _week(11, 23, taps: 30),
      _week(12, 7, taps: 30),
    ], _now)!;
    expect(f.sample, 3);
    expect(f.next.taps, 20);
  });

  test('belum dua minggu penuh: tidak ada perkiraan', () {
    expect(weekForecast([_week(12, 7, taps: 30)], _now), isNull);
    expect(weekForecast([_week(12, 14, taps: 30)], _now), isNull);
    expect(weekForecast(const [], _now), isNull);
  });

  test('rentang minggu dengan tahunnya', () {
    expect(weekRange(DateTime(2026, 12, 14)), '14–20 Desember 2026');
    expect(weekRange(DateTime(2026, 11, 30)), '30 November–6 Desember 2026');
    expect(
      weekRange(DateTime(2026, 12, 28)),
      '28 Desember 2026–3 Januari 2027',
    );
  });

  test('sudah lewat pergantian bulan dan tahun', () {
    final f = weekForecast([
      _week(12, 14, taps: 10),
      _week(12, 21, taps: 20),
    ], DateTime(2026, 12, 30, 12))!;
    expect(f.next.weekStart, DateTime(2027, 1, 4));
    expect(f.next.taps, 15);
  });
}
