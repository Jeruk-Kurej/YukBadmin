import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/discard_guard.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart'
    show YbFormHeader;

/// Tombol kembali selalu utuh di bawah jam dan bisa ditekan, di posisi gulir
/// mana pun, juga saat gulirannya berhenti di tengah kepala layar.
void main() {
  const both = TargetPlatformVariant({
    TargetPlatform.android,
    TargetPlatform.iOS,
  });

  Widget night({
    bool back = true,
    bool dirty = false,
    double content = 200,
    Widget? trailing,
  }) => DiscardGuard(
    dirty: dirty,
    child: Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Iuran sesi',
          back: back,
          trailing: trailing,
        ),
        body: ListView(
          padding: EdgeInsets.zero,
          children: [SizedBox(height: content, child: const Text('Isi'))],
        ),
      ),
    ),
  );

  Future<void> open(
    WidgetTester tester,
    Widget page, {
    double bar = 28,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(top: bar);
    tester.view.viewPadding = FakeViewPadding(top: bar);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: buildYbTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () =>
                    Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => page)),
                child: const Text('Buka layar'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Buka layar'));
    await tester.pumpAndSettle();
  }

  /// Menggulir kepala layar sejauh [offset], atau sampai habis kalau null.
  void scrollTo(WidgetTester tester, double? offset) {
    final outer = tester
        .state<NestedScrollViewState>(find.byType(NestedScrollView))
        .outerController;
    outer.jumpTo(offset ?? outer.position.maxScrollExtent);
  }

  bool compactShown(WidgetTester tester) =>
      tester
          .widget<AnimatedOpacity>(
            find
                .descendant(
                  of: find.byType(YbCollapsingTitle),
                  matching: find.byType(AnimatedOpacity),
                )
                .last,
          )
          .opacity ==
      1;

  final backButton = find.byTooltip('Kembali').hitTestable();

  Future<void> expectBackWorks(
    WidgetTester tester,
    double bar,
    String reason,
  ) async {
    expect(backButton, findsWidgets, reason: reason);
    expect(
      tester.getRect(backButton.last).top,
      greaterThanOrEqualTo(bar),
      reason: '$reason: tombol kembali tertimpa jam',
    );
    await tester.tap(backButton.last);
    await tester.pumpAndSettle();
    expect(find.text('Buka layar'), findsOneWidget, reason: reason);
  }

  const offsets = <double?>[0, 8, 10, 20, 43, 56, 100, null];

  for (final bar in [28.0, 36.0, 44.0]) {
    testWidgets('kembali bisa ditekan di semua posisi gulir, jam $bar', (
      tester,
    ) async {
      for (final offset in offsets) {
        final reason = 'gulir ${offset ?? 'habis'}, jam $bar';
        await open(tester, night(), bar: bar);
        scrollTo(tester, offset);
        await tester.pumpAndSettle();
        // Kepala biru malam yang naik ke jam sudah tertutup bilah ringkas.
        final title = tester
            .getRect(find.text('Iuran sesi', skipOffstage: false))
            .top;
        final button = tester
            .getRect(find.byType(YbNightIconButton, skipOffstage: false))
            .top;
        if (title < bar || button < bar) {
          expect(compactShown(tester), isTrue, reason: reason);
        }
        if (offset == 0) expect(compactShown(tester), isFalse);
        await expectBackWorks(tester, bar, reason);
      }
    }, variant: both);
  }

  testWidgets('seretan pendek yang berhenti di tengah kepala', (tester) async {
    await open(tester, night());
    final drag = await tester.startGesture(const Offset(200, 500));
    for (var i = 0; i < 6; i++) {
      await drag.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await drag.up();
    await tester.pumpAndSettle();
    await expectBackWorks(tester, 28, 'seretan pendek');
  });

  testWidgets('bilah yang sedang muncul atau memudar tidak menahan kembali', (
    tester,
  ) async {
    await open(tester, night());
    scrollTo(tester, 43);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await expectBackWorks(tester, 28, 'bilah sedang muncul');

    await open(tester, night());
    scrollTo(tester, 43);
    await tester.pumpAndSettle();
    scrollTo(tester, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    await expectBackWorks(tester, 28, 'bilah sedang memudar');
  });

  testWidgets('isian yang berubah tetap ditanyakan di semua posisi gulir', (
    tester,
  ) async {
    for (final offset in offsets) {
      await open(tester, night(dirty: true));
      scrollTo(tester, offset);
      await tester.pumpAndSettle();
      await tester.tap(backButton.last);
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsOneWidget, reason: '$offset');
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(find.text('Buka layar'), findsOneWidget, reason: '$offset');
    }
  });

  testWidgets('layar kecil dan teks besar', (tester) async {
    for (final offset in offsets) {
      await open(
        tester,
        night(content: 900),
        size: const Size(320, 640),
        textScale: 1.3,
      );
      scrollTo(tester, offset);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$offset');
      await expectBackWorks(tester, 28, 'layar kecil, gulir $offset');
    }
  });

  testWidgets('kepala terang juga selalu punya tombol kembali', (tester) async {
    for (final offset in <double>[0, 10, 20, 43, 56, 100]) {
      await open(
        tester,
        Scaffold(
          body: YbCollapsingTitle(
            title: 'Paket PB',
            back: true,
            child: SafeArea(
              bottom: false,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: const [
                  YbFormHeader(title: 'Paket PB'),
                  SizedBox(height: 1200),
                ],
              ),
            ),
          ),
        ),
      );
      tester
          .state<ScrollableState>(find.byType(Scrollable).last)
          .position
          .jumpTo(offset);
      await tester.pumpAndSettle();
      await expectBackWorks(tester, 28, 'kepala terang, gulir $offset');
    }
  });

  testWidgets('ikon jam gelap di atas bilah ringkas yang terang', (
    tester,
  ) async {
    Brightness? icons() => SystemChrome.latestStyle?.statusBarIconBrightness;
    await open(tester, night());
    expect(icons(), Brightness.light);
    // Kepala biru malam masih ada di balik bilah ringkas.
    scrollTo(tester, 43);
    await tester.pumpAndSettle();
    expect(icons(), Brightness.dark);
    scrollTo(tester, 0);
    await tester.pumpAndSettle();
    expect(icons(), Brightness.light);
  });

  testWidgets('layar tab: judul besar tetap sampai tergulir lewat', (
    tester,
  ) async {
    var tapped = 0;
    await open(
      tester,
      night(
        back: false,
        content: 1200,
        trailing: YbNightPill(
          icon: Icons.add_rounded,
          label: 'Tambah',
          onPressed: () => tapped++,
        ),
      ),
    );
    expect(find.byTooltip('Kembali'), findsNothing);
    scrollTo(tester, 20);
    await tester.pumpAndSettle();
    expect(compactShown(tester), isFalse);
    await tester.tap(find.text('Tambah'));
    expect(tapped, 1);
    scrollTo(tester, 100);
    await tester.pumpAndSettle();
    expect(compactShown(tester), isTrue);
    expect(find.byTooltip('Kembali'), findsNothing);
  });
}
