import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/manage/pages/location_picker.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

const _pb = Pb(
  id: 'pb-milikku',
  name: 'PB Lokasi',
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

void main() {
  testWidgets('pengurus menandai lokasi PB di Profil PB', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mapTilesEnabledProvider.overrideWithValue(false)],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(manageProvider.notifier).registerPb(_pb);
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/kelola/beranda');
    await tester.pumpAndSettle();
    c.read(routerProvider).push('/kelola/profil');
    await tester.pumpAndSettle();

    final map = find.descendant(
      of: find.byType(LocationPicker),
      matching: find.byType(FlutterMap),
    );
    await tester.ensureVisible(map);
    await tester.pumpAndSettle();
    expect(find.textContaining('Ketuk peta di lokasi GOR'), findsOneWidget);
    await tester.tapAt(tester.getCenter(map));
    // FlutterMap membedakan ketuk dan ketuk ganda; tunggu jedanya.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Hapus titik'), findsOneWidget);

    await tester.ensureVisible(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();
    final pb = c.read(manageProvider).pb!;
    expect(pb.latitude, isNotNull);
    expect(pb.longitude, isNotNull);
  });
}
