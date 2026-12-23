import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';

const _pb = Pb(
  id: 'pb-x',
  name: 'PB Sinkron',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: {MemberType.tetap},
  feePerSession: 150000,
  sessions: [
    PbSession(
      weekday: 3,
      startHour: 19,
      startMinute: 0,
      endHour: 22,
      endMinute: 0,
      venue: 'GOR Uji',
    ),
  ],
  about: '',
  rules: [],
  manager: PbManager(name: 'Bryan Carlie', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

final _event = SessionEvent(
  id: 'e-1',
  title: 'Latihan rutin',
  start: DateTime(2026, 12, 2, 19),
  durationMinutes: 180,
  venue: 'GOR Uji',
);

const _andi = Member(id: 'm-1', name: 'Andi', type: MemberType.tetap);

void main() {
  test('PB baru: semua baris di-insert, induk lebih dulu, jadwal ikut', () {
    final ops = diffManage(
      const ManageState(),
      ManageState(pb: _pb, members: const [_andi], events: [_event]),
    );
    final tables = [for (final o in ops) o.table];
    expect(tables.indexOf('pbs'), lessThan(tables.indexOf('members')));
    expect(
      tables.indexOf('members'),
      lessThan(tables.indexOf('session_events')),
    );
    expect(tables, contains('pb_sessions'));
    expect(ops.firstWhere((o) => o.table == 'members').kind, SyncKind.insert);
  });

  test('member tidak pernah mengirim user_id', () {
    final rows = manageRows(
      const ManageState(
        pb: _pb,
        members: [
          Member(
            id: 'm-1',
            name: 'Andi',
            type: MemberType.tetap,
            account: 'akun-andi',
          ),
        ],
      ),
    );
    expect(rows['members']!['m-1']!.containsKey('user_id'), isFalse);
  });

  group('foto member yang punya akun', () {
    const rina = Member(
      id: 'm-2',
      name: 'Rina',
      type: MemberType.tetap,
      photoPath: 'https://x/profil-rina.jpg',
      account: 'akun-rina',
    );
    ManageState withMembers(List<Member> members) =>
        ManageState(pb: _pb, members: members);

    test('photo_url tidak ikut dikirim, member tanpa akun tetap dikirim', () {
      final ops = diffManage(
        withMembers(const [_andi, rina]),
        withMembers([
          _andi.copyWith(photoPath: 'https://x/andi.jpg'),
          Member(
            id: rina.id,
            name: rina.name,
            type: MemberType.insidental,
            account: rina.account,
          ),
        ]),
      );
      // Tiap baris dikirim sendiri dengan kolomnya sendiri, jadi kolom milik
      // Andi tidak membuat foto Rina menjadi kosong.
      expect(ops, hasLength(2));
      expect(ops.first.key, {'id': 'm-1'});
      expect(ops.first.values, {'photo_url': 'https://x/andi.jpg'});
      expect(ops.last.kind, SyncKind.update);
      expect(ops.last.key, {'id': 'm-2'});
      expect(ops.last.values, {'type': 'insidental'});
    });

    test('foto saja yang berbeda tidak mengirim apa pun', () {
      expect(
        diffManage(
          withMembers(const [rina]),
          withMembers([rina.copyWith(photoPath: 'https://x/lain.jpg')]),
        ),
        isEmpty,
      );
    });

    test('member baru bertautan akun dikirim tanpa photo_url', () {
      final ops = diffManage(
        withMembers(const []),
        withMembers([_andi.copyWith(photoPath: 'https://x/a.jpg'), rina]),
      );
      expect(ops, hasLength(2));
      expect(ops.first.values['photo_url'], 'https://x/a.jpg');
      expect(ops.last.values.containsKey('photo_url'), isFalse);
    });

    test('foto tanpa akun yang dihapus dikirim sebagai kosong', () {
      final ops = diffManage(
        withMembers([_andi.copyWith(photoPath: 'https://x/a.jpg')]),
        withMembers(const [_andi]),
      );
      expect(ops.single.values, {'photo_url': null});
    });

    test('foto dari server dan cache tetap terbaca', () {
      final fromServer = memberFromRow({
        'id': 'm-2',
        'name': 'Rina',
        'type': 'tetap',
        'level': null,
        'whatsapp': null,
        'photo_url': 'https://x/profil-rina.jpg',
        'user_id': 'akun-rina',
      });
      final cached = memberFromJson(memberToJson(fromServer));
      expect(cached.photoPath, 'https://x/profil-rina.jpg');
      expect(cached.account, 'akun-rina');
    });
  });

  test('tandai lunas hanya mengirim kolom yang berubah', () {
    final before = ManageState(
      pb: _pb,
      members: const [_andi],
      events: [
        _event.copyWith(dues: {'m-1': const Due(amount: 150000)}),
      ],
    );
    final paidAt = DateTime(2026, 12, 2, 22);
    final after = ManageState(
      pb: _pb,
      members: const [_andi],
      events: [
        _event.copyWith(
          dues: {'m-1': Due(amount: 150000, paid: true, paidAt: paidAt)},
        ),
      ],
    );
    final ops = diffManage(before, after);
    expect(ops, hasLength(1));
    final op = ops.single;
    expect(op.table, 'dues');
    expect(op.kind, SyncKind.update);
    expect(op.key, {'event_id': 'e-1', 'member_id': 'm-1'});
    expect(op.values.keys, unorderedEquals(['paid', 'paid_at']));
  });

  group('jadwal pengingat otomatis', () {
    final at = DateTime(2026, 12, 24, 15, 45);
    ManageState withDue(Due? due) => ManageState(
      pb: _pb,
      members: const [_andi],
      events: [
        _event.copyWith(dues: {'m-1': ?due}),
      ],
    );
    const unpaid = Due(amount: 150000);
    final planned = unpaid.withReminder(at, 3);

    test('iuran baru dikirim tanpa kolom yang belum tentu ada di server', () {
      final op = diffManage(withDue(null), withDue(unpaid)).single;
      expect(op.kind, SyncKind.insert);
      expect(op.values.keys, isNot(contains('remind_next_at')));
      expect(op.values.keys, isNot(contains('remind_every_days')));
      // Jadwalnya menyusul sendiri, supaya tagihannya tetap masuk.
      final ops = diffManage(withDue(null), withDue(planned));
      expect([for (final o in ops) o.kind], [
        SyncKind.insert,
        SyncKind.update,
      ]);
      expect(ops.first.values.keys, isNot(contains('remind_next_at')));
    });

    test('mengatur dan mematikan mengirim waktu dan ulangannya', () {
      expect(diffManage(withDue(unpaid), withDue(planned)).single.values, {
        'remind_next_at': at.toUtc().toIso8601String(),
        'remind_every_days': 3,
      });
      expect(
        diffManage(
          withDue(planned),
          withDue(planned.withReminder(null)),
        ).single.values,
        {'remind_next_at': null, 'remind_every_days': null},
      );
    });

    test('perubahan lain tidak mengirim balik jadwal', () {
      final ops = diffManage(
        withDue(planned),
        withDue(planned.copyWith(amount: 90000)),
      );
      expect(ops.single.values, {'amount': 90000});
    });

    test('lunas: jadwal dikosongkan server, app tidak mengirimnya', () {
      final paid = planned.copyWith(paid: true, paidAt: at);
      expect(paid.remindNextAt, isNull);
      final ops = diffManage(withDue(planned), withDue(paid));
      expect(ops.single.values.keys, unorderedEquals(['paid', 'paid_at']));

      // Lunasnya dibatalkan: status bayar dulu, baru jadwalnya.
      final undo = diffManage(withDue(paid), withDue(planned));
      expect(undo, hasLength(2));
      expect(undo.first.values['paid'], isFalse);
      expect(undo.last.values.keys, contains('remind_next_at'));
    });
  });

  test('hapus member menghasilkan delete setelah update', () {
    final ops = diffManage(
      ManageState(pb: _pb, members: const [_andi], events: [_event]),
      ManageState(pb: _pb, events: [_event]),
    );
    expect(ops.single.kind, SyncKind.delete);
    expect(ops.single.key, {'id': 'm-1'});
  });

  test('foto di HP tidak dikirim, alamat web dikirim', () {
    final rows = manageRows(
      ManageState(
        pb: Pb(
          id: _pb.id,
          name: _pb.name,
          venue: _pb.venue,
          district: _pb.district,
          area: _pb.area,
          memberCount: 0,
          quota: 30,
          minLevel: Level.d,
          maxLevel: Level.b,
          memberTypes: const {MemberType.tetap},
          feePerSession: 150000,
          sessions: const [],
          about: '',
          rules: const [],
          manager: _pb.manager,
          openForNewMembers: true,
          artSeed: 0,
          photoPaths: const ['/var/foto.jpg', 'https://x/foto.jpg'],
        ),
      ),
    );
    expect(rows['pbs']!['pb-x']!['photo_urls'], ['https://x/foto.jpg']);
  });

  test('dues_system sebagian dari server memakai nilai bawaan', () {
    final d = duesSystemFromRow({'timing': 'perOrang', 'cancelHours': 12});
    expect(d.timing, DuesTiming.perOrang);
    expect(d.cancelHours, 12);
    expect(d.matchPrice, const DuesSystem().matchPrice);
  });
}
