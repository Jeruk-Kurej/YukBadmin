import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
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

/// Halaman berkepala gelap yang isinya [child], digambar 3 piksel per titik
/// seperti iPhone. Hasilnya warna piksel di tengah layar, dari atas ke bawah,
/// dan letak batas kepala dengan isinya.
Future<(List<Color>, double)> _column(
  WidgetTester tester,
  Widget child, {
  double headerExtra = 0,
}) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(1206, 2622);
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildYbTheme(),
      home: RepaintBoundary(
        key: key,
        child: Scaffold(
          body: YbNightLayout(
            header: YbNightHeader(
              title: 'Judul',
              back: false,
              bottom: SizedBox(height: 20 + headerExtra),
            ),
            body: ListView(padding: EdgeInsets.zero, children: [child]),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final edge = tester.getBottomLeft(find.byType(YbNightHeader)).dy;
  final colors = await tester.runAsync(() async {
    final image =
        await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary)
            .toImage(pixelRatio: 3);
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    final x = image.width ~/ 2;
    return [
      for (var y = 0; y < image.height; y++)
        Color(0xFF000000 | data.getUint32((y * image.width + x) * 4) >> 8),
    ];
  });
  return (colors!, edge);
}

void main() {
  testWidgets('garis atas kartu pertama tidak tertutup kepala halaman', (
    tester,
  ) async {
    final (colors, edge) = await _column(
      tester,
      const YbGroup(children: [SizedBox(height: 80)]),
    );
    final top = (edge * 3).round();
    // Garis tepinya 1 titik: 3 piksel penuh di layar iPhone.
    for (var y = top; y < top + 3; y++) {
      expect(colors[y], YbColors.edge, reason: 'piksel ${y - top}');
    }
  });

  testWidgets('batas kepala dan isi bersih, tanpa garis lain', (tester) async {
    for (final extra in [0.0, 0.17, 0.4, 0.5, 0.81]) {
      final (colors, edge) = await _column(
        tester,
        const SizedBox(height: 80),
        headerExtra: extra,
      );
      final y = (edge * 3).round();
      // Piksel tepat di batasnya boleh campuran kedua warna.
      for (var i = y - 6; i < y + 6; i++) {
        if (i == y || i == y - 1) continue;
        expect(
          colors[i],
          i < y ? YbColors.night : YbColors.bg,
          reason: 'tinggi +$extra, piksel $i',
        );
      }
    }
  });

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
              icon: Icons.add_rounded,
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
                  icon: Icons.add_rounded,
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

  // DESIGN.md §5a: layar tujuan memakai kepala biru malam.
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
        // Judul dan tombol kembalinya; kepalanya bisa dari YbNightHeader atau
        // langsung YbSheetHeader.
        expect(find.byType(YbNightBar), findsOneWidget);
        expect(find.byType(YbSheetHeader), findsOneWidget);
        await tester.tap(find.byTooltip('Kembali').first);
        await tester.pumpAndSettle();
        expect(find.byType(YbNightBar), findsNothing);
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
