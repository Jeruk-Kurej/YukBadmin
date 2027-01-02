import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/pages/public_members.dart';

Widget _host(PublicMember m) => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showPublicMemberSheet(context, m),
        child: const Text('buka'),
      ),
    ),
  ),
);

Pb _pb({int count = 26, bool open = true}) => Pb(
  id: 'pb-uji',
  name: 'PB Uji',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: count,
  quota: 30,
  minLevel: Level.f,
  maxLevel: Level.c,
  memberTypes: const {MemberType.tetap},
  feePerSession: 35000,
  sessions: const [],
  about: '',
  rules: const [],
  manager: const PbManager(name: 'Uji', whatsapp: '6281234567890'),
  openForNewMembers: open,
  artSeed: 0,
);

Future<void> _section(
  WidgetTester tester,
  Pb pb, [
  List<PublicMember> members = const [],
]) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        publicMembersProvider.overrideWith((ref, id) async => members),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                PbMembersBand(pb: pb),
                PublicMembersGrid(pb: pb),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('jumlah member dan sisa tempat di bawah foto PB', (tester) async {
    await _section(tester, _pb());
    expect(find.text('26 member · sisa 4 tempat'), findsOneWidget);
    expect(find.textContaining('tampil kalau'), findsOneWidget);
    await _section(tester, _pb(), const [
      PublicMember(name: 'Andi Nugroho'),
      PublicMember(name: 'Citra Indah'),
    ]);
    expect(
      find.text('Andi, Citra, dan 24 member lain · sisa 4 tempat'),
      findsOneWidget,
    );
  });

  testWidgets('PB penuh atau tutup tidak menjanjikan tempat', (tester) async {
    for (final pb in [_pb(count: 30), _pb(count: 31), _pb(open: false)]) {
      await _section(tester, pb);
      expect(find.textContaining('slot penuh'), findsOneWidget);
      expect(find.textContaining('sisa'), findsNothing);
    }
  });

  testWidgets('dua baris wajah, sisanya di Lihat semua', (tester) async {
    await _section(tester, _pb(), [
      for (var i = 1; i <= 12; i++) PublicMember(name: 'P$i Uji'),
    ]);
    expect(find.text('P7'), findsOneWidget);
    expect(find.text('P8'), findsNothing);
    expect(find.text('+19'), findsOneWidget);
    await tester.tap(find.text('Lihat semua'));
    await tester.pumpAndSettle();
    expect(find.byType(YbListRow), findsNWidgets(10));
    expect(find.byType(YbPager), findsOneWidget);
    expect(
      find.text('14 member lain memilih tidak menampilkan profilnya.'),
      findsOneWidget,
    );
  });

  testWidgets('semua profil tampil: tidak ada Lihat semua', (tester) async {
    await _section(tester, _pb(count: 1), const [PublicMember(name: 'Sinta')]);
    expect(find.text('Sinta · sisa 29 tempat'), findsOneWidget);
    expect(find.text('Lihat semua'), findsNothing);
  });

  test('baris server membawa foto profil', () {
    final m = publicMemberFromRow({
      'name': 'Bryan Carlie',
      'level': 'f',
      'area': 'Surabaya Utara',
      'weekdays': [1, 2],
      'avatar_url': 'https://contoh.id/foto.jpg',
    });
    expect(m.avatarUrl, 'https://contoh.id/foto.jpg');
  });

  test('server lama tanpa kolom foto tetap terbaca', () {
    final m = publicMemberFromRow({
      'name': 'Bryan Carlie',
      'level': null,
      'area': null,
      'weekdays': [],
    });
    expect(m.avatarUrl, isNull);
  });

  testWidgets('lembar profil memakai foto kalau ada', (tester) async {
    await tester.pumpWidget(
      _host(const PublicMember(name: 'Bryan Carlie', avatarUrl: '/x/foto.jpg')),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    final avatar = tester.widget<YbAvatar>(find.byType(YbAvatar));
    expect(avatar.photoPath, '/x/foto.jpg');
  });

  testWidgets('tanpa foto, lembar profil memakai inisial', (tester) async {
    await tester.pumpWidget(_host(const PublicMember(name: 'Bryan Carlie')));
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();
    expect(tester.widget<YbAvatar>(find.byType(YbAvatar)).photoPath, isNull);
    expect(find.text('BC'), findsOneWidget);
  });
}
