import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/widgets/auto_carousel.dart';
import 'package:yukbadmin/core/widgets/mascot.dart';

/// Karusel yang bergeser sendiri di Beranda: kapan bergerak, dan terutama
/// kapan harus diam.
void main() {
  const size = Size(360, 800);
  const stride = 312.0;

  Widget carousel({
    Key? key,
    int count = 3,
    void Function(int)? onTap,
    List<double> heights = const [120, 90, 100],
  }) => YbAutoCarousel(
    key: key,
    itemCount: count,
    itemWidth: (viewport) => 300,
    itemBuilder: (_, i, width, active) => GestureDetector(
      onTap: () => onTap?.call(i),
      child: Container(
        key: ValueKey('kartu-$i'),
        color: active ? Colors.green : Colors.grey,
        constraints: BoxConstraints(minHeight: heights[i % heights.length]),
        child: Text('Kartu $i'),
      ),
    ),
  );

  Future<void> pump(
    WidgetTester tester, {
    Widget? child,
    bool loop = true,
    MediaQueryData data = const MediaQueryData(size: size),
    bool ticker = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mascotLoopProvider.overrideWithValue(loop)],
        child: MaterialApp(
          builder: (_, app) => MediaQuery(data: data, child: app!),
          home: Scaffold(
            body: TickerMode(
              enabled: ticker,
              child: SingleChildScrollView(
                key: const ValueKey('halaman'),
                child: Column(
                  children: [child ?? carousel(), const SizedBox(height: 2000)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  ScrollPosition position(WidgetTester tester, [Finder? of]) => tester
      .state<ScrollableState>(
        find.descendant(
          of: of ?? find.byType(YbAutoCarousel),
          matching: find.byType(Scrollable),
        ),
      )
      .position;

  ScrollPosition page(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(const ValueKey('halaman')),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;

  /// Menunggu [time] dalam langkah kecil, seperti di HP.
  Future<void> wait(WidgetTester tester, Duration time) async {
    const step = Duration(milliseconds: 50);
    for (var t = Duration.zero; t < time; t += step) {
      await tester.pump(step);
    }
  }

  const turn = Duration(milliseconds: 5700);

  testWidgets('maju satu kartu, lalu kembali ke awal tanpa meloncat', (
    tester,
  ) async {
    await pump(tester);
    await wait(tester, const Duration(milliseconds: 4800));
    expect(position(tester).pixels, 0);
    await wait(tester, const Duration(milliseconds: 500));
    expect(position(tester).pixels, inExclusiveRange(0, stride));
    await wait(tester, const Duration(milliseconds: 600));
    expect(position(tester).pixels, stride);

    await wait(tester, const Duration(seconds: 5));
    expect(position(tester).pixels, stride * 2);

    // Dari kartu terakhir tetap maju ke kanan, lalu persis di kartu pertama.
    var before = position(tester).pixels;
    var jumped = false;
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      final now = position(tester).pixels;
      if (now < before) {
        expect(before, closeTo(stride * 3, 0.6));
        expect(now, closeTo(0, 0.6));
        jumped = true;
      }
      before = now;
    }
    expect(jumped, isTrue);
  });

  testWidgets('diam selama disentuh, mulai lagi beberapa detik setelahnya', (
    tester,
  ) async {
    await pump(tester);
    final finger = await tester.startGesture(const Offset(150, 50));
    await wait(tester, const Duration(seconds: 12));
    expect(position(tester).pixels, 0);
    await finger.up();
    await wait(tester, const Duration(seconds: 4));
    expect(position(tester).pixels, 0);
    await wait(tester, const Duration(seconds: 2));
    expect(position(tester).pixels, stride);
  });

  testWidgets('geseran jari berhenti rapi dan menunda gerak sendiri', (
    tester,
  ) async {
    await pump(tester);
    await wait(tester, const Duration(seconds: 3));
    await tester.drag(find.text('Kartu 0').first, const Offset(-200, 0));
    await wait(tester, const Duration(seconds: 2));
    expect(position(tester).pixels, closeTo(stride, 0.5));
    await wait(tester, const Duration(milliseconds: 2500));
    expect(position(tester).pixels, closeTo(stride, 0.5));
    // Geseran kecil kembali ke kartunya.
    await tester.drag(find.text('Kartu 1').first, const Offset(-60, 0));
    await wait(tester, const Duration(seconds: 2));
    expect(position(tester).pixels, closeTo(stride, 0.5));
  });

  testWidgets('geser terus melewati kartu terakhir kembali ke awal', (
    tester,
  ) async {
    await pump(tester);
    for (var i = 1; i <= 3; i++) {
      await tester.dragFrom(const Offset(300, 50), const Offset(-200, 0));
      await wait(tester, const Duration(milliseconds: 1500));
      expect(position(tester).pixels, closeTo(stride * (i % 3), 0.6));
    }
  });

  group('tidak bergerak sendiri', () {
    Future<void> expectStill(WidgetTester tester) async {
      await wait(tester, turn * 2);
      expect(position(tester).pixels, 0);
    }

    testWidgets('kurangi gerakan', (tester) async {
      await pump(
        tester,
        data: const MediaQueryData(size: size, disableAnimations: true),
      );
      await expectStill(tester);
    });

    testWidgets('pembaca layar', (tester) async {
      await pump(
        tester,
        data: const MediaQueryData(size: size, accessibleNavigation: true),
      );
      await expectStill(tester);
      // Tanpa salinan kartu yang membingungkan.
      expect(find.text('Kartu 0'), findsOneWidget);
    });

    testWidgets('di tes, dan tetap bisa digeser sampai ujung', (tester) async {
      await pump(tester, loop: false);
      await expectStill(tester);
      expect(find.text('Kartu 0'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        await tester.dragFrom(const Offset(300, 50), const Offset(-200, 0));
        await tester.pumpAndSettle();
      }
      expect(position(tester).pixels, position(tester).maxScrollExtent);
    });

    testWidgets('hanya satu kartu', (tester) async {
      await pump(tester, child: carousel(count: 1));
      await expectStill(tester);
    });

    testWidgets('tab lain sedang dibuka', (tester) async {
      await pump(tester, ticker: false);
      await expectStill(tester);
    });

    testWidgets('dialog atau halaman lain di atasnya', (tester) async {
      await pump(tester);
      final context = tester.element(find.byType(YbAutoCarousel));
      showDialog<void>(
        context: context,
        builder: (_) => const AlertDialog(title: Text('Tanya')),
      );
      await expectStill(tester);
      Navigator.of(context, rootNavigator: true).pop();
      await wait(tester, const Duration(seconds: 4));
      expect(position(tester).pixels, 0);
      await wait(tester, const Duration(seconds: 4));
      expect(position(tester).pixels, stride);
    });

    testWidgets('dialog di atas navigator tab', (tester) async {
      await pump(
        tester,
        child: SizedBox(
          height: 200,
          child: Navigator(
            onGenerateRoute: (_) =>
                MaterialPageRoute<void>(builder: (_) => carousel()),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      showDialog<void>(
        context: tester.element(find.byType(YbAutoCarousel)),
        builder: (_) => const AlertDialog(title: Text('Tanya')),
      );
      await expectStill(tester);
    });

    testWidgets('app di latar belakang', (tester) async {
      await pump(tester);
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump(turn * 2);
      expect(position(tester).pixels, 0);
      for (final s in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await wait(tester, turn);
      expect(position(tester).pixels, stride);
    });

    testWidgets('sudah tergulir keluar layar', (tester) async {
      await pump(tester);
      page(tester).jumpTo(900);
      await expectStill(tester);
      // Terlihat lagi: kartunya didiamkan dulu, tidak langsung berganti.
      page(tester).jumpTo(0);
      await wait(tester, const Duration(seconds: 4));
      expect(position(tester).pixels, 0);
      await wait(tester, const Duration(seconds: 4));
      expect(position(tester).pixels, stride);
    });
  });

  testWidgets('dua karusel tidak bergerak di detik yang sama', (tester) async {
    await pump(
      tester,
      child: Column(
        children: [
          carousel(key: const ValueKey('a')),
          carousel(key: const ValueKey('b')),
        ],
      ),
    );
    final a = position(tester, find.byKey(const ValueKey('a')));
    final b = position(tester, find.byKey(const ValueKey('b')));
    var movesA = 0;
    var movesB = 0;
    var (lastA, lastB) = (a.pixels, b.pixels);
    var (atA, atB) = (-100, -100);
    for (var i = 0; i < 500; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (a.pixels != lastA) {
        movesA++;
        atA = i;
      }
      if (b.pixels != lastB) {
        movesB++;
        atB = i;
      }
      // Jeda paling sedikit satu detik di antara keduanya.
      if (atA >= 0 && atB >= 0) expect((atA - atB).abs(), greaterThan(20));
      (lastA, lastB) = (a.pixels, b.pixels);
    }
    expect(movesA, greaterThan(20));
    expect(movesB, greaterThan(20));
  });

  testWidgets('gulir halaman dari atas kartu tidak terganggu', (tester) async {
    await pump(tester);
    await tester.drag(find.text('Kartu 0').first, const Offset(0, -300));
    await wait(tester, const Duration(seconds: 1));
    expect(page(tester).pixels, greaterThan(200));
    expect(position(tester).pixels, 0);
  });

  testWidgets('ketukan tetap sampai ke kartunya', (tester) async {
    final tapped = <int>[];
    await pump(tester, child: carousel(onTap: tapped.add));
    await tester.tap(find.text('Kartu 0').first);
    await wait(tester, turn);
    await tester.tap(find.text('Kartu 1').first);
    expect(tapped, [0, 1]);
  });

  testWidgets('semua kartu sama tinggi', (tester) async {
    await pump(tester, loop: false);
    for (var i = 0; i < 3; i++) {
      expect(tester.getSize(find.byKey(ValueKey('kartu-$i'))).height, 120);
    }
  });
}
