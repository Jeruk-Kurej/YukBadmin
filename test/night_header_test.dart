import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart' show YbPageTitle;
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart'
    show PageHeader;
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

Widget _app(Widget page) {
  final router = GoRouter(
    initialLocation: '/b',
    routes: [
      GoRoute(
        path: '/a',
        builder: (_, _) => const Scaffold(body: Text('Halaman awal')),
      ),
      GoRoute(path: '/b', builder: (_, _) => page),
    ],
  );
  return MaterialApp.router(theme: buildYbTheme(), routerConfig: router);
}

void main() {
  testWidgets(
    'YbNightHeader dengan back menampilkan judul dan tombol Kembali',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/a',
        routes: [
          GoRoute(
            path: '/a',
            builder: (_, _) => const Scaffold(body: Text('Halaman awal')),
          ),
          GoRoute(
            path: '/b',
            builder: (_, _) =>
                const Scaffold(body: YbNightHeader(title: 'Iuran sesi')),
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp.router(theme: buildYbTheme(), routerConfig: router),
      );
      router.push('/b');
      await tester.pumpAndSettle();
      expect(find.text('Iuran sesi'), findsOneWidget);
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.text('Halaman awal'), findsOneWidget);
    },
  );

  testWidgets('YbNightHeader tanpa back memakai judul besar dan trailing', (
    tester,
  ) async {
    var tapped = 0;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: YbNightHeader(
            title: 'Member',
            back: false,
            trailing: YbNightPill(
              icon: Icons.add,
              label: 'Tambah',
              onPressed: () => tapped++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Member'), findsOneWidget);
    expect(find.byTooltip('Kembali'), findsNothing);
    await tester.tap(find.text('Tambah'));
    expect(tapped, 1);
  });

  testWidgets('YbNightLayout tidak menggandakan jarak atas', (tester) async {
    const bodyKey = Key('isi');
    const headerKey = Key('kepala');
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(402, 874),
          padding: EdgeInsets.only(top: 47),
          viewPadding: EdgeInsets.only(top: 47),
        ),
        child: _app(
          const Scaffold(
            body: YbNightLayout(
              header: YbNightHeader(key: headerKey, title: 'Pengurus PB'),
              body: SafeArea(child: SizedBox.expand(key: bodyKey)),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final headerBottom = tester.getBottomLeft(find.byKey(headerKey)).dy;
    expect(tester.getTopLeft(find.byKey(bodyKey)).dy, headerBottom);
  });

  testWidgets('kepala biru malam tidak meluber di layar kecil dan teks besar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final back in [true, false]) {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.3),
          ),
          child: _app(
            Scaffold(
              body: YbNightHeader(
                title: 'Lihat sebagai member PB Smash Surabaya',
                back: back,
                trailing: YbNightPill(
                  icon: Icons.add,
                  label: 'Buat sesi',
                  onPressed: () {},
                ),
                bottom: const Text('Transfer balik, lalu tandai.'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('onBack menggantikan aksi kembali bawaan', (tester) async {
    var back = 0;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: YbNightHeader(title: 'Periksa hasil', onBack: () => back++),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(back, 1);
    expect(find.text('Periksa hasil'), findsOneWidget);
  });

  // DESIGN.md §5a: layar tujuan memakai kepala biru malam, bukan PageHeader
  // atau judul polos.
  group('layar tujuan', () {
    const routes = {
      'Bantuan': '/bantuan',
      'Riwayat pembayaran': '/admin/pembayaran',
      'PB-ku': '/pb-ku',
      'Info lomba': '/info-lomba',
      'Lombaku': '/lombaku',
      'Tips Legenda': '/artikel?jenis=tips',
      'PB tersimpan': '/tersimpan',
    };

    Future<ProviderContainer> start(
      WidgetTester tester, {
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            // Riwayat pembayaran hanya untuk admin.
            adminEmailsProvider.overrideWithValue({'bryan@contoh.id'}),
          ],
          child: const YukBadminApp(),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      return c;
    }

    for (final MapEntry(key: name, value: route) in routes.entries) {
      testWidgets('$name memakai kepala biru malam', (tester) async {
        final c = await start(tester);
        c.read(routerProvider).push(route);
        await tester.pumpAndSettle();
        expect(find.byType(YbNightHeader), findsOneWidget);
        expect(find.byType(PageHeader), findsNothing);
        expect(find.byType(YbPageTitle), findsNothing);
        await tester.tap(find.byTooltip('Kembali').first);
        await tester.pumpAndSettle();
        expect(find.byType(YbNightHeader), findsNothing);
      });
    }

    testWidgets('layar kecil dan teks besar: ketujuh layar tidak meluber', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      for (final route in routes.values) {
        c.read(routerProvider).push(route);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: route);
        c.read(routerProvider).pop();
        await tester.pumpAndSettle();
      }
    });
  });
}
