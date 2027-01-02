import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Semua bilah yang melayang di atas isi (bilah judul ringkas dan bar tombol
/// bawah) berupa kaca buram, dan isi tergulir lewat di baliknya.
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
  about: 'Santai',
  rules: [],
  manager: PbManager(name: 'Bryan Carlie', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(manageProvider.notifier).registerPb(_pb);
    await tester.pumpAndSettle();
    return c;
  }

  /// Bilah judul ringkas di layar teratas sedang tampil.
  bool compactShown(WidgetTester tester) {
    final fade = tester.widget<AnimatedOpacity>(
      find
          .descendant(
            of: find.byType(YbCollapsingTitle).last,
            matching: find.byType(AnimatedOpacity),
          )
          // Bilah ringkas anak terakhir di Stack; isi halaman bisa punya
          // AnimatedOpacity sendiri.
          .last,
    );
    return fade.opacity == 1;
  }

  Future<void> scrollDown(WidgetTester tester) async {
    await tester.dragFrom(const Offset(160, 400), const Offset(0, -300));
    await tester.pumpAndSettle();
  }

  for (final (route, name) in [
    ('/bantuan', 'halaman terang (Bantuan)'),
    ('/kelola/member', 'kepala biru malam (Member)'),
    ('/kelola/pengurus', 'layar dorongan biru malam (Pengurus PB)'),
  ]) {
    testWidgets('bilah judul kaca muncul saat digulir: $name', (tester) async {
      // Layar pendek supaya isi yang sedikit pun tetap bisa digulir.
      final c = await start(tester, size: const Size(320, 480));
      if (route.startsWith('/kelola/member')) {
        c.read(routerProvider).go(route);
      } else {
        c.read(routerProvider).push(route);
      }
      await tester.pumpAndSettle();
      expect(compactShown(tester), isFalse);
      await scrollDown(tester);
      expect(compactShown(tester), isTrue);
    });
  }

  testWidgets('layar dorongan: bilah ringkas punya tombol kembali', (
    tester,
  ) async {
    final c = await start(tester, size: const Size(320, 480));
    c.read(routerProvider).go('/akun');
    await tester.pumpAndSettle();
    c.read(routerProvider).push('/bantuan');
    await tester.pumpAndSettle();
    await scrollDown(tester);
    expect(compactShown(tester), isTrue);
    final back = find.descendant(
      of: find.byType(YbCollapsingTitle).last,
      matching: find.byTooltip('Kembali'),
    );
    await tester.tap(back.last);
    await tester.pumpAndSettle();
    expect(c.read(routerProvider).state.uri.path, '/akun');
  });

  testWidgets('bar tombol bawah berupa kaca dan isi lewat di baliknya', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).push('/saran');
    await tester.pumpAndSettle();
    final bar = find.byType(BottomActionBar);
    expect(
      find.descendant(of: bar, matching: find.byType(BackdropFilter)),
      findsOneWidget,
    );
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    final list = find
        .descendant(
          of: find.byType(YbGlassBottomLayout),
          matching: find.byType(Scrollable),
        )
        .first;
    expect(tester.getRect(list).bottom, screen.height);

    // Digulir habis: isi paling bawah berhenti di atas bar.
    for (var i = 0; i < 10; i++) {
      await scrollDown(tester);
    }
    final position = tester.state<ScrollableState>(list).position;
    expect(position.pixels, position.maxScrollExtent);
    final barTop = tester.getRect(bar).top;
    final lastLink = tester.getRect(
      find.descendant(of: list, matching: find.byType(InkWell)).last,
    );
    expect(lastLink.bottom, lessThanOrEqualTo(barTop));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('kepala biru malam menutup saat kolom teks ditekan, '
      'tapi tidak saat layar dibuka', (tester) async {
    final c = await start(tester);
    // Profil PB kini berkepala sampul foto, jadi dipakai Tambah member.
    c.read(routerProvider).push('/member/baru');
    await tester.pumpAndSettle();
    expect(compactShown(tester), isFalse);
    await tester.tap(find.byType(TextFormField).first);
    await tester.pumpAndSettle();
    expect(compactShown(tester), isTrue);
  });

  testWidgets('bilah kaca di layar kecil dan teks besar', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await start(tester, size: const Size(320, 640));
    for (final route in ['/bantuan', '/kelola/pengurus', '/saran']) {
      c.read(routerProvider).push(route);
      await tester.pumpAndSettle();
      await scrollDown(tester);
      expect(tester.takeException(), isNull, reason: route);
      c.read(routerProvider).pop();
      await tester.pumpAndSettle();
    }
  });
}
