import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/smash_splash.dart';
import 'package:yukbadmin/app/splash/player_sprites.dart';

Widget _app(PlayerSprites sprites, {bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: SmashSplash(
      loadSprites: () async => sprites,
      child: Scaffold(
        body: Center(
          child: TextButton(onPressed: () {}, child: const Text('Isi app')),
        ),
      ),
    ),
  ),
);

/// Penyerap ketukan milik pembuka (bukan milik widget lain).
Finder get _blockers => find.byWidgetPredicate(
  (w) => w is AbsorbPointer && w.absorbing,
);

bool _blocking(WidgetTester tester) => _blockers.evaluate().isNotEmpty;

/// Gambar karakter baru untuk satu tes (dibaca sungguhan, di luar jam palsu).
Future<PlayerSprites> _fresh(WidgetTester tester) async =>
    (await tester.runAsync(PlayerSprites.load))!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('pembuka smash berjalan sekitar 2,4 detik lalu membuka app', (
    tester,
  ) async {
    final sprites = await _fresh(tester);
    await tester.pumpWidget(_app(sprites));
    await tester.pump(const Duration(milliseconds: 20));
    // Selama animasi, app di bawahnya tidak bisa ditekan.
    expect(_blocking(tester), isTrue);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    expect(find.text('Isi app'), findsOneWidget);
    expect(_blocking(tester), isFalse);
  });

  testWidgets('kurangi gerakan: pembuka hanya memudar singkat', (tester) async {
    final sprites = await _fresh(tester);
    await tester.pumpWidget(_app(sprites, reduceMotion: true));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Isi app'), findsOneWidget);
    expect(_blocking(tester), isFalse);
  });

  testWidgets('gambar karakter gagal dibaca: app langsung dibuka', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SmashSplash(
          loadSprites: () async => throw StateError('rusak'),
          child: const Scaffold(body: Text('Isi app')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Isi app'), findsOneWidget);
    expect(_blocking(tester), isFalse);
  });

  testWidgets('di awal hanya logo kok di tengah, sama dengan layar bawaan HP', (
    tester,
  ) async {
    final sprites = await _fresh(tester);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(sprites));
    await tester.pump();
    final logo = find.byType(SizedBox).evaluate().where((e) {
      final w = e.widget as SizedBox;
      return w.width == 96 && w.height == 96;
    });
    expect(logo, isNotEmpty);
    final center = tester.getCenter(find.byWidget(logo.first.widget));
    expect((center - const Offset(195, 422)).distance, lessThan(8));
    await tester.pumpAndSettle();
  });

  for (final size in const [Size(320, 640), Size(1200, 600), Size(800, 1280)]) {
    testWidgets('layar $size dengan teks besar tidak meluber', (tester) async {
      final sprites = await _fresh(tester);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(_app(sprites));
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 180));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpAndSettle();
      expect(find.text('Isi app'), findsOneWidget);
    });
  }

  testWidgets('app diganti di tengah animasi: tidak ada galat', (tester) async {
    final sprites = await _fresh(tester);
    await tester.pumpWidget(_app(sprites));
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });
}

