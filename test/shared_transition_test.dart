import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/covers.dart' show PbCover;
import 'package:yukbadmin/core/widgets/motion.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/shared.dart';
import 'package:yukbadmin/core/widgets/tab_back.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/data/club_repository.dart';
import 'package:yukbadmin/features/club/pages/club_pages.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/competition/pages/competition_pages.dart';
import 'package:yukbadmin/features/competition/widgets/competition_feed.dart';
import 'package:yukbadmin/features/content/pages/article_pages.dart';
import 'package:yukbadmin/features/content/widgets/fact_card.dart';
import 'package:yukbadmin/features/content/widgets/legend_card.dart';
import 'package:yukbadmin/features/gear/pages/gear_feed_page.dart';
import 'package:yukbadmin/features/gear/pages/product_detail_page.dart';
import 'package:yukbadmin/features/gear/pages/shop_detail_page.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/pages/detail_page.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

class _Reduced extends FakeAccessibilityFeatures {
  const _Reduced() : super(disableAnimations: true);
}

/// Anggota dua PB, karena PB-ku langsung membuka halamannya kalau hanya satu.
class _TwoPbs implements MembershipRepository {
  const _TwoPbs();

  @override
  List<Membership> forUser(String email, DateTime now) => [
    ...const SeedMembershipRepository().forUser(email, now),
    const Membership(
      pbId: 'pb-kok-kuning',
      memberId: 'saya',
      type: MemberType.insidental,
      fee: 25000,
      events: [],
    ),
  ];
}

