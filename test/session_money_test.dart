import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/data/club_repository.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_codec.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/supabase_pb_repository.dart';
import 'package:yukbadmin/features/pb/pages/fee_cards.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

/// Uang satu sesi: isi iuran, biaya pelatih, pengeluaran, dan aturan bayar
/// dulu sebelum tercatat ikut.

/// Senin, 16 November 2026.
final _now = DateTime(2026, 11, 16, 10);

Pb _pb({int? coachFee, Set<FeeItem> feeCovers = const {}}) => Pb(
  id: 'pb-milikku',
  name: 'PB Uji',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: const {MemberType.tetap},
  feePerSession: 30000,
  sessions: const [
    PbSession(
      weekday: 3,
      startHour: 19,
      startMinute: 0,
      endHour: 21,
      endMinute: 0,
      venue: 'GOR Uji',
    ),
  ],
  about: '',
  rules: const [],
  manager: const PbManager(name: 'Bryan', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
  coachFee: coachFee,
  feeCovers: feeCovers,
);

SessionEvent _event({
  int? coachFee,
  int? quota,
  Map<String, Due> dues = const {},
  Map<String, Rsvp> rsvps = const {},
}) => SessionEvent(
  id: 's1',
  title: 'Latihan rutin',
  start: DateTime(2026, 11, 18, 19),
  durationMinutes: 120,
  venue: 'GOR Uji',
  coachFee: coachFee,
  quota: quota,
  dues: dues,
  rsvps: rsvps,
);

const _sys = DuesSystem();
const _first = DuesSystem(payFirst: true);

class _Memberships implements MembershipRepository {
  const _Memberships(this.items);
  final List<Membership> items;

  @override
  List<Membership> forUser(String email, DateTime now) => items;
}

void main() {
  late ProviderContainer c;
  late ManageNotifier n;
  late Member andi, budi, citra;

  void setUpPb([Pb? pb]) {
    c = ProviderContainer(
      overrides: [nowProvider.overrideWithValue(() => _now)],
    );
    addTearDown(c.dispose);
    n = c.read(manageProvider.notifier)..registerPb(pb ?? _pb());
    andi = n.addMember(name: 'Andi', type: MemberType.tetap);
    budi = n.addMember(name: 'Budi', type: MemberType.tetap);
    citra = n.addMember(name: 'Citra', type: MemberType.tetap);
  }

  SessionEvent byId(String id) => c.read(manageProvider).eventById(id)!;

  SessionEvent add({int? Function()? coachFee, DateTime? start}) => n.addEvent(
    title: 'Sparing',
    start: start ?? DateTime(2026, 11, 20, 19),
    durationMinutes: 120,
    venue: 'GOR Uji',
    coachFee: coachFee,
  );

  group('biaya pelatih', () {
    test('ditambahkan ke iuran yang ikut, juga yang masuk dari daftar '
        'tunggu', () {
      var e = _event(coachFee: 15000, quota: 1);
      e = e.confirm('a', _sys, 30000).confirm('b', _sys, 30000);
      expect(e.dues['a']!.amount, 45000);
      e = e.cancel('a', _now, _sys, 30000);
      expect(e.dues['b']!.amount, 45000);
      expect(e.feeFor(30000), 45000);
    });

    test('tanpa pelatih, atau pelatihnya sudah termasuk iuran, iurannya '
        'tetap', () {
      expect(_event().feeFor(30000), 30000);
      expect(_event(coachFee: 0).feeFor(30000), 30000);
    });

    test('jumlahnya tidak melewati batas tagihan di server', () {
      expect(_event(coachFee: 5000000).feeFor(30000), maxDue);
    });

    test('sesi baru dan jadwal rutin memakai bawaan PB, dan tiap sesi bisa '
        'diganti', () {
      setUpPb(_pb(coachFee: 15000));
      expect(c.read(manageProvider).events.single.coachFee, 15000);
      expect(add().coachFee, 15000);
      expect(add(coachFee: () => null).coachFee, isNull);
      expect(add(coachFee: () => 20000).coachFee, 20000);
    });

    test('ikut dihitung saat kehadiran disimpan dan saat ditagih '
        'belakangan', () {
      setUpPb();
      final e = add(coachFee: () => 15000);
      n.saveAttendance(e.id, {andi.id});
      expect(byId(e.id).dues[andi.id]!.amount, 45000);

      n.setDuesSystem(
        const DuesSystem(timing: DuesTiming.setelahTetap, autoBill: false),
      );
      n.saveAttendance(e.id, {andi.id, budi.id});
      expect(byId(e.id).dues.keys, [andi.id]);
      n.billAttendees(e.id);
      expect(byId(e.id).dues[budi.id]!.amount, 45000);
    });

    test('ditambahkan ke tagihan yang dihitung per orang', () {
      setUpPb();
      final e = add(coachFee: () => 15000);
      n.setDuesSystem(const DuesSystem(timing: DuesTiming.perOrang));
      n.saveAttendance(e.id, {andi.id, budi.id});
      n.setUsage(e.id, andi.id, const Usage(matches: 2, shuttles: 1));
      n.sendBills(e.id);
      expect(byId(e.id).dues[andi.id]!.amount, 2 * 10000 + 4000 + 15000);
      // Yang hadir tanpa main tetap ikut dilatih.
      expect(byId(e.id).dues[budi.id]!.amount, 15000);
    });

    test('diganti: tagihan yang belum tersentuh ikut berubah, yang sudah '
        'diurus tetap', () {
      const bill = Due(amount: 45000);
      final e = _event(
        coachFee: 15000,
        dues: {
          'baru': bill,
          'lunas': bill.copyWith(paid: true),
          'bukti': bill.copyWith(
            proof: PaymentProof(path: 'x', sentAt: _now),
          ),
          'sebagian': bill.copyWith(received: 10000),
          'khusus': const Due(amount: 20000),
        },
      );
      Map<String, int> amounts(SessionEvent e) => {
        for (final d in e.dues.entries) d.key: d.value.amount,
      };
      expect(amounts(e.withCoach(25000, _sys, 30000)), {
        'baru': 55000,
        'lunas': 45000,
        'bukti': 45000,
        'sebagian': 45000,
        'khusus': 20000,
      });
      final without = e.withCoach(null, _sys, 30000);
      expect(without.coachFee, isNull);
      expect(without.dues['baru']!.amount, 30000);
    });

    test('mengubah sesi berulang: biaya pelatihnya ikut kalau memang '
        'diganti', () {
      setUpPb();
      final series = n.addEvents(
        title: 'Sparing',
        starts: [DateTime(2026, 11, 20, 19), DateTime(2026, 11, 27, 19)],
        durationMinutes: 120,
        venue: 'GOR Uji',
        coachFee: () => 10000,
      );
      void edit({required int? Function()? coachFee, String? title}) =>
          n.editEvent(
            series[0].id,
            title: title ?? 'Sparing',
            start: series[0].start,
            durationMinutes: 120,
            venue: 'GOR Uji',
            quota: null,
            coachFee: coachFee,
            withLater: true,
          );
      edit(coachFee: () => null);
      expect([for (final e in series) byId(e.id).coachFee], [null, null]);
      edit(coachFee: () => 20000);
      expect([for (final e in series) byId(e.id).coachFee], [20000, 20000]);
      // Hanya namanya yang diganti.
      edit(coachFee: null, title: 'Drill');
      expect([for (final e in series) byId(e.id).coachFee], [20000, 20000]);
    });

    test('tersimpan di HP dan terbaca dari server, kolomnya dikirim '
        'terpisah', () {
      expect(eventFromJson(eventToJson(_event(coachFee: 0))).coachFee, 0);
      expect(eventFromJson(eventToJson(_event())).coachFee, isNull);
      final state = ManageState(pb: _pb(), events: [_event(coachFee: 15000)]);
      final row = manageRows(state)['session_events']!.values.single;
      expect(eventFromRow(row).coachFee, 15000);
      expect(eventFromRow({...row}..remove('coach_fee')).coachFee, isNull);

      final ops = diffManage(ManageState(pb: _pb()), state);
      expect(ops.first.kind, SyncKind.insert);
      expect(ops.first.values.keys, isNot(contains('coach_fee')));
      expect(ops.last.values, {'coach_fee': 15000});
      // Tanpa pelatih tidak ada yang perlu dikirim.
      expect(
        diffManage(
          ManageState(pb: _pb()),
          ManageState(pb: _pb(), events: [_event()]),
        ),
        hasLength(1),
      );
    });
  });

  group('isi iuran', () {
    test('tersimpan di HP dan terbaca dari server', () {
      final pb = _pb(
        coachFee: 15000,
        feeCovers: {FeeItem.lapangan, FeeItem.shuttlecock},
      );
      final back = pbFromJson(pbToJson(pb));
      expect(back.feeCovers, pb.feeCovers);
      expect(back.coachFee, 15000);
      final old = pbFromJson(pbToJson(pb)..remove('feeCovers'));
      expect(old.feeCovers, isEmpty);

      final row = {
        ...manageRows(ManageState(pb: pb))['pbs']!.values.single,
        'member_count': 0,
      };
      expect(pbFromRow(row).feeCovers, pb.feeCovers);
      expect(pbFromRow(row).coachFee, 15000);
      expect(
        pbFromRow(
          {...row}
            ..remove('fee_covers')
            ..remove('coach_fee'),
        ).feeCovers,
        isEmpty,
      );
      // Pilihan dari versi app yang lebih baru dilewati, bukan menggagalkan.
      expect(
        pbFromRow({
          ...row,
          'fee_covers': ['lapangan', 'minum'],
        }).feeCovers,
        {FeeItem.lapangan},
      );
    });

    test('kalimatnya mengikuti yang dipilih', () {
      expect(_pb().feeNotes, isEmpty);
      expect(_pb(feeCovers: {FeeItem.lapangan}).feeNotes, [
        'Sudah termasuk sewa lapangan.',
      ]);
      expect(
        _pb(
          feeCovers: {FeeItem.shuttlecock, FeeItem.lapangan},
          coachFee: 0,
        ).feeNotes,
        ['Sudah termasuk sewa lapangan, shuttlecock, dan pelatih.'],
      );
      expect(_pb(feeCovers: {FeeItem.lapangan}, coachFee: 15000).feeNotes, [
        'Sudah termasuk sewa lapangan.',
        'Ada pelatih, tambah Rp15.000 per orang.',
      ]);
    });

    test('bisa diganti dan dikosongkan', () {
      final pb = _pb(coachFee: 15000, feeCovers: {FeeItem.lapangan});
      expect(copyPb(pb).coachFee, 15000);
      expect(copyPb(pb).feeCovers, {FeeItem.lapangan});
      expect(copyPb(pb, clearCoachFee: true).coachFee, isNull);
      expect(copyPb(pb, feeCovers: {}).feeCovers, isEmpty);
    });
  });

  group('pengeluaran', () {
    test('dicatat per sesi, bisa diubah dan dihapus', () {
      setUpPb();
      final e = add();
      n.saveExpense(e.id, kind: ExpenseKind.lapangan, amount: 120000);
      n.saveExpense(
        e.id,
        kind: ExpenseKind.shuttlecock,
        amount: 80000,
        note: ' 1 slop ',
      );
      final [court, shuttle] = byId(e.id).expenses;
      expect(
        (court.kind, court.amount, court.note),
        (ExpenseKind.lapangan, 120000, null),
      );
      expect(shuttle.note, '1 slop');
      expect(shuttle.id, isNot(court.id));
      expect(byId(e.id).spent, 200000);

      n.saveExpense(
        e.id,
        id: court.id,
        kind: ExpenseKind.pelatih,
        amount: 150000,
        note: 'Coach Dani',
      );
      expect([for (final x in byId(e.id).expenses) x.amount], [150000, 80000]);
      expect(byId(e.id).expenses.first.at, court.at);

      n.removeExpense(e.id, court.id);
      expect(byId(e.id).expenses.single.id, shuttle.id);
      // "Batalkan" setelah dihapus: kembali ke tempatnya semula.
      n.restoreExpense(e.id, court);
      expect(
        [for (final x in byId(e.id).expenses) x.id],
        [court.id, shuttle.id],
      );
    });

    test('sisa kas sesi = yang terkumpul dikurangi pengeluaran', () {
      setUpPb();
      final e = add();
      n.saveAttendance(e.id, {andi.id, budi.id, citra.id});
      n.markCash(e.id, andi.id);
      n.markCash(e.id, budi.id);
      n.saveExpense(e.id, kind: ExpenseKind.lapangan, amount: 45000);
      expect(byId(e.id).balance, 60000 - 45000);
      n.saveExpense(e.id, kind: ExpenseKind.lainnya, amount: 30000);
      expect(byId(e.id).balance, -15000);
    });

    test('tersimpan di HP, dan jadi barisnya sendiri di server', () {
      final spent = _event().copyWith(
        expenses: [
          Expense(
            id: 'x1',
            kind: ExpenseKind.konsumsi,
            amount: 50000,
            note: 'Air mineral',
            at: _now,
          ),
        ],
      );
      final back = eventFromJson(eventToJson(spent)).expenses.single;
      expect(
        (back.id, back.kind, back.amount, back.note, back.at),
        ('x1', ExpenseKind.konsumsi, 50000, 'Air mineral', _now),
      );
      expect(
        eventFromJson(eventToJson(_event())..remove('expenses')).expenses,
        isEmpty,
      );

      final rows = manageRows(ManageState(pb: _pb(), events: [spent]));
      expect(rows['session_expenses'], {
        'x1': {
          'id': 'x1',
          'event_id': 's1',
          'kind': 'konsumsi',
          'amount': 50000,
          'note': 'Air mineral',
          'created_at': _now.toUtc().toIso8601String(),
        },
      });
      final read = eventFromRow({
        ...rows['session_events']!.values.single,
        'session_expenses': [
          {...rows['session_expenses']!['x1']!, 'id': 'x2'},
          {
            ...rows['session_expenses']!['x1']!,
            'kind': 'sewa_raket',
            'created_at': '2026-11-15T03:00:00Z',
          },
        ],
      }).expenses;
      // Urut dari yang paling dulu dicatat; jenis yang belum dikenal jadi
      // "Lainnya".
      expect([for (final x in read) x.id], ['x1', 'x2']);
      expect(read.first.kind, ExpenseKind.lainnya);
    });

    test('hanya yang berubah yang dikirim', () {
      setUpPb();
      final e = add();
      final before = c.read(manageProvider);
      n.saveExpense(e.id, kind: ExpenseKind.lapangan, amount: 120000);
      final saved = c.read(manageProvider);
      final insert = diffManage(before, saved).single;
      expect(
        (insert.table, insert.kind),
        ('session_expenses', SyncKind.insert),
      );
      final x = byId(e.id).expenses.single;
      n.saveExpense(e.id, id: x.id, kind: x.kind, amount: 100000);
      final update = diffManage(saved, c.read(manageProvider)).single;
      expect(update.kind, SyncKind.update);
      expect(update.key, {'id': x.id});
      expect(update.values, {'amount': 100000});
      final changed = c.read(manageProvider);
      n.removeExpense(e.id, x.id);
      final delete = diffManage(changed, c.read(manageProvider)).single;
      expect(delete.kind, SyncKind.delete);
      expect(delete.key, {'id': x.id});
    });
  });

  group('bayar dulu', () {
    test('bawaannya mati, dan tersimpan bersama aturan iuran', () {
      expect(_sys.payFirst, isFalse);
      expect(duesSystemFromJson(duesSystemToJson(_first)).payFirst, isTrue);
      final old = duesSystemToJson(_first)..remove('payFirst');
      expect(duesSystemFromJson(old).payFirst, isFalse);
      expect(_first.copyWith(cancelHours: 12).payFirst, isTrue);
    });

    test('yang harus dibayar sebelum tercatat ikut', () {
      final e = _event(coachFee: 15000);
      expect(e.payFirst('a', _first, 30000), 45000);
      expect(e.payFirst('a', _sys, 30000), 0);
      expect(
        e.payFirst(
          'a',
          const DuesSystem(payFirst: true, timing: DuesTiming.setelahTetap),
          30000,
        ),
        0,
      );
      expect(_event().payFirst('a', _first, 0), 0);
      // Kuota penuh: masuk daftar tunggu, belum ditagih.
      final full = _event(quota: 1).confirm('b', _sys, 30000);
      expect(full.payFirst('a', _first, 30000), 0);
    });

    test('yang sudah membayar tidak diminta membayar lagi', () {
      int left(Due due) => _event(
        dues: {'a': due},
        rsvps: {'a': Rsvp.tidak},
      ).payFirst('a', _first, 30000);
      const paid = Due(amount: 30000, paid: true);
      Refund refund(RefundStatus status) =>
          Refund(status: status, cancelledAt: _now);
      expect(left(paid.copyWith(refund: refund(RefundStatus.perlu))), 0);
      // Uangnya sudah kembali: bayar lagi dari awal.
      expect(left(paid.copyWith(refund: refund(RefundStatus.selesai))), 30000);
      expect(
        left(
          const Due(amount: 30000).copyWith(
            proof: PaymentProof(path: 'x', sentAt: _now),
            cancelledAt: _now,
          ),
        ),
        0,
      );
      expect(
        left(
          const Due(amount: 30000).copyWith(
            received: 10000,
            refund: refund(RefundStatus.tidakKembali),
          ),
        ),
        20000,
      );
    });

    group('di PB-ku', () {
      late ProviderContainer me;
      Membership mine() => me.read(membershipProvider).single;
      SessionEvent event() => mine().events.single;

      Future<void> open(SessionEvent e, {DuesSystem system = _first}) async {
        me = ProviderContainer(
          overrides: [
            nowProvider.overrideWithValue(() => _now),
            membershipRepositoryProvider.overrideWithValue(
              _Memberships([
                Membership(
                  pbId: 'pb-1',
                  memberId: 'a',
                  type: MemberType.tetap,
                  fee: 30000,
                  duesSystem: system,
                  events: [e],
                ),
              ]),
            ),
          ],
        );
        addTearDown(me.dispose);
        me.read(sessionProvider.notifier).signInDemo();
      }

      test('kirim bukti sekaligus tercatat ikut', () async {
        await open(_event(coachFee: 15000));
        final notifier = me.read(membershipProvider.notifier);
        expect(
          await notifier.joinPaid('pb-1', 's1', '/bukti.jpg'),
          JoinPaid.joined,
        );
        expect(event().rsvps['a'], Rsvp.ikut);
        final due = event().dues['a']!;
        expect(
          (due.amount, due.awaitingCheck, due.proof!.path),
          (45000, true, '/bukti.jpg'),
        );
      });

      test('tempatnya keburu penuh: tidak ada yang dicatat', () async {
        await open(_event(quota: 1).confirm('b', _sys, 30000));
        final notifier = me.read(membershipProvider.notifier);
        expect(
          await notifier.joinPaid('pb-1', 's1', '/bukti.jpg'),
          JoinPaid.full,
        );
        expect(event().rsvps['a'], isNull);
        expect(event().dues['a'], isNull);
        // Masuk daftar tunggu tidak perlu bayar dulu.
        expect(await notifier.setRsvp('pb-1', 's1', Rsvp.ikut), isTrue);
        expect(event().rsvps['a'], Rsvp.tunggu);
      });

      test('tanpa bukti, jawaban ikut ditolak', () async {
        await open(_event());
        final notifier = me.read(membershipProvider.notifier);
        expect(await notifier.setRsvp('pb-1', 's1', Rsvp.ikut), isFalse);
        expect(event().rsvps, isEmpty);
        // Tidak ikut tetap bisa dijawab kapan saja.
        expect(await notifier.setRsvp('pb-1', 's1', Rsvp.tidak), isTrue);
      });
    });

    test('pengurus tetap bisa mengikutkan member yang belum bayar', () {
      setUpPb();
      n.setDuesSystem(_first);
      final e = add();
      n.setGoing(e.id, add: [andi.id]);
      expect(byId(e.id).rsvps[andi.id], Rsvp.ikut);
      expect(byId(e.id).dues[andi.id]!.paid, isFalse);
    });
  });
}
