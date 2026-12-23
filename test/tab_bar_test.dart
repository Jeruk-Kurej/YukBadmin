import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/account/account_page.dart';
import 'package:yukbadmin/features/gear/pages/gear_feed_page.dart';
import 'package:yukbadmin/features/home/home_page.dart';
import 'package:yukbadmin/features/pb/pages/search_page.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Tab bar mengikuti Apple HIG: mengambang di atas isi, isi terlihat di balik
/// kacanya, item terakhir tidak tertutup, dan ikonnya bergaya SF Symbols.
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
    await tester.pumpAndSettle();
    return c;
  }

  const tabs = <(String, Type)>[
    ('/beranda', HomePage),
    ('/cari', SearchPage),
    ('/perlengkapan', GearFeedPage),
    ('/akun', AccountPage),
  ];

  Future<void> checkTabs(WidgetTester tester, ProviderContainer c) async {
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    for (final (route, page) in tabs) {
      c.read(routerProvider).go(route);
      await tester.pumpAndSettle();

      final bar = tester.getRect(find.byType(YbTabBar));
      // Isi gulir memanjang sampai dasar layar, di balik tab bar.
      final scroll = find.descendant(
        of: find.byType(page),
        matching: find.byType(Scrollable),
      );
      expect(
        tester.getRect(scroll.first).bottom,
        screen.height,
        reason: '$route: isi harus lewat di balik tab bar',
      );
      // Jarak bawah isi gulir minimal setinggi tab bar, jadi item terakhir
      // bisa digulir sampai di atasnya.
      final gap = ybScrollBottom(tester.element(find.byType(page)), 0);
      expect(
        gap,
        greaterThanOrEqualTo(screen.height - bar.top),
        reason: '$route: item terakhir tertutup tab bar',
      );
    }
  }

  testWidgets('shell memakai extendBody dan isi lewat di balik tab bar', (
    tester,
  ) async {
    final c = await start(tester);
    final shell = tester.widget<Scaffold>(
      find.ancestor(of: find.byType(YbTabBar), matching: find.byType(Scaffold)),
    );
    expect(shell.extendBody, isTrue);
    await checkTabs(tester, c);
  });

  testWidgets('item terakhir Beranda terlihat utuh di atas tab bar', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).go('/beranda');
    await tester.pumpAndSettle();

    final scrollable = find
        .descendant(
          of: find.byType(HomePage),
          matching: find.byType(Scrollable),
        )
        .first;
    // Gulir sampai mentok.
    for (var i = 0; i < 20; i++) {
      await tester.drag(scrollable, const Offset(0, -600));
      await tester.pumpAndSettle();
    }
    final position = tester.state<ScrollableState>(scrollable).position;
    expect(position.pixels, position.maxScrollExtent);

    // Kotak paling bawah yang masih bisa disentuh harus berada di atas kaca.
    final bar = tester.getRect(find.byType(YbTabBar));
    final content = find.descendant(
      of: find.byType(HomePage),
      matching: find.byWidgetPredicate(
        (w) => w is InkWell || w is ButtonStyleButton,
      ),
    );
    final lowest = content
        .evaluate()
        .map((e) => tester.getRect(find.byElementPredicate((x) => x == e)))
        .reduce((a, b) => a.bottom > b.bottom ? a : b);
    expect(lowest.bottom, lessThanOrEqualTo(bar.top));
  });

  testWidgets('pesan singkat muncul di atas tab bar, tidak di baliknya', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).go('/akun');
    await tester.pumpAndSettle();
    ScaffoldMessenger.of(tester.element(find.byType(AccountPage)))
        .showSnackBar(const SnackBar(content: Text('Uji pesan')));
    await tester.pumpAndSettle();
    final bar = tester.getRect(find.byType(YbTabBar));
    expect(
      tester.getRect(find.byType(SnackBar)).bottom,
      lessThanOrEqualTo(bar.top),
    );
  });

  testWidgets('ikon tab bergaya SF Symbols (CupertinoIcons)', (tester) async {
    await start(tester);
    final icons = tester.widgetList<Icon>(
      find.descendant(of: find.byType(YbTabBar), matching: find.byType(Icon)),
    );
    expect(icons, hasLength(4));
    for (final icon in icons) {
      expect(icon.icon!.fontFamily, 'CupertinoIcons');
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('kaca tab bar tembus pandang seperti bilah judul ringkas', (
    tester,
  ) async {
    await start(tester);
    final glass = tester.widget<BackdropFilter>(
      find.descendant(
        of: find.byType(YbTabBar),
        matching: find.byType(BackdropFilter),
      ),
    );
    expect(
      glass.filter,
      ImageFilter.blur(sigmaX: YbGlass.blur, sigmaY: YbGlass.blur),
    );
    final box = tester
        .widgetList<Container>(
          find.descendant(
            of: find.byType(YbTabBar),
            matching: find.byType(Container),
          ),
        )
        .map((w) => w.decoration)
        .whereType<BoxDecoration>()
        .first;
    expect(box.color, YbGlass.fill);
    expect(box.color!.a, lessThan(1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('tab bar mengambang di layar kecil dan teks besar', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await start(tester, size: const Size(320, 640));
    await checkTabs(tester, c);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tab bar di atas tombol navigasi HP, latarnya sampai tepi bawah',
    (tester) async {
      tester.view.viewPadding = const FakeViewPadding(top: 32, bottom: 48);
      tester.view.padding = const FakeViewPadding(top: 32, bottom: 48);
      final c = await start(tester);
      for (final (route, _) in tabs) {
        c.read(routerProvider).go(route);
        await tester.pumpAndSettle();
        expect(tester.getRect(find.byType(YbTabBar)).bottom, 844);
        for (final item in find.byType(NavigationDestination).evaluate()) {
          final box = tester.getRect(find.byWidget(item.widget));
          expect(
            box.bottom,
            lessThanOrEqualTo(844 - 48),
            reason: '$route: tab tertutup tombol navigasi HP',
          );
        }
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
