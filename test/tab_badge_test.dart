import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/admin/state/admin_waiting.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/manage/data/manager_notices.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/manage/state/manager_notices.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

ManagerNotice _notice(ManagerNoticeKind kind, List<String> names) =>
    ManagerNotice(
      kind: kind,
      title: 'Uji',
      message: '',
      route: '/kelola/beranda',
      names: names,
    );

/// Angka merah di bilah tab: berapa yang menunggu di tab itu.
void main() {
  group('angka untuk pengurus', () {
    ({int members, int dues}) count(List<ManagerNotice> notices) {
      final c = ProviderContainer(
        overrides: [managerNoticesProvider.overrideWithValue(notices)],
      );
      addTearDown(c.dispose);
      return c.read(managerTabWaitingProvider);
    }

    test('permintaan gabung di Member; bukti dan pembatalan di Iuran', () {
      expect(
        count([
          _notice(ManagerNoticeKind.join, ['A', 'B', 'C', 'D']),
          _notice(ManagerNoticeKind.proof, ['E', 'F']),
          _notice(ManagerNoticeKind.refund, ['G']),
          _notice(ManagerNoticeKind.refundRequest, ['H']),
        ]),
        (members: 4, dues: 4),
      );
    });

    test('pengingat yang tidak menunggu jawaban tidak dihitung', () {
      expect(
        count([
          _notice(ManagerNoticeKind.unpaid, ['A']),
          _notice(ManagerNoticeKind.plusEnding, const []),
        ]),
        (members: 0, dues: 0),
      );
    });
  });

  Future<ProviderContainer> start(
    WidgetTester tester,
    String route, {
    ({int members, int dues}) manager = (members: 0, dues: 0),
    ({int pbs, int competitions, int shops}) admin = (
      pbs: 0,
      competitions: 0,
      shops: 0,
    ),
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          adminEmailsProvider.overrideWithValue({'bryan@contoh.id'}),
          managerTabWaitingProvider.overrideWithValue(manager),
          adminWaitingProvider.overrideWithValue(admin),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    await c.read(isAdminProvider.future);
    final pb = (await c.read(pbListProvider.future)).first;
    c.read(manageProvider.notifier).registerPb(pb);
    await tester.pumpAndSettle();
    c.read(routerProvider).go(route);
    await tester.pumpAndSettle();
    return c;
  }

  Map<int, YbTabBadge> badges(WidgetTester tester) =>
      tester.widget<YbTabBar>(find.byType(YbTabBar)).badges;
  Finder inBar(String text) =>
      find.descendant(of: find.byType(YbTabBar), matching: find.text(text));

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    final only = TargetPlatformVariant.only(platform);

    testWidgets('pengurus: di tab Member dan Iuran', (tester) async {
      await start(tester, '/kelola/beranda', manager: (members: 3, dues: 12));
      expect(badges(tester).keys, [1, 3]);
      expect(inBar('3'), findsOneWidget);
      expect(inBar('9+'), findsOneWidget);
      // Bulat, merah, dan tidak lebih kecil dari 20.
      final dot = tester.getSize(
        find.ancestor(of: inBar('3'), matching: find.byType(Container)).first,
      );
      expect(dot.height, greaterThanOrEqualTo(20));
      expect(dot.width, greaterThanOrEqualTo(20));
    }, variant: only);

    testWidgets('admin: di tab PB, Lomba, dan Toko', (tester) async {
      await start(
        tester,
        '/admin/konten',
        admin: (pbs: 1, competitions: 2, shops: 5),
      );
      expect(badges(tester).keys, [1, 2, 3]);
      for (final n in ['1', '2', '5']) {
        expect(inBar(n), findsOneWidget);
      }
    }, variant: only);

    testWidgets('tidak ada yang menunggu: tanpa angka', (tester) async {
      final c = await start(tester, '/kelola/beranda');
      expect(badges(tester), isEmpty);
      c.read(routerProvider).go('/beranda');
      await tester.pumpAndSettle();
      expect(badges(tester), isEmpty);
    }, variant: only);
  }
}
