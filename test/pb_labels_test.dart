import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/features/pb/pages/public_members.dart';
import 'package:yukbadmin/features/pb/state/pb_relation.dart';

/// Tulisan pendek di kartu PB dan filter: kecocokan, rentang level, dan status.
void main() {
  Pb pb({
    String venue = 'GOR Amerta',
    int members = 26,
    int quota = 60,
    bool open = true,
    Level min = Level.d,
  }) => Pb(
    id: 'x',
    name: 'PB X',
    venue: venue,
    district: 'Bulak',
    area: 'Surabaya',
    memberCount: members,
    quota: quota,
    minLevel: min,
    maxLevel: Level.b,
    memberTypes: const {MemberType.tetap},
    feePerSession: 35000,
    sessions: const [
      PbSession(
        weekday: DateTime.wednesday,
        startHour: 19,
        startMinute: 0,
        endHour: 21,
        endMinute: 0,
        venue: 'GOR Amerta',
      ),
    ],
    artSeed: 1,
    about: '',
    rules: const [],
    manager: const PbManager(name: '', whatsapp: ''),
    openForNewMembers: open,
  );

  group('kecocokan PB', () {
    String? match(Level? level, Set<int> days) =>
        PlayerPreferences(level: level, weekdays: days).matchLabel(pb());

    test('menyebut yang benar-benar cocok', () {
      expect(match(Level.c, {3}), 'Level dan harimu cocok');
      expect(match(Level.c, {1}), 'Levelmu cocok');
      expect(match(Level.f, {3}), 'Harimu cocok');
      expect(match(Level.f, {1}), isNull);
    });

    test('level yang belum diisi tidak dianggap cocok', () {
      expect(const PlayerPreferences().matchLabel(pb(min: Level.f)), isNull);
    });
  });

  test('pilihan level ditulis sebagai rentang kalau bersambung', () {
    expect(levelsLabel(const {}), 'Semua level');
    expect(levelsLabel({Level.d}), 'Level D');
    expect(levelsLabel({Level.c, Level.d}), 'D sampai C');
    expect(levelsLabel({Level.s, Level.f, Level.d}), 'F, D, S');
  });

  test('status: hubungan akun didahulukan daripada sisa slot', () {
    expect(pbStatus(pb(quota: 30), null), 'Sisa 4 slot');
    expect(pbStatus(pb(quota: 30), PbRelation.member), 'PB-mu');
    expect(pbStatus(pb(), PbRelation.pengurus), 'Kamu pengurus');
    expect(pbStatus(pb(), PbRelation.menunggu), 'Menunggu diterima');
    expect(pbStatus(pb(open: false), null), 'Slot penuh');
    expect(pbStatus(pb(), null), isNull);
  });

  test('tempat: GOR dan kecamatan, kotanya ikut selama jaraknya belum ada', () {
    expect(pbVenue(pb(), null), 'GOR Amerta, Bulak, Surabaya');
    expect(pbVenue(pb(venue: ''), null), 'Bulak, Surabaya');
  });

  test('waktu main: sore dari pukul 15 sampai sebelum 18', () {
    DayPart at(int hour) => PbSession(
      weekday: 1,
      startHour: hour,
      startMinute: 0,
      endHour: hour + 2,
      endMinute: 0,
      venue: '',
    ).dayPart;
    expect(
      [
        for (final h in [10, 11, 14, 15, 17, 18]) at(h).label,
      ],
      ['Pagi', 'Siang', 'Siang', 'Sore', 'Sore', 'Malam'],
    );
  });

  test('siapa saja membernya dan sisa tempatnya', () {
    expect(membersLine([], 26), '26 member');
    expect(membersLine(['Andi'], 26), 'Andi dan 25 member lain');
    expect(
      membersLine(['Andi', 'Citra', 'Dewi'], 26),
      'Andi, Citra, dan 24 member lain',
    );
    expect(membersLine(['Andi', 'Citra'], 2), 'Andi dan Citra');
    expect(pbSeats(pb(quota: 30)), 'sisa 4 tempat');
    expect(pbSeats(pb(quota: 26)), 'slot penuh');
    expect(pbSeats(pb(open: false)), 'slot penuh');
  });
}
