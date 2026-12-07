import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart' show pbHighlight;

Pb _pb({int members = 0, bool open = true, Level minLevel = Level.d}) => Pb(
  id: 'pb-uji',
  name: 'PB Uji',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: members,
  quota: 30,
  minLevel: minLevel,
  maxLevel: Level.b,
  memberTypes: const {MemberType.tetap},
  feePerSession: 30000,
  sessions: const [],
  about: '',
  rules: const [],
  manager: const PbManager(name: 'Pengurus', whatsapp: '6281234567890'),
  openForNewMembers: open,
  artSeed: 0,
);

void main() {
  test('sisa kuota member disebut sebagai kuota, bukan tempat', () {
    expect(pbHighlight(_pb(members: 24)), 'Kuota tinggal 6');
    expect(pbHighlight(_pb(members: 29)), 'Kuota tinggal 1');
  });

  test('kuota penuh, ramah pemula, atau tanpa label', () {
    expect(pbHighlight(_pb(members: 30, open: false)), 'Kuota penuh');
    expect(pbHighlight(_pb(members: 10, minLevel: Level.e)), 'Ramah pemula');
    expect(pbHighlight(_pb(members: 10)), isNull);
  });
}
