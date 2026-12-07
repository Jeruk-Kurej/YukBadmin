import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/smash_splash.dart';

Widget _app({bool reduceMotion = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: SmashSplash(
      child: Scaffold(
        body: Center(
          child: TextButton(onPressed: () {}, child: const Text('Isi app')),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('pembuka smash berjalan sekitar 2 detik lalu membuka app', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    // Selama animasi, app di bawahnya tidak bisa ditekan.
    expect(find.byType(AbsorbPointer), findsWidgets);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pumpAndSettle();
    expect(find.text('Isi app'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Isi app'),
        matching: find.byWidgetPredicate(
          (w) => w is AbsorbPointer && w.absorbing,
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('kurangi gerakan: pembuka hanya memudar singkat', (tester) async {
    await tester.pumpWidget(_app(reduceMotion: true));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Isi app'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('Isi app'),
        matching: find.byWidgetPredicate(
          (w) => w is AbsorbPointer && w.absorbing,
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(_app());
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
  });
}
