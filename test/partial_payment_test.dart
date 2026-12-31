import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/account/data/activity_feed.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';

final _now = DateTime(2026, 12, 24, 10);
const _sys = DuesSystem();
const _pb = Pb(
  id: 'pb',
  name: 'PB Uji',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: {MemberType.tetap},
  feePerSession: 30000,
  sessions: [],
  about: '',
  rules: [],
  manager: PbManager(name: 'Bryan Carlie', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

PaymentProof _proof(String name, {String event = 's1'}) => PaymentProof(
  path: 'storage://bukti-transfer/pb/$event/akun/$name',
  sentAt: DateTime(2026, 12, 23, 9),
);

SessionEvent _event(String id, Due due, {int day = 20}) => SessionEvent(
  id: id,
  title: 'Latihan rutin',
  start: DateTime(2026, 12, day, 19),
  durationMinutes: 120,
  venue: 'GOR Uji',
  dues: {'m1': due},
);

void main() {
  group('Pembagian kekurangan', () {
    test(
      'uang yang masuk dibagi ke semua sesi, masing-masing masih kurang',
      () {
        expect(splitReceived([30000, 30000], 40000), [20000, 20000]);
        expect(
          splitReceived([30000, 30000, 30000], 50000).reduce((a, b) => a + b),
          50000,
        );
      },
    );

    test('tidak ada yang kelebihan dan semua tetap punya sisa', () {
      for (final amounts in [
        [30000, 30000],
        [30000, 30000, 30000],
        [35000, 20000, 5000],
        [1000, 60000],
        [30000, 10000, 45500],
      ]) {
        final total = amounts.reduce((a, b) => a + b);
        for (var got = 500; got <= total - 500; got += 500) {
          final split = splitReceived(amounts, got);
          expect(split.reduce((a, b) => a + b), got, reason: '$amounts $got');
          for (var i = 0; i < amounts.length; i++) {
            expect(split[i], inInclusiveRange(0, amounts[i]));
            if (total - got >= 100 * amounts.length) {
              expect(split[i], lessThan(amounts[i]), reason: '$amounts $got');
            }
          }
        }
      }
    });

    test('satu sesi menerima semuanya', () {
      expect(splitReceived([60000], 40000), [40000]);
    });
  });

  group('Iuran yang kurang bayar', () {
    final due = Due(amount: 30000, proof: _proof('a.jpg'));
    final short = due.withPartial(20000, _now);

    test('belum lunas, sisanya saja yang ditagih, bukti lama tersimpan', () {
      expect(short.paid, isFalse);
      expect(short.received, 20000);
      expect(short.remaining, 10000);
      expect(short.isShort, isTrue);
      expect(short.awaitingCheck, isFalse);
      expect(short.remindable, isTrue);
      expect(short.partProofs, [due.proof!.path]);
      expect(short.proof, isNull);
      expect(short.receivedAt, _now);
    });

    test('bukti tambahan ditolak tidak menghapus uang yang sudah masuk', () {
      final second = short.copyWith(
        proof: _proof('b.jpg')
            .copyWith(status: ProofStatus.ditolak, reason: 'Buram'),
      );
      expect(second.remaining, 10000);
      expect(second.proofPaths, [due.proof!.path, second.proof!.path]);
    });

    test('bukti kedua yang masih kurang ditambahkan ke yang pertama', () {
      final again = short
          .copyWith(proof: _proof('b.jpg'))
          .withPartial(4000, _now);
      expect(again.received, 24000);
      expect(again.partProofs, hasLength(2));
    });

    test('lunas berarti tidak ada sisa', () {
      final paid = short.copyWith(paid: true, paidAt: _now);
      expect(paid.remaining, 0);
      expect(paid.moneyIn, 30000);
      expect(paid.isShort, isFalse);
    });

    test('nominal diturunkan sampai uangnya cukup: langsung lunas', () {
      expect(short.withAmount(20000, _now).paid, isTrue);
      expect(short.withAmount(25000, _now).remaining, 5000);
      expect(const Due(amount: 30000).withAmount(0, _now).paid, isFalse);
    });

    test('pengingat tidak menghapus uang yang sudah masuk', () {
      final timed = short.withReminder(_now.add(const Duration(days: 1)), 1);
      expect(timed.received, 20000);
      expect(timed.partProofs, short.partProofs);
      expect(timed.receivedAt, _now);
    });

    test('kas menghitung uang yang sudah masuk dan sisanya', () {
      final e = _event('s1', short);
      expect(e.collected, 20000);
      expect(e.outstanding, 10000);
    });

    test('batal ikut: uang yang sudah masuk jadi pengembalian', () {
      final e = _event('s1', short, day: 30).copyWith(rsvps: {'m1': Rsvp.ikut});
      final out = e.cancel('m1', _now, _sys, 30000).dues['m1']!;
      expect(out.refund?.status, RefundStatus.perlu);
      expect(out.moneyIn, 20000);
      final back = SessionEvent.rejoin(out, 30000);
      expect(back.refund, isNull);
      expect(back.remaining, 10000);
    });

    test('bukti dicek setelah batal: yang masuk jadi pengembalian', () {
      final e = _event('s1', due, day: 30);
      final cancelled = due.copyWith(cancelledAt: _now);
      expect(e.settleCancelled(cancelled, _sys).refund, isNull);
      final part = e.settleCancelled(cancelled.withPartial(20000, _now), _sys);
      expect(part.refund?.status, RefundStatus.perlu);
      expect(part.moneyIn, 20000);
    });

    test('tetap ada setelah disimpan di HP', () {
      final e = eventFromJson(
        (jsonDecode(jsonEncode(eventToJson(_event('s1', short)))) as Map)
            .cast<String, Object?>(),
      );
      final d = e.dues['m1']!;
      expect(d.received, 20000);
      expect(d.partProofs, short.partProofs);
      expect(d.receivedAt, _now);
    });
  });

  group('Kiriman ke server', () {
    ManageState state(Due due) =>
        ManageState(pb: _pb, events: [_event('s1', due)]);
    final due = Due(amount: 30000, proof: _proof('a.jpg'));

    SyncOp op(Due a, Due b) =>
        diffManage(state(a), state(b)).singleWhere((o) => o.table == 'dues');

    test('uang masuk dan buktinya dikirim dalam satu perubahan', () {
      final o = op(due, due.withPartial(20000, _now));
      expect(o.values['received'], 20000);
      expect(o.values['part_proofs'], ['pb/s1/akun/a.jpg']);
      expect(o.values.containsKey('proof_path'), isTrue);
      expect(o.values['proof_path'], isNull);
    });

    test('perubahan lain tidak membawa kolom baru', () {
      final o = op(due, due.copyWith(paid: true, paidAt: _now));
      expect(o.values.keys, isNot(contains('received')));
      expect(o.values.keys, isNot(contains('part_proofs')));
      final fresh = diffManage(
        const ManageState(),
        state(const Due(amount: 30000)),
      ).singleWhere((o) => o.table == 'dues');
      expect(fresh.values.keys, isNot(contains('received')));
      expect(fresh.values.keys, isNot(contains('part_proofs')));
      expect(fresh.values.keys, isNot(contains('received_at')));
    });

    test('dibaca kembali dari server, juga yang belum punya kolomnya', () {
      final d = dueFromRow({
        'amount': 30000,
        'paid': false,
        'received': 20000,
        'received_at': '2026-12-24T03:00:00Z',
        'part_proofs': ['pb/s1/akun/a.jpg'],
      });
      expect(d.remaining, 10000);
      expect(d.partProofs.single, endsWith('bukti-transfer/pb/s1/akun/a.jpg'));
      expect(d.partProofs.single, _proof('a.jpg').path);
      final old = dueFromRow({'amount': 30000, 'paid': false});
      expect(old.received, 0);
      expect(old.partProofs, isEmpty);
    });
  });

  group('Kabar untuk member', () {
    Due short(String event) => Due(
      amount: 30000,
      proof: _proof('a.jpg', event: event),
    ).withPartial(20000, _now.subtract(const Duration(hours: 1)));
    List<PlayerNotice> notices(List<SessionEvent> events) => playerNotices(
      [
        Membership(
          pbId: 'pb',
          memberId: 'm1',
          type: MemberType.tetap,
          events: events,
          // "Pengurus mengingatkan" hanya dari PB Plus.
          plusUntil: DateTime(2028),
        ),
      ],
      _now,
      const {'pb': 'PB Uji'},
    );

    test('satu transfer untuk dua sesi cukup satu kabar', () {
      final n = notices([
        _event('s1', short('s1'), day: 18),
        _event('s2', short('s2')),
      ]).single;
      expect(n.kind, NoticeKind.short);
      expect(n.title, 'Transfermu kurang Rp20.000');
      expect(n.amount, 20000);
      expect(n.message, contains('Rp40.000 dari Rp60.000'));
      expect(noticeSentence(n, _now).text, contains('Rp40.000 dari Rp60.000'));
      expect(noticeContents([n]), contains('transfer kurang'));
    });

    test('diingatkan setelah itu: sisanya saja yang disebut', () {
      final n = notices([_event('s1', short('s1').copyWith(remindedAt: _now))])
          .single;
      expect(n.kind, NoticeKind.reminder);
      expect(n.amount, 10000);
      expect(n.message, contains('Rp10.000'));
    });

    test('bukti tambahan ditolak: alasannya yang dikabarkan', () {
      final n = notices([
        _event(
          's1',
          short('s1').copyWith(
            proof: _proof('b.jpg')
                .copyWith(status: ProofStatus.ditolak, reason: 'Buram'),
          ),
        ),
      ]).single;
      expect(n.kind, NoticeKind.rejected);
    });
  });
}
