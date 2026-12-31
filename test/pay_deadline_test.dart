import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/notifications/app_icon.dart';
import 'package:yukbadmin/features/account/state/app_icon_sync.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/manage/pages/reminder_page.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';

/// Selasa, 8 Desember 2026, 19.00 sampai 21.00.
final _start = DateTime(2026, 12, 8, 19);

SessionEvent _event({DateTime? start, Due due = const Due(amount: 30000)}) =>
    SessionEvent(
      id: 'e1',
      title: 'Latihan rutin',
      start: start ?? _start,
      durationMinutes: 120,
      venue: 'GOR Uji',
      dues: {'m1': due},
    );

const _beforePlay = DuesSystem();
const _afterPlay = DuesSystem(timing: DuesTiming.setelahTetap);

PayDeadline _deadline(DuesSystem system, {DateTime? start, DateTime? billed}) {
  final due = Due(amount: 30000, billedAt: billed);
  return system.deadlineOf(_event(start: start, due: due), due);
}

void main() {
  group('batas bayar', () {
    test('sebelum main: saat sesinya mulai', () {
      final d = _deadline(_beforePlay);
      expect(d.day, DateTime(2026, 12, 8));
      expect(d.label, 'Selasa, 8 Desember 2026, 19.00');
      expect(d.lateDays(DateTime(2026, 12, 8, 18, 59)), isNull);
      expect(d.lateDays(_start), 0);
      expect(d.lateDays(DateTime(2026, 12, 8, 23, 59)), 0);
      expect(d.lateDays(DateTime(2026, 12, 9)), 1);
      expect(d.lateDays(DateTime(2026, 12, 18, 7)), 10);
    });

    test('setelah main: 1, 3, atau 7 hari, sampai hari itu habis', () {
      for (final (timing, days, label) in [
        (DuesTiming.setelahTetap, 1, 'Rabu, 9 Desember 2026'),
        (DuesTiming.setelahTetap, 3, 'Jumat, 11 Desember 2026'),
        (DuesTiming.perOrang, 7, 'Selasa, 15 Desember 2026'),
      ]) {
        final d = _deadline(DuesSystem(timing: timing, payDays: days));
        expect(d.label, label);
        final last = DateTime(2026, 12, 8 + days, 23, 59);
        expect(d.lateDays(last), isNull);
        for (final late in [1, 2, 3, 7, 10, 40]) {
          expect(
            d.lateDays(DateTime(2026, 12, 8 + days + late, 0, 1)),
            late,
            reason: '$days hari, telat $late',
          );
        }
      }
      expect(DuesSystem.payDayChoices, [1, 3, 7]);
      expect(_afterPlay.payDays, 3);
    });

    test('di hari yang sama, yang jamnya lebih dulu lebih awal', () {
      final evening = _deadline(_beforePlay);
      final afternoon = _deadline(
        _beforePlay,
        start: DateTime(2026, 12, 8, 16),
      );
      // Setelah main, boleh sampai harinya habis.
      final wholeDay = _deadline(_afterPlay, start: DateTime(2026, 12, 5, 9));
      expect(wholeDay.day, evening.day);
      expect(
        [evening, wholeDay, afternoon]
          ..sort((a, b) => a.lateFrom.compareTo(b.lateFrom)),
        [afternoon, evening, wholeDay],
      );
    });

    test('berganti bulan dan tahun', () {
      expect(
        _deadline(_afterPlay, start: DateTime(2026, 12, 30, 19)).label,
        'Sabtu, 2 Januari 2027',
      );
    });

    test('tagihan yang dibuat setelah sesi dihitung sejak dibuat', () {
      final billed = DateTime(2026, 12, 14, 10);
      for (final system in [_beforePlay, _afterPlay]) {
        final d = _deadline(system, billed: billed);
        expect(d.label, 'Kamis, 17 Desember 2026');
        expect(d.lateDays(billed), isNull);
      }
      // Dibuat sebelum sesinya, atau belum tercatat: menurut sesinya.
      for (final early in [null, DateTime(2026, 12, 1)]) {
        expect(
          _deadline(_beforePlay, billed: early).label,
          'Selasa, 8 Desember 2026, 19.00',
        );
        expect(
          _deadline(_afterPlay, billed: early).label,
          'Jumat, 11 Desember 2026',
        );
      }
    });

    test('kartunya merah mulai telat seminggu', () {
      expect(
        [
          for (final d in [null, 0, 1, 6, 7, 30]) DueStage.of(d),
        ],
        [
          DueStage.onTime,
          DueStage.late,
          DueStage.late,
          DueStage.late,
          DueStage.veryLate,
          DueStage.veryLate,
        ],
      );
    });

    test('tulisannya memakai jumlah hari yang sebenarnya', () {
      expect(lateTitle(3), 'Telat\u00A03\u00A0hari');
      expect(lateText(12), 'telat\u00A012\u00A0hari');
      expect(
        lateTitle(12, several: true),
        'Paling lama telat\u00A012\u00A0hari',
      );
      expect(lateTitle(0), 'Lewat batas bayar');
      expect(lateText(0), 'sudah lewat batasnya');
      expect(_beforePlay.deadlineRule, 'Sebelum sesi mulai');
      expect(_afterPlay.deadlineRule, '3 hari setelah main');
    });
  });

  group('sama di semua tempat', () {
    Membership pb(DuesSystem system, Due due) => Membership(
      pbId: 'pb',
      memberId: 'm1',
      type: MemberType.tetap,
      events: [_event(due: due)],
      duesSystem: system,
      plusUntil: DateTime(2028),
    );

    test('hari di ikon sama dengan yang tertulis, jam berapa pun', () {
      for (final system in [_beforePlay, _afterPlay]) {
        final m = pb(system, const Due(amount: 30000));
        for (var hour = 0; hour < 24 * 45; hour += 5) {
          final now = _start.add(Duration(hours: hour));
          final late = longestLate(m.deadlines(), now);
          final since = oldestMissedDeadline([m], now);
          expect(since == null, late == null, reason: '$now');
          if (since == null) continue;
          expect(now.difference(since).inDays, late, reason: '$now');
          expect(
            AppMood.of(since, now),
            AppMood.values.lastWhere((mood) => late! >= mood.fromDay),
          );
        }
      }
    });

    test('yang tidak perlu dibayar lagi tidak dihitung', () {
      final now = DateTime(2027, 1, 20);
      for (final due in [
        const Due(amount: 30000, paid: true),
        const Due(amount: 0),
        Due(amount: 30000, cancelledAt: _start),
        Due(
          amount: 30000,
          proof: PaymentProof(path: '/a.jpg', sentAt: _start),
        ),
      ]) {
        expect(pb(_beforePlay, due).deadlines(), isEmpty);
        expect(oldestMissedDeadline([pb(_beforePlay, due)], now), isNull);
      }
    });

    test('pesan WhatsApp menyebut tanggalnya', () {
      final event = _event();
      const due = Due(amount: 30000);
      expect(
        fillReminder(
          reminderTemplate('PB Freak', event),
          const Member(id: 'm1', name: 'Budi Santoso', type: MemberType.tetap),
          due,
          _afterPlay.deadlineOf(event, due),
        ),
        'Halo Budi, iuran PB Freak untuk sesi Selasa, 8 Desember 2026 sebesar '
        'Rp30.000 belum kami terima. Batas bayarnya Jumat, 11 Desember 2026. '
        'Mohon dibayar ya. Terima kasih.',
      );
    });
  });

  group('disimpan dan dikirim', () {
    test('PB lama yang belum memilih memakai 3 hari', () {
      final old = duesSystemToJson(_afterPlay)..remove('payDays');
      expect(duesSystemFromJson(old).payDays, 3);
      expect(duesSystemFromRow({'timing': 'perOrang'}).payDays, 3);
      expect(duesSystemFromRow(null).payDays, 3);
      expect(
        duesSystemFromJson(duesSystemToJson(_afterPlay.copyWith(payDays: 7)))
            .payDays,
        7,
      );
    });

    test('waktu tagihan dibaca dari server, tidak pernah dikirim', () async {
      Map<String, dynamic> row(Object? billed) => {
        'amount': 30000,
        'paid': false,
        'billed_at': ?billed,
      };
      expect(dueFromRow(row(null)).billedAt, isNull);
      expect(
        dueFromRow(row('2026-12-14T03:00:00+00:00')).billedAt,
        DateTime.utc(2026, 12, 14, 3).toLocal(),
      );

      final event = _event(
        due: Due(amount: 30000, billedAt: DateTime(2026, 12, 14)),
      );
      final again = eventFromJson(eventToJson(event));
      expect(again.dues['m1']!.billedAt, DateTime(2026, 12, 14));

      final pb = (await const SeedPbRepository().fetchAll()).first;
      final ops = diffManage(
        ManageState(pb: pb),
        ManageState(pb: pb, events: [event]),
      );
      final due = ops.singleWhere((op) => op.table == 'dues');
      expect(due.values.keys, isNot(contains('billed_at')));
    });

    test('mengubah iuran tidak menghapus waktu tagihannya', () {
      final billed = DateTime(2026, 12, 14);
      final due = Due(amount: 30000, billedAt: billed);
      final now = DateTime(2026, 12, 20);
      expect(due.withAmount(40000, now).billedAt, billed);
      expect(due.withPartial(10000, now).billedAt, billed);
      expect(due.withReminder(now, 7).billedAt, billed);
      // Tadinya Rp0, jadi baru sekarang ada yang perlu dibayar.
      const free = Due(amount: 0);
      expect(free.withAmount(30000, now).billedAt, now);
    });
  });

  test('ditagih seminggu setelah main: member tidak langsung telat', () async {
    final now = DateTime(2026, 12, 15, 9);
    final c = ProviderContainer(
      overrides: [nowProvider.overrideWithValue(() => now)],
    );
    addTearDown(c.dispose);
    final n = c.read(manageProvider.notifier)
      ..registerPb((await const SeedPbRepository().fetchAll()).first)
      ..setDuesSystem(_afterPlay.copyWith(autoBill: false));
    final id = n.addMember(name: 'Andi', type: MemberType.tetap).id;
    final event = n.addEvent(
      title: 'Latihan rutin',
      start: _start,
      durationMinutes: 120,
      venue: 'GOR Uji',
    );
    n.saveAttendance(event.id, {id});
    n.billAttendees(event.id);
    final state = c.read(manageProvider);
    final billed = state.eventById(event.id)!;
    final deadline = state.duesSystem.deadlineOf(billed, billed.dues[id]!);
    expect(deadline.label, 'Jumat, 18 Desember 2026');
    expect(deadline.lateDays(now), isNull);
  });
}
