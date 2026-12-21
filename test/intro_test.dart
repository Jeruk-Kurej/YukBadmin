import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/auth/intro_page.dart';
import 'package:yukbadmin/main.dart';

/// Pengenalan saat app pertama kali dibuka.
void main() {
  late MemoryLocalStore store;

  setUp(() => store = MemoryLocalStore());

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          introEnabledProvider.overrideWithValue(true),
        ],
        child: const YukBadminApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tiga slide, sambutan, lalu Masuk; tidak muncul lagi', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(find.text('Cari PB yang pas'), findsOneWidget);
    expect(find.text('Lewati'), findsOneWidget);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Main lebih rutin'), findsOneWidget);

    // Bisa juga digeser.
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.text('Urus PB tanpa ribet'), findsOneWidget);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Selamat datang di YukBadmin'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('tidak menyediakan pemesanan lapangan'),
      200,
    );
    expect(find.textContaining('tidak menyediakan pemesanan lapangan'), findsOneWidget);

    // Kembali ke slide terakhir, lalu maju lagi.
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(find.text('Urus PB tanpa ribet'), findsOneWidget);
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mulai'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk dengan email'), findsOneWidget);
    expect(store.read(CacheKeys.introSeen), 'true');

    // Dibuka ulang: langsung ke layar Masuk.
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester);
    expect(find.text('Masuk dengan email'), findsOneWidget);
    expect(find.text('Cari PB yang pas'), findsNothing);
  });

  testWidgets('Lewati langsung ke layar Masuk', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk dengan email'), findsOneWidget);
    expect(store.read(CacheKeys.introSeen), 'true');
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester, size: const Size(320, 640));
    for (var i = 0; i < 3; i++) {
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Selamat datang di YukBadmin'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Mulai'));
    await tester.pumpAndSettle();
    expect(find.text('Lanjut dengan Google'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
