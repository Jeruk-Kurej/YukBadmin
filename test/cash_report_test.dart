import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/data/spreadsheet.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb_plus/pb_plus_reports.dart';

/// Rabu, 16 Desember 2026.
final _now = DateTime(2026, 12, 16, 10);

SessionEvent _event(
  DateTime start, {
  int paid = 0,
  int unpaid = 0,
  int fee = 50000,
  Map<ExpenseKind, int> spent = const {},
  Set<String>? hadir,
}) => SessionEvent(
  id: 'e-${start.toIso8601String()}',
  title: 'Latihan rutin',
  start: start,
  durationMinutes: 120,
  venue: 'GOR Uji',
  attendanceSaved: hadir != null,
  attendees: hadir ?? const {},
  dues: {
    for (var i = 0; i < paid; i++)
      'lunas$i': Due(amount: fee, paid: true, paidAt: start),
    for (var i = 0; i < unpaid; i++) 'belum$i': Due(amount: fee),
  },
  expenses: [
    for (final (i, x) in spent.entries.indexed)
      Expense(id: 'x$i-${start.day}', kind: x.key, amount: x.value, at: start),
  ],
);

const _rabu = PbSession(
  weekday: 3,
  startHour: 19,
  startMinute: 0,
  endHour: 21,
  endMinute: 0,
  venue: 'GOR Uji',
);

