import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show ImageByteFormat, PictureRecorder;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/light_page_turn.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/batch_paint.dart';
import 'package:yukbadmin/core/widgets/comic.dart';
import 'package:yukbadmin/core/widgets/idle_motion.dart';
import 'package:yukbadmin/core/widgets/paywall.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/account/activity_pages.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/data/gear_repository.dart';
import 'package:yukbadmin/features/gear/pages/gear_feed_page.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/pb_plus/pb_plus_paywall.dart';
import 'package:yukbadmin/features/shop/pages/shop_paywall.dart';
import 'package:yukbadmin/main.dart';

/// Setahun latihan, seminggu sekali, semuanya ada iurannya.
class _YearOfDues extends MembershipNotifier {
  @override
  List<Membership> build() => [
    Membership(
      pbId: 'pb-uji',
      memberId: 'm-1',
      type: MemberType.tetap,
      events: [
        for (var i = 0; i < 52; i++)
          SessionEvent(
            id: 'e-$i',
            title: 'Latihan rutin',
            start: DateTime(2026, 1, 1 + 7 * i, 19),
            durationMinutes: 120,
            venue: 'GOR Uji',
            attendees: const {'m-1'},
            attendanceSaved: true,
            dues: const {'m-1': Due(amount: 40000, paid: true)},
          ),
      ],
    ),
  ];
}