/// Kartu yang ditekan membesar menjadi kepala halamannya, lalu kembali ke
/// tempatnya. Isi yang berganti di halaman yang sama memudar masuk.
void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    bool reduceMotion = false,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (reduceMotion) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const _Reduced();
      addTearDown(tester.platformDispatcher.clearAllTestValues);
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          nowProvider.overrideWithValue(() => DateTime(2026, 11, 16, 10)),
          membershipRepositoryProvider.overrideWithValue(const _TwoPbs()),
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

  Future<void> show(WidgetTester tester, Finder card) async {
    if (card.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        card,
        200,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(card.first);
    await tester.pumpAndSettle();
  }

  // Halaman asal, kartunya, dan halaman yang dibukanya.
  final cards = [
    ('kartu PB', '/cari', PbPhotoCard, PbDetailPage),
    ('kartu produk', '/perlengkapan', ProductCard, ProductDetailPage),
    ('toko', '/perlengkapan', ShopPhotoCard, ShopDetailPage),
    ('Tahukah Kamu?', '/artikel?jenis=edukasi', FactCard, ArticleDetailPage),
    ('Tips Legenda', '/artikel?jenis=tips', LegendTipCard, ArticleDetailPage),
    ('info lomba', '/info-lomba', CompetitionLead, CompetitionDetailPage),
    ('lomba lain', '/info-lomba', CompetitionRow, CompetitionDetailPage),
    (
      'lomba selesai',
      '/info-lomba',
      FinishedCompetitionRow,
      CompetitionDetailPage,
    ),
    ('foto PB di PB-ku', '/pb-ku', PbCover, ClubDetailPage),
  ];

  for (final (name, from, card, page) in cards) {
    testWidgets('$name membesar ke halamannya dan kembali', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).go(from);
      await tester.pumpAndSettle();
      await show(tester, find.byType(card));
      expect(find.byType(YbFlying), findsNothing);

      await tester.tap(find.byType(card).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(YbFlying), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(YbFlying), findsNothing);
      expect(find.byType(page), findsOneWidget);

      c.read(routerProvider).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(YbFlying), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(YbFlying), findsNothing);
      expect(find.byType(page), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('kepala PB-ku membuka menjadi foto Profil PB', (tester) async {
    final c = await start(tester);
    c.read(routerProvider).go('/pb-ku');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PbCover).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Info PB'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(YbFlying), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(PbDetailPage), findsOneWidget);
    // Kembali dua kali: tiap halaman pulang ke tempat asalnya.
    for (final page in [PbDetailPage, ClubDetailPage]) {
      expect(find.byType(page), findsOneWidget);
      c.read(routerProvider).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(YbFlying), findsOneWidget, reason: '$page');
      await tester.pumpAndSettle();
    }
    expect(find.byType(ClubListPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dibuka tanpa kartu: pindah halaman biasa', (tester) async {
    final c = await start(tester);
    c.read(routerProvider).push('/pb/pb-smash-surabaya');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(YbFlying), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(PbDetailPage), findsOneWidget);
  });

  testWidgets('"Kurangi gerakan": tidak ada yang membesar atau memudar', (
    tester,
  ) async {
    final c = await start(tester, reduceMotion: true);
    c.read(routerProvider).go('/perlengkapan');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sepatu').first);
    await tester.pump();
    expect(_shown(tester), 1);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ProductCard).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(YbFlying), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(ProductDetailPage), findsOneWidget);
  });

  testWidgets('iPhone: kartunya ikut jari saat halaman digeser', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).go('/cari');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PbPhotoCard).first);
    await tester.pumpAndSettle();
    final finger = await tester.startGesture(const Offset(4, 500));
    for (var i = 0; i < 8; i++) {
      await finger.moveBy(const Offset(30, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final at = tester.getRect(find.byType(YbFlying));
    await finger.moveBy(const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.getRect(find.byType(YbFlying)).width, lessThan(at.width));
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.byType(PbDetailPage), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('kartu di balik bilah tidak menimpa bilahnya', (tester) async {
    Widget card(double height) => SizedBox(
      height: height,
      child: const YbShared(
        tag: 'a',
        picture: ColoredBox(color: Colors.green),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => YbBehindBars(
            top: 60,
            child: Align(
              alignment: Alignment.topCenter,
              child: GestureDetector(
                // 60 dari 200 tingginya tertutup bilah.
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => Column(children: [card(400)]),
                  ),
                ),
                child: card(200),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tapAt(const Offset(100, 150));
    await tester.pump();
    Rect visible() {
      final clip = find
          .descendant(
            of: find.byType(YbFlying),
            matching: find.byType(ClipRect),
          )
          .first;
      return tester
          .widget<ClipRect>(clip)
          .clipper!
          .getClip(tester.getSize(clip));
    }

    await tester.pump(const Duration(milliseconds: 1));
    expect(visible().top, closeTo(60, 1));
    await tester.pump(const Duration(milliseconds: 60));
    expect(visible().top, inExclusiveRange(0, 60));
    await tester.pump(const Duration(milliseconds: 200));
    expect(visible().top, 0);
    await tester.pumpAndSettle();
  });

  group('foto yang ditekan', () {
    // Potongan foto yang digambar, di layar.
    Rect drawn() {
      late Rect hole;
      expect(
        find.byType(InteractiveViewer),
        paints..something((method, args) {
          if (method != #clipRRect) return false;
          hole = (args.first as RRect).outerRect;
          return true;
        }),
      );
      return hole;
    }

    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment(-0.8, 0.8),
              child: ZoomablePhoto(
                paths: ['https://contoh.id/poster.jpg'],
                child: SizedBox(width: 80, height: 60),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(ZoomablePhoto));
      // Jendelanya baru digambar di bingkai kedua.
      await tester.pump();
      await tester.pump();
    }

    testWidgets('membesar dari tempatnya, lalu kembali ke sana', (
      tester,
    ) async {
      await open(tester);
      final from = tester.getRect(find.byType(ZoomablePhoto));
      expect(drawn().center, within(distance: 1, from: from.center));
      expect(drawn().size, within(distance: 1, from: from.size));
      await tester.pump(const Duration(milliseconds: 100));
      final between = drawn();
      expect(between.width, greaterThan(from.width));
      await tester.pumpAndSettle();
      final full = drawn();
      expect(full.width, greaterThan(between.width));
      expect(full.center.dx, closeTo(400, 1));

      await tester.tap(find.byTooltip('Tutup foto'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 290));
      expect(drawn().center, within(distance: 12, from: from.center));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tutup foto'), findsNothing);
    });

    testWidgets('dibuka dari tombol: muncul di tengah', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Align(
              alignment: Alignment.bottomLeft,
              child: TextButton(
                onPressed: () =>
                    showPhotoViewer(context, ['https://contoh.id/a.jpg']),
                child: const Text('Lihat bukti'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Lihat bukti'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(drawn().center.dx, closeTo(400, 1));
      expect(drawn().width, greaterThan(200));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('ganti kategori: barisnya memudar masuk, kepalanya diam', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).go('/perlengkapan');
    await tester.pumpAndSettle();
    expect(_shown(tester), 1);
    await tester.tap(find.text('Sepatu').first);
    await tester.pump();
    expect(_shown(tester), 0);
    await tester.pump(const Duration(milliseconds: 80));
    expect(_shown(tester), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(_shown(tester), 1);
    // Yang memudar barisnya saja, bukan seluruh halaman.
    expect(
      find.ancestor(
        of: find.text('Sepatu').first,
        matching: find.descendant(
          of: find.byType(GearFeedPage),
          matching: find.byType(YbFreshRow),
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('Cari PB: filter memudar masuk, kata kunci langsung berganti', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).go('/cari');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'smash');
    await tester.pump();
    expect(_shown(tester, PbPhotoCard), 1);
    await tester.pumpAndSettle();
    c
        .read(filterProvider.notifier)
        .set(const PbFilter(query: 'smash', dayParts: {DayPart.malam}));
    await tester.pump();
    expect(_shown(tester, PbPhotoCard), 0);
    await tester.pumpAndSettle();
    expect(_shown(tester, PbPhotoCard), 1);
  });

  testWidgets('bintang simpan membesar saat dinyalakan saja', (tester) async {
    Future<void> set(bool on) => tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: YbPop(on: on, child: const Icon(Icons.star)),
        ),
      ),
    );
    double scale() => tester
        .widget<ScaleTransition>(
          find.descendant(
            of: find.byType(YbPop),
            matching: find.byType(ScaleTransition),
          ),
        )
        .scale
        .value;
    await set(false);
    expect(scale(), 1);
    await set(true);
    await tester.pump(const Duration(milliseconds: 60));
    expect(scale(), greaterThan(1.1));
    await tester.pumpAndSettle();
    expect(scale(), 1);
    await set(false);
    await tester.pump(const Duration(milliseconds: 60));
    expect(scale(), 1);
  });
}

/// Seberapa terlihat baris [card] yang baru berganti: 0 sampai 1.
double _shown(WidgetTester tester, [Type card = ProductCard]) {
  final row = find
      .ancestor(of: find.byType(card).first, matching: find.byType(YbFreshRow))
      .first;
  final paint = tester.widget<CustomPaint>(
    find.descendant(of: row, matching: find.byType(CustomPaint)).first,
  );
  return (paint.foregroundPainter! as YbTabCover).shown.value;
}
