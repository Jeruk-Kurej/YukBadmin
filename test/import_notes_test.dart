import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

const _pb = Pb(
  id: 'pb-milikku',
  name: 'PB Uji',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: {MemberType.tetap, MemberType.insidental},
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

/// Impor catatan member: yang tampil hanya yang ikut disimpan.
void main() {
  Future<ProviderContainer> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(manageProvider.notifier).registerPb(_pb);
    await tester.pumpAndSettle();
    c.read(routerProvider).push('/impor');
    await tester.pumpAndSettle();
    return c;
  }

  testWidgets('nominal dan status bayar di catatan tidak ditampilkan', (
    tester,
  ) async {
    final c = await open(tester);
    expect(
      find.text('Nominal dan "lunas" dilewati. Iuran dicatat di menu Iuran.'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byType(TextField),
      'Andi Pratama - tetap - 300rb lunas\n'
      'Cahyo Wibowo (insidental) 150.000 belum',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Baca catatan'));
    await tester.pumpAndSettle();

    expect(find.text('Andi Pratama'), findsOneWidget);
    expect(find.text('Tetap'), findsOneWidget);
    expect(find.text('Cahyo Wibowo'), findsOneWidget);
    expect(find.text('Insidental'), findsOneWidget);
    for (final hidden in ['Rp', 'Lunas', 'Belum bayar', 'Nominal']) {
      expect(find.textContaining(hidden), findsNothing, reason: hidden);
    }

    await tester.tap(find.text('Simpan 2 member ke PB'));
    await tester.pumpAndSettle();
    expect(c.read(manageProvider).members, hasLength(2));
  });

  testWidgets('contohnya tanpa nominal', (tester) async {
    await open(tester);
    await tester.tap(find.text('Isi dengan contoh'));
    await tester.pumpAndSettle();
    final text = tester.widget<TextField>(find.byType(TextField)).controller!;
    expect(text.text, isNot(contains('rb')));
    expect(text.text, isNot(contains('lunas')));
  });
}
