import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/look.dart';
import 'package:yukbadmin/app/platform.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/smash_splash.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Pilihan gaya Sistem / iOS / Android untuk admin.
void main() {
  tearDown(() => ybUseLook(YbLook.system));

  Future<ProviderContainer> start(
    WidgetTester tester, {
    LocalStore? store,
    bool admin = true,
    bool splash = false,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          splashEnabledProvider.overrideWithValue(splash),
          if (store != null) localStoreProvider.overrideWithValue(store),
          if (admin) adminEmailsProvider.overrideWithValue({'bryan@contoh.id'}),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    if (c.read(sessionProvider) == null) {
      c.read(sessionProvider.notifier).signInDemo();
    }
    // Pembuka dilewati sendiri kalau gambarnya belum siap (di tes selalu).
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> openAccount(WidgetTester tester, ProviderContainer c) async {
    await c.read(isAdminProvider.future);
    c.read(routerProvider).go('/akun');
    await tester.pumpAndSettle();
  }

  Finder choice(String label) => find.descendant(
    of: find.byType(YbSegmented<YbLook>),
    matching: find.text(label),
  );

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.scrollUntilVisible(
      choice(label),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(choice(label));
    await tester.pumpAndSettle();
    await tester.tap(choice(label));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  String where(ProviderContainer c) =>
      c.read(routerProvider).state.matchedLocation;

  testWidgets(
    'pilih iOS, Android, lalu Ikut HP: tampilan ikut berganti',
    (tester) async {
      final c = await start(tester);
      final phoneIsIos = ybIos;
      for (final (label, ios) in [
        ('iOS', true),
        ('Android', false),
        ('Ikut HP', phoneIsIos),
      ]) {
        await openAccount(tester, c);
        await choose(tester, label);
        expect(ybIos, ios, reason: label);
        // App dimulai ulang dari Beranda.
        expect(where(c), '/beranda', reason: label);
        expect(
          find.byType(NavigationBar),
          ios ? findsNothing : findsOneWidget,
          reason: label,
        );
        final theme = Theme.of(tester.element(find.byType(YbTabBar)));
        expect(
          theme.platform,
          ios ? TargetPlatform.iOS : TargetPlatform.android,
          reason: label,
        );
        expect(tester.takeException(), isNull);
      }
      // Pilihan tampilan tidak mengubah HP yang sebenarnya.
      expect(defaultTargetPlatform == TargetPlatform.iOS, phoneIsIos);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets('mengganti gaya memutar pembuka lagi', (tester) async {
    final c = await start(tester, splash: true);
    await openAccount(tester, c);
    final first = tester.state(find.byType(SmashSplash));
    await choose(tester, 'iOS');
    expect(tester.state(find.byType(SmashSplash)), isNot(same(first)));
    expect(where(c), '/beranda');
    // Tidak memutar ulang kalau pilihannya sama.
    await openAccount(tester, c);
    final second = tester.state(find.byType(SmashSplash));
    await choose(tester, 'iOS');
    expect(tester.state(find.byType(SmashSplash)), same(second));
    expect(where(c), '/akun');
  });

  testWidgets('bukan admin: pilihan gaya tidak ada', (tester) async {
    final c = await start(tester, admin: false);
    await openAccount(tester, c);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(find.text('Keluar'), findsWidgets);
    expect(find.byType(YbSegmented<YbLook>), findsNothing);
  });

  testWidgets('pilihan tersimpan per akun dan lepas saat keluar', (
    tester,
  ) async {
    final store = MemoryLocalStore();
    final c = await start(tester, store: store);
    await openAccount(tester, c);
    await choose(tester, 'iOS');

    // App dibuka lagi: langsung bergaya iOS.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    ybUseLook(YbLook.system);
    final again = await start(tester, store: store);
    expect(again.read(lookProvider), YbLook.ios);
    expect(ybIos, isTrue);

    again.read(sessionProvider.notifier).signOut();
    await tester.pumpAndSettle();
    expect(ybIos, isFalse);
    again.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    expect(ybIos, isTrue);
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    final c = await start(tester, size: const Size(320, 640), textScale: 1.3);
    await openAccount(tester, c);
    await choose(tester, 'iOS');
    expect(tester.takeException(), isNull);
  });
}
