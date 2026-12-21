import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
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

void main() {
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
