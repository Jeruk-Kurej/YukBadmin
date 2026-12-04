import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';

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
  testWidgets('YbNightHeader dengan back menampilkan judul dan tombol Kembali',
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
          builder: (_, _) => const Scaffold(
            body: YbNightHeader(title: 'Iuran sesi'),
          ),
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
  });

  testWidgets('YbNightHeader tanpa back memakai judul besar dan trailing',
      (tester) async {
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

  testWidgets('kepala biru malam tidak meluber di layar kecil dan teks besar',
      (tester) async {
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
}
