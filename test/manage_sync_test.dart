import 'package:flutter_test/flutter_test.dart';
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
