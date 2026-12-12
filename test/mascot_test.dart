import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/widgets/mascot.dart';
import 'package:yukbadmin/features/auth/intro_page.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Maskot pemandu di layar pengenalan dan tur.
void main() {
  void view(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> pumpIntro(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    view(tester, size);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(MemoryLocalStore()),
          introEnabledProvider.overrideWithValue(true),
        ],
        child: const YukBadminApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpHome(WidgetTester tester) async {
    view(tester, const Size(390, 844));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          nowProvider.overrideWithValue(() => DateTime(2026, 11, 16, 10)),
        ],
        child: const YukBadminApp(),
      ),
    );
    ProviderScope.containerOf(tester.element(find.byType(YukBadminApp)))
        .read(sessionProvider.notifier)
        .signInDemo();
    await tester.pumpAndSettle();
  }

  testWidgets('semua pose ada dan seukuran', (tester) async {
    await tester.runAsync(() async {
      for (final pose in MascotPose.values) {
        final data = await rootBundle.load(pose.asset);
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final image = (await codec.getNextFrame()).image;
        expect((image.width, image.height), (528, 660), reason: pose.asset);
        image.dispose();
      }
    });
  });

  testWidgets('tiap slide pengenalan punya pose sendiri', (tester) async {
    await pumpIntro(tester);
    for (final pose in [
      MascotPose.tunjuk,
      MascotPose.ajak,
      MascotPose.jelasin,
    ]) {
      expect(
        find.byWidgetPredicate(
          (w) => w is Mascot && w.pose == pose && w.active,
        ),
        findsOneWidget,
      );
      if (pose != MascotPose.jelasin) {
        await tester.tap(find.text('Lanjut'));
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('pengenalan di layar kecil dan teks besar tidak meluber', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpIntro(tester, size: const Size(320, 640));
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('ajakan tur menyapa, maskot tur berdiri di antara sasaran dan '
      'balon', (tester) async {
    await pumpHome(tester);
    expect(
      find.byWidgetPredicate((w) => w is Mascot && w.pose == MascotPose.sapa),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Mulai tur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mulai tur'));
    await tester.pumpAndSettle();

    // Akun demo sudah punya PB, jadi sasaran pertama adalah tab Cari PB di
    // bawah: maskot menunjuk ke bawah dan balon berada di atasnya.
    final guide = find.byKey(const ValueKey('maskot-tur'));
    MascotPose pose() => tester
        .widget<Mascot>(
          find.descendant(of: guide, matching: find.byType(Mascot)),
        )
        .pose;
    expect(pose(), MascotPose.tunjukBawah);
    expect(
      tester.getRect(find.text('Lanjut').last).bottom,
      lessThan(tester.getRect(guide).top + 24),
    );

    // Filter di layar Cari PB ada di atas: maskot menunjuk ke atas dan balon
    // di bawahnya.
    await tester.tap(find.text('Lanjut').last);
    await tester.pumpAndSettle();
    expect(pose(), MascotPose.tunjuk);
    expect(
      tester.getRect(find.text('Langkah 2 dari 5')).top,
      greaterThan(tester.getRect(guide).bottom - 24),
    );
  });

  group('gerak', () {
    Widget host({required bool loop, bool reduce = false}) => ProviderScope(
      overrides: [mascotLoopProvider.overrideWithValue(loop)],
      child: MediaQuery(
        data: MediaQueryData(disableAnimations: reduce),
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: Mascot(pose: MascotPose.tunjuk, height: 120)),
        ),
      ),
    );

    testWidgets('di app sungguhan terus bernapas', (tester) async {
      await tester.pumpWidget(host(loop: true));
      await tester.pump(const Duration(seconds: 5));
      expect(tester.hasRunningAnimations, isTrue);
    });

    testWidgets('tanpa loop, selesai setelah muncul', (tester) async {
      await tester.pumpWidget(host(loop: false));
      await tester.pumpAndSettle();
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('kurangi gerak membuatnya diam', (tester) async {
      await tester.pumpWidget(host(loop: true, reduce: true));
      await tester.pump();
      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}