void main() {
  group('laporan bulanan', () {
    test('masuk, keluar, sisa, dan yang belum masuk per bulan', () {
      final months = cashReport([
        _event(
          DateTime(2026, 11, 4, 19),
          paid: 3,
          unpaid: 1,
          spent: {ExpenseKind.lapangan: 80000, ExpenseKind.shuttlecock: 30000},
        ),
        _event(DateTime(2026, 11, 11, 19), paid: 2),
        // Hanya pengeluaran: tetap masuk laporan.
        _event(DateTime(2026, 10, 7, 19), spent: {ExpenseKind.lainnya: 20000}),
        // Tanpa uang sama sekali: tidak.
        _event(DateTime(2026, 9, 2, 19)),
      ]);
      expect(months.map((m) => m.label), ['November 2026', 'Oktober 2026']);
      final nov = months.first;
      expect(nov.sessions, 2);
      expect(nov.collected, 250000);
      expect(nov.spent, 110000);
      expect(nov.balance, 140000);
      expect(nov.outstanding, 50000);
      expect(nov.billed, 300000);
      expect(nov.expenses.keys, [
        ExpenseKind.lapangan,
        ExpenseKind.shuttlecock,
      ]);
      expect(nov.events.map((e) => e.start.day), [11, 4]);
      expect(months.last.balance, -20000);
    });

    test('yang belum bayar dijumlah per orang, terbesar dulu', () {
      SessionEvent e(int day, Map<String, Due> dues) => SessionEvent(
        id: 'e$day',
        title: 'Latihan',
        start: DateTime(2026, 12, day, 19),
        durationMinutes: 120,
        venue: 'GOR',
        dues: dues,
      );
      final month = cashReport([
        e(2, {
          'andi': const Due(amount: 30000),
          'budi': const Due(amount: 30000, paid: true),
        }),
        e(9, {
          'andi': const Due(amount: 30000, received: 10000),
          'budi': const Due(amount: 45000),
        }),
      ]).single;
      expect(
        [for (final d in month.debtors) (d.memberId, d.sessions, d.amount)],
        [('andi', 2, 50000), ('budi', 1, 45000)],
      );
    });

    test('garis waktu: bulan tanpa sesi tetap ada, paling banyak 6 bulan', () {
      List<String> labels(List<SessionEvent> events) => [
        for (final m in cashTimeline(cashReport(events), _now)) m.label,
      ];
      expect(
        labels([
          _event(DateTime(2026, 9, 2, 19), paid: 1),
          _event(DateTime(2026, 12, 2, 19), paid: 1),
        ]),
        ['September 2026', 'Oktober 2026', 'November 2026', 'Desember 2026'],
      );
      // PB baru: paling sedikit tiga bulan, supaya ada pembandingnya.
      expect(labels([_event(DateTime(2026, 12, 2, 19), paid: 1)]), [
        'Oktober 2026',
        'November 2026',
        'Desember 2026',
      ]);
      expect(
        labels([_event(DateTime(2025, 1, 8, 19), paid: 1)]).first,
        'Juli 2026',
      );
      expect(labels([_event(DateTime(2025, 1, 8, 19), paid: 1)]).length, 6);
    });
  });

  group('perkiraan', () {
    /// Tiga Rabu terakhir: rata-rata masuk 200 rb dan keluar 120 rb.
    final three = [
      _event(
        DateTime(2026, 12, 9, 19),
        paid: 5,
        spent: {ExpenseKind.lapangan: 120000},
      ),
      _event(
        DateTime(2026, 12, 2, 19),
        paid: 4,
        spent: {ExpenseKind.lapangan: 120000},
      ),
      _event(
        DateTime(2026, 11, 25, 19),
        paid: 3,
        unpaid: 2,
        spent: {ExpenseKind.lapangan: 120000},
      ),
    ];

    test('rata-rata per sesi dikali sesi rutin tiap bulan', () {
      final f = cashForecast(three, const [_rabu], _now)!;
      expect(f.sample, 3);
      expect(f.incomePerSession, 200000);
      expect(f.spentPerSession, 120000);
      expect(
        [for (final m in f.months) m.label],
        ['Desember 2026', 'Januari 2027', 'Februari 2027'],
      );
      // Desember tinggal Rabu 16, 23, dan 30.
      expect([for (final m in f.months) m.sessions], [3, 4, 4]);
      expect(f.months[1].income, 800000);
      expect(f.months[1].spent, 480000);
      expect(f.months[1].balance, 320000);
    });

    test('sesi tambahan yang sudah dijadwalkan ikut dihitung sekali', () {
      final f = cashForecast(
        [
          ...three,
          // Di hari rutin: bukan tambahan.
          _event(DateTime(2027, 1, 6, 19)),
          // Sabtu: tambahan.
          _event(DateTime(2027, 1, 9, 7)),
        ],
        const [_rabu],
        _now,
      )!;
      expect(f.months[1].sessions, 5);
    });

    test('hanya sesi 90 hari terakhir yang sudah selesai', () {
      final f = cashForecast(
        [
          ...three,
          _event(DateTime(2026, 6, 3, 19), paid: 100),
          _event(DateTime(2026, 12, 30, 19), paid: 100),
        ],
        const [_rabu],
        _now,
      )!;
      expect(f.sample, 3);
      expect(f.incomePerSession, 200000);
    });

    test('kurang dari 3 sesi: belum ada perkiraan', () {
      expect(cashForecast(three.take(2).toList(), const [_rabu], _now), isNull);
    });

    test('dibulatkan ke ribuan terdekat', () {
      final f = cashForecast(
        [
          for (final d in [2, 9])
            _event(DateTime(2026, 12, d, 19), paid: 1, fee: 35000),
          _event(DateTime(2026, 11, 25, 19), paid: 1, fee: 30000),
        ],
        const [_rabu],
        _now,
      )!;
      expect(f.incomePerSession, 33000);
    });
  });

  group('kehadiran', () {
    test('ringkasan: rata-rata, paling ramai, dan sesi berikutnya', () {
      final s = attendanceSummary([
        _event(DateTime(2026, 12, 9, 19), hadir: {'a', 'b', 'c'}),
        _event(DateTime(2026, 12, 2, 19), hadir: {'a', 'b'}),
        _event(
          DateTime(2026, 11, 28, 7),
          hadir: {'a', 'b', 'c', 'd', 'e', 'f'},
        ),
        // Belum dicatat.
        _event(DateTime(2026, 12, 15, 19)),
        // Dua sesi mendatang: Rabu ikut rata-rata Rabu, Sabtu ikut Sabtu.
        _event(DateTime(2026, 12, 16, 19)),
        _event(DateTime(2026, 12, 19, 7)),
      ], _now)!;
      expect(s.sessions.map((e) => e.start.day), [28, 2, 9]);
      expect(s.average, 4);
      expect(s.busiest.start.day, 28);
      expect(
        [for (final n in s.next) (n.event.start.day, n.expected)],
        [(16, 3), (19, 6)],
      );
    });

    test('belum ada kehadiran tercatat: tidak ada ringkasan', () {
      expect(
        attendanceSummary([_event(DateTime(2026, 12, 9, 19))], _now),
        isNull,
      );
    });

    test(
      'mulai jarang datang: absen di 3 sesi terakhir, dulu pernah hadir',
      () {
        Member m(String id) => Member(id: id, name: id, type: MemberType.tetap);
        final events = [
          _event(DateTime(2026, 11, 11, 19), hadir: {'a', 'b'}),
          for (final d in [25, 18])
            _event(DateTime(2026, 11, d, 19), hadir: {'a'}),
          _event(DateTime(2026, 12, 2, 19), hadir: {'a'}),
        ];
        final away = goneQuiet(
          members: [m('a'), m('b'), m('c')],
          events: events,
          now: _now,
        );
        expect(
          [for (final x in away) (x.member.id, x.missed, x.last.start.day)],
          [('b', 3, 11)],
        );
      },
    );
  });

  group('lembar Excel', () {
    String nameOf(String id) => 'Nama $id';

    test('laporan kas: per bulan, per sesi, per orang, dan pengeluaran', () {
      final months = cashReport([
        SessionEvent(
          id: 'e1',
          title: 'Latihan Rabu',
          start: DateTime(2026, 12, 9, 19),
          durationMinutes: 120,
          venue: 'GOR Uji',
          dues: {
            'a': const Due(amount: 30000, paid: true),
            'b': const Due(amount: 30000, received: 10000),
            'c': const Due(amount: 30000),
            // Rp0 dan yang batal tidak ditagih, jadi tidak ikut.
            'd': const Due(amount: 0),
          },
          expenses: [
            Expense(
              id: 'x',
              kind: ExpenseKind.shuttlecock,
              amount: 25000,
              at: DateTime(2026, 12, 9, 21),
              note: '1 slop',
            ),
          ],
        ),
      ]);
      final sheets = cashSheets(months, nameOf: nameOf);
      expect(
        [for (final s in sheets) s.name],
        ['Per bulan', 'Per sesi', 'Iuran member', 'Belum bayar', 'Pengeluaran'],
      );
      expect(
        tableText(sheets[0]),
        'Bulan\tSesi\tTagihan\tMasuk\tBelum masuk\tKeluar\tSisa kas\n'
        'Desember 2026\t1\t90000\t40000\t50000\t25000\t15000\n',
      );
      expect(
        tableText(sheets[1]).split('\n')[1],
        '9 Des 2026\tLatihan Rabu\tGOR Uji\t90000\t40000\t50000\t25000\t15000',
      );
      expect(tableText(sheets[2]).trim().split('\n').skip(1), [
        '9 Des 2026\tLatihan Rabu\tNama a\t30000\t30000\t0\tLunas',
        '9 Des 2026\tLatihan Rabu\tNama b\t30000\t10000\t20000\tKurang',
        '9 Des 2026\tLatihan Rabu\tNama c\t30000\t0\t30000\tBelum bayar',
      ]);
      expect(tableText(sheets[3]).trim().split('\n').skip(1), [
        'Nama c\t1\t30000',
        'Nama b\t1\t20000',
      ]);
      expect(
        tableText(sheets[4]).split('\n')[1],
        '9 Des 2026\tLatihan Rabu\tShuttlecock\t1 slop\t25000',
      );
    });

    test('jumlah di lembar per orang sama dengan yang masuk', () {
      final month = cashReport([
        SessionEvent(
          id: 'e1',
          title: 'Latihan',
          start: DateTime(2026, 12, 9, 19),
          durationMinutes: 120,
          venue: 'GOR',
          dues: {
            'a': const Due(amount: 30000, paid: true),
            // Batal mendadak: uangnya jadi milik PB.
            'b': Due(
              amount: 30000,
              paid: true,
              refund: Refund(
                status: RefundStatus.tidakKembali,
                cancelledAt: DateTime(2026, 12, 9),
              ),
            ),
            // Dikembalikan: tidak dihitung.
            'c': Due(
              amount: 30000,
              paid: true,
              refund: Refund(
                status: RefundStatus.selesai,
                cancelledAt: DateTime(2026, 12, 9),
              ),
            ),
          },
        ),
      ]);
      final rows = cashSheets(month, nameOf: nameOf)[2].rows;
      expect(
        rows.fold(0, (s, r) => s + (r[4]! as int)),
        month.single.collected,
      );
      expect(rows.length, 2);
      expect(rows.last.last, 'Batal, tidak dikembalikan');
    });

    test('perkiraan jadi lembar sendiri dan ditulis sebagai perkiraan', () {
      final events = [
        for (final d in [2, 9])
          _event(DateTime(2026, 12, d, 19), paid: 2, fee: 30000),
        _event(DateTime(2026, 11, 25, 19), paid: 2, fee: 30000),
      ];
      final sheet = cashSheets(
        cashReport(events),
        nameOf: nameOf,
        forecast: cashForecast(events, const [_rabu], _now),
      ).last;
      expect(sheet.name, 'Perkiraan');
      expect(sheet.columns[2].title, 'Perkiraan masuk');
      expect(sheet.rows[1], ['Januari 2027', 4, 240000, 0, 240000]);
    });

    test('rekap kehadiran: per member, per sesi, dan daftar hadir', () {
      final members = [
        for (final id in ['a', 'b'])
          Member(id: id, name: nameOf(id), type: MemberType.tetap),
      ];
      final events = [
        _event(DateTime(2026, 12, 2, 19), hadir: {'a', 'b'}),
        _event(DateTime(2026, 12, 9, 19), hadir: {'a'}),
      ];
      final sheets = attendanceSheets(
        attendanceRecap(members: members, events: events, now: _now),
        attendanceSummary(events, _now)!,
      );
      expect(
        tableText(sheets[0]),
        'Member\tHadir\tSesi\tPersen\tTerakhir hadir\n'
        'Nama a\t2\t2\t100%\t9 Des 2026\n'
        'Nama b\t1\t2\t50%\t2 Des 2026\n',
      );
      expect(
        tableText(sheets[1]),
        'Tanggal\tSesi\tHadir\n'
        '2 Des 2026\tLatihan rutin\t2\n'
        '9 Des 2026\tLatihan rutin\t1\n',
      );
      expect(
        tableText(sheets[2]),
        'Member\t2 Des 2026\t9 Des 2026\n'
        'Nama a\t✓\t✓\n'
        'Nama b\t✓\t\n',
      );
    });
  });
}