/// Pagar supaya app tetap ringan di HP lama. Semua angka di sini batas kasar;
/// yang dijaga adalah pekerjaan yang diam-diam jadi berkali lipat.
void main() {
  void phone(WidgetTester tester, [Size size = const Size(360, 800)]) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> pass(WidgetTester tester, Duration time) async {
    final step = const Duration(milliseconds: 100);
    for (var t = Duration.zero; t < time; t += step) {
      await tester.pump(step);
    }
  }

  group('gerak yang berulang sendiri', () {
    late Animation<double> phase;
    late int paints;
    setUp(() => paints = 0);

    Future<ScrollController> pump(
      WidgetTester tester, {
      double above = 0,
      bool covered = false,
      bool still = false,
    }) async {
      phone(tester);
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [mascotLoopProvider.overrideWithValue(true)],
          child: MaterialApp(
            builder: (context, app) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: still),
              child: app!,
            ),
            home: Scaffold(
              body: YbCovered(
                covered: covered,
                child: SingleChildScrollView(
                  controller: scroll,
                  child: Column(
                    children: [
                      SizedBox(height: above),
                      YbLoop(
                        duration: const Duration(milliseconds: 2600),
                        rest: 0.4,
                        builder: (_, p) {
                          phase = p;
                          return CustomPaint(
                            size: const Size(100, 100),
                            painter: _Probe(() => paints++),
                          );
                        },
                      ),
                      const SizedBox(width: double.infinity, height: 3000),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      return scroll;
    }

    bool moving() => (phase as AnimationController).isAnimating;

    testWidgets('bergerak sebentar, lalu HP benar-benar istirahat', (
      tester,
    ) async {
      await pump(tester);
      expect(moving(), isTrue);
      await pass(tester, const Duration(seconds: 10));
      expect(moving(), isTrue);
      await pass(tester, const Duration(seconds: 8));
      expect(moving(), isFalse);
      expect(phase.value, 0.4);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('di luar layar diam, begitu terlihat mulai', (tester) async {
      final scroll = await pump(tester, above: 1500);
      await pass(tester, const Duration(seconds: 1));
      expect(moving(), isFalse);

      Future<void> to(double offset) async {
        scroll.animateTo(
          offset,
          duration: const Duration(milliseconds: 200),
          curve: Curves.linear,
        );
        await pass(tester, const Duration(milliseconds: 500));
      }

      await to(1200);
      expect(moving(), isTrue);
      await to(2500);
      expect(moving(), isFalse);
    });

    testWidgets('berhenti selama digulir, lalu jalan lagi', (tester) async {
      final scroll = await pump(tester);
      final finger = await tester.startGesture(const Offset(180, 600));
      await finger.moveBy(const Offset(0, -30));
      await tester.pump();
      await finger.moveBy(const Offset(0, -10));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(scroll.offset, greaterThan(0));
      expect(moving(), isFalse);

      await finger.up();
      await pass(tester, const Duration(seconds: 1));
      expect(moving(), isTrue);
    });

    testWidgets('gerak dimatikan di HP: tidak pernah bergerak', (tester) async {
      await pump(tester, still: true);
      await pass(tester, const Duration(seconds: 1));
      expect(moving(), isFalse);
      expect(phase.value, 0.4);
    });

    testWidgets('tertutup layar lain: tidak bergerak dan tidak digambar', (
      tester,
    ) async {
      await pump(tester, covered: true);
      await pass(tester, const Duration(seconds: 1));
      expect(moving(), isFalse);
      expect(paints, 0);
      await pump(tester);
      expect(moving(), isTrue);
      expect(paints, 1);
    });
  });

  group('pindah halaman di Android lama', () {
    Widget page(String name, {VoidCallback? onTap}) => Scaffold(
      body: Center(
        child: TextButton(onPressed: onTap, child: Text(name)),
      ),
    );

    /// Halaman [name] sedang disembunyikan perpindahannya.
    bool hidden(WidgetTester tester, String name) => tester
        .widgetList<YbCovered>(
          find.ancestor(
            of: find.text(name, skipOffstage: false),
            matching: find.byType(YbCovered, skipOffstage: false),
          ),
        )
        .any((c) => c.covered);

    testWidgets('selalu satu halaman saja yang digambar', (tester) async {
      phone(tester);
      late BuildContext first;
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            pageTransitionsTheme: const PageTransitionsTheme(
              builders: {TargetPlatform.android: YbLightPageTurn()},
            ),
          ),
          home: Builder(
            builder: (context) {
              first = context;
              return page('Lama');
            },
          ),
        ),
      );
      expect(hidden(tester, 'Lama'), isFalse);

      Navigator.of(first).push(
        MaterialPageRoute<void>(
          builder: (_) => page('Baru', onTap: () => taps++),
        ),
      );
      await tester.pump();
      var both = 0;
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (!hidden(tester, 'Lama') && !hidden(tester, 'Baru')) both++;
        // Lapisan tembus pandang sebesar layar yang membuat HP lama berat.
        expect(
          find.ancestor(
            of: find.text('Baru'),
            matching: find.byWidgetPredicate(
              (w) => w is FadeTransition || w is Opacity,
            ),
          ),
          findsNothing,
        );
      }
      expect(both, lessThanOrEqualTo(1));

      await tester.pumpAndSettle();
      expect(hidden(tester, 'Baru'), isFalse);
      expect(tester.getCenter(find.text('Baru')).dx, 180);
      await tester.tap(find.text('Baru'));
      expect(taps, 1);

      Navigator.of(first).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(hidden(tester, 'Baru'), isTrue);
      expect(hidden(tester, 'Lama'), isFalse);
      await tester.pumpAndSettle();
      expect(find.text('Baru'), findsNothing);
      expect(hidden(tester, 'Lama'), isFalse);
      expect(tester.getCenter(find.text('Lama')).dx, 180);
    });
  });

  group('halaman promosi', () {
    const names = ['satu', 'dua', 'tiga'];

    Future<void> pump(WidgetTester tester, [Widget? page]) async {
      phone(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [mascotLoopProvider.overrideWithValue(true)],
          child: MaterialApp(
            theme: buildYbTheme(),
            home:
                page ??
                YbPaywall(
                  badge: 'PB Plus',
                  freeLabel: 'Tanpa Plus',
                  paidLabel: 'Dengan Plus',
                  scenes: [
                    for (final n in names)
                      PaywallScene(
                        headline: 'Adegan $n',
                        caption: 'Penjelasan $n',
                        demo: (_, _) => const SizedBox(height: 40),
                      ),
                  ],
                  ctaLabel: 'Lanjut',
                  onCta: () {},
                  onClose: () {},
                ),
          ),
        ),
      );
    }

    /// Adegan yang tampil selama [seconds] detik, urut.
    Future<List<String>> watch(WidgetTester tester, int seconds) async {
      final seen = <String>[];
      for (var i = 0; i < seconds * 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        final now = [
          for (final n in names)
            if (find.text('Penjelasan $n').evaluate().isNotEmpty) n,
        ];
        if (now.length == 1 && seen.lastOrNull != now.single) {
          seen.add(now.single);
        }
      }
      return seen;
    }

    testWidgets('berputar sekali, lalu HP benar-benar istirahat', (
      tester,
    ) async {
      await pump(tester);
      expect(await watch(tester, 40), ['satu', 'dua', 'tiga', 'satu']);
      expect(tester.binding.hasScheduledFrame, isFalse);
      // Digeser sendiri sesudah itu tetap bisa, dan tidak berputar lagi.
      await tester.fling(find.text('Adegan satu'), const Offset(-300, 0), 900);
      expect((await watch(tester, 20)).last, 'dua');
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    for (final (name, first, page) in const [
      ('PB Plus', 2, PlusPaywall(scene: PlusScene.member, status: null)),
      ('Paket toko', 0, ShopPaywallPage()),
    ]) {
      testWidgets('$name berhenti di adegan awalnya', (tester) async {
        await pump(tester, page);
        await pass(tester, const Duration(seconds: 40));
        expect(tester.binding.hasScheduledFrame, isFalse);
        final pages = tester.widget<PageView>(find.byType(PageView)).controller;
        expect(pages!.page, first);
      });
    }

    testWidgets('tertutup layar lain: adegannya menunggu', (tester) async {
      await pump(tester);
      await tester.pump(const Duration(seconds: 1));
      final navigator = Navigator.of(tester.element(find.byType(YbPaywall)));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Bayar')),
          ),
        ),
      );
      await pass(tester, const Duration(seconds: 12));
      navigator.pop();
      expect(await watch(tester, 3), ['satu']);
      // Sesudah kembali, putarannya lanjut.
      expect((await watch(tester, 6)).last, 'dua');
    });
  });

  testWidgets('Riwayat hanya membangun bulan yang terlihat', (tester) async {
    phone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [membershipProvider.overrideWith(_YearOfDues.new)],
        child: MaterialApp(
          theme: buildYbTheme(),
          home: const TransactionsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final rows = find.byType(YbStatusText, skipOffstage: false);
    expect(rows, findsWidgets);
    expect(rows.evaluate().length, lessThan(20));
    // Yang di bawah tetap bisa dicapai.
    await tester.scrollUntilVisible(
      find.textContaining('toko partner'),
      600,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);
  });

  group('foto dibaca sebesar yang tampil', () {
    Future<ImageProvider> image(WidgetTester tester, Widget photo) async {
      tester.view.physicalSize = const Size(720, 1600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(home: SizedBox(width: 200, height: 200, child: photo)),
      );
      return tester.widget<Image>(find.byType(Image)).image;
    }

    const path = 'https://contoh.id/foto.jpg';

    testWidgets('di halaman: sedikit lebih lebar dari layar', (tester) async {
      final i = await image(
        tester,
        const YbPhoto(path: path, fallback: SizedBox()),
      );
      expect((i as ResizeImage).width, 900);
    });

    testWidgets('avatar dan logo: kecil', (tester) async {
      final i = await image(
        tester,
        const YbPhoto(path: path, fallback: SizedBox(), thumb: true),
      );
      expect((i as ResizeImage).width, 360);
    });

    testWidgets('yang bisa diperbesar: utuh', (tester) async {
      final i = await image(
        tester,
        const YbPhoto(path: path, fallback: SizedBox(), expand: false),
      );
      expect(i, isA<NetworkImage>());
    });
  });

  testWidgets('Jendela foto langsung menampilkan foto yang sudah dibaca', (
    tester,
  ) async {
    phone(tester);
    final dir = Directory.systemTemp.createTempSync('foto-uji');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/foto.png');
    await tester.runAsync(() async {
      final recorder = PictureRecorder();
      Canvas(recorder).drawColor(Colors.green, BlendMode.src);
      final photo = await recorder.endRecording().toImage(1200, 900);
      final png = await photo.toByteData(format: ImageByteFormat.png);
      file.writeAsBytesSync(png!.buffer.asUint8List());
    });
    // Halamannya sudah menampilkan foto yang dibaca lebih kecil.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox));
    await tester.runAsync(
      () => precacheImage(ResizeImage(FileImage(file), width: 450), context),
    );

    // Lebar foto yang sedang terlihat di jendela foto.
    int? shown() => tester
        .widgetList<RawImage>(
          find.descendant(
            of: find.byType(InteractiveViewer),
            matching: find.byType(RawImage),
          ),
        )
        .last
        .image
        ?.width;

    unawaited(showPhotoViewer(context, [file.path]));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(shown(), 450);

    // Begitu foto utuhnya selesai, gantian yang tajam.
    for (var i = 0; i < 50 && shown() != 1200; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(shown(), 1200);
  });

  test('Tepi putus-putus dihitung sekali untuk ukuran yang sama', () {
    const box = Rect.fromLTWH(0, 0, 300, 120);
    Path edge(Rect box) => dashedBox(box, radius: 22, dash: 7, step: 12);
    expect(identical(edge(box), edge(box)), isTrue);
    expect(identical(edge(box), edge(box.inflate(1))), isFalse);
    // Satu bentuk berisi semua potongannya, tersebar di sekeliling kotak.
    expect(edge(box).computeMetrics().length, greaterThan(60));
    expect(edge(box).getBounds().width, closeTo(300, 1));
    expect(edge(box).getBounds().height, closeTo(120, 1));
  });

  testWidgets('Perlengkapan hanya membangun produk yang terlihat', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          gearRepositoryProvider.overrideWithValue(const _ManyProducts()),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/perlengkapan');
    await tester.pumpAndSettle();
    expect((await c.read(allProductsProvider.future)).length, 80);
    expect(
      find.byType(ProductCard, skipOffstage: false).evaluate().length,
      inInclusiveRange(1, 16),
    );
  });

  // Yang digambar ulang saat halaman digulir seharusnya hanya letaknya.
  testWidgets('diam tidak menggambar apa pun, digulir hanya sedikit', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mascotLoopProvider.overrideWithValue(true),
          mapTilesEnabledProvider.overrideWithValue(false),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await pass(tester, const Duration(seconds: 1));

    for (final path in [
      '/beranda',
      '/cari',
      '/perlengkapan',
      '/akun',
      '/pb-ku',
      '/pb/pb-garuda-muda',
    ]) {
      c.read(routerProvider).go(path);
      await pass(tester, const Duration(seconds: 24));
      expect(tester.binding.hasScheduledFrame, isFalse, reason: '$path diam');

      final finger = await tester.startGesture(const Offset(180, 600));
      await finger.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 16));
      double scrolled() => tester
          .stateList<ScrollableState>(find.byType(Scrollable))
          .where((s) => s.position.axis == Axis.vertical)
          .fold(0, (most, s) => max(most, s.position.pixels));
      final from = scrolled();
      var painted = 0;
      debugOnProfilePaint = (_) => painted++;
      for (var i = 0; i < 30; i++) {
        await finger.moveBy(const Offset(0, -6));
        await tester.pump(const Duration(milliseconds: 16));
      }
      debugOnProfilePaint = null;
      expect(scrolled() - from, greaterThan(60), reason: '$path tergulir');
      await finger.up();
      await pass(tester, const Duration(milliseconds: 500));
      expect(painted / 30, lessThan(160), reason: '$path digulir');
    }
  });
}

/// Memberi tahu tiap kali benar-benar digambar.
class _Probe extends CustomPainter {
  const _Probe(this.onPaint);

  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_Probe old) => false;
}

class _ManyProducts implements GearRepository {
  const _ManyProducts();

  @override
  Future<List<Shop>> fetchShops() => const SeedGearRepository().fetchShops();

  @override
  Future<List<Product>> fetchProducts() async {
    final seed = await const SeedGearRepository().fetchProducts();
    return [
      for (var i = 0; i < 80; i++)
        Product(
          id: 'banyak-$i',
          shopId: seed[i % seed.length].shopId,
          name: 'Produk $i',
          category: seed[i % seed.length].category,
          price: 100000 + i,
          inStock: true,
          description: '',
          racket: seed[i % seed.length].racket,
          shoeSizes: seed[i % seed.length].shoeSizes,
          stringType: seed[i % seed.length].stringType,
        ),
    ];
  }
}
