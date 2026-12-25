import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/app/theme_mode.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/main.dart';

import 'page_walk.dart' show loadAppFonts;
import 'test_helpers.dart';

void main() {
  // Palet aktif disimpan global; kembalikan ke terang setelah tiap tes.
  tearDown(() => YbColors.use(Brightness.light));

  group('font dibundel', () {
    double? wght(TextStyle s) =>
        s.fontVariations?.where((v) => v.axis == 'wght').firstOrNull?.value;

    test('YbText memakai font dari aset, ketebalan lewat sumbu wght', () {
      for (final (s, family) in [
        (YbText.body(), YbFonts.isi),
        (YbText.label(), YbFonts.isi),
        (YbText.display(size: 17), YbFonts.judul),
        (YbText.hero(), YbFonts.judul),
        (YbText.score(), YbFonts.skor),
      ]) {
        expect(s.fontFamily, family);
        expect(wght(s), s.fontWeight!.value.toDouble());
      }
      expect(wght(YbText.body(weight: FontWeight.w600)), 600);
      expect(
        YbText.score().fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });

    test('tema Material ikut font isi dengan ketebalan yang benar', () {
      final t = buildYbTheme().textTheme;
      for (final s in [t.bodyMedium!, t.titleMedium!, t.labelLarge!]) {
        expect(s.fontFamily, YbFonts.isi);
        expect(wght(s), (s.fontWeight ?? FontWeight.w400).value.toDouble());
      }
    });

    // `fontWeight` saja tidak menebalkan huruf app, dan tidak ada galatnya.
    test('gaya tebal di layar selalu mengatur sumbu wght', () {
      final bold = RegExp(r'(?<!\w)TextStyle\([^;]*?fontWeight:[^;]*?\)');
      final files = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'));
      for (final file in files) {
        for (final m in bold.allMatches(file.readAsStringSync())) {
          expect(m[0], contains('fontVariations'), reason: file.path);
        }
      }
    });
  });

  testWidgets('sudut tombol teks tidak memotong hurufnya', (tester) async {
    await loadAppFonts();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildYbTheme(),
        home: Center(
          child: TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 44),
            ),
            onPressed: () {},
            child: const Text('Lihat paket'),
          ),
        ),
      ),
    );
    final button = find.descendant(
      of: find.byType(TextButton),
      matching: find.byType(Material),
    );
    final shape = tester
        .widget<Material>(button)
        .shape!
        .getOuterPath(tester.getRect(button));
    final label = tester.getRect(find.text('Lihat paket')).deflate(0.5);
    for (final corner in [label.topLeft, label.bottomLeft, label.bottomRight]) {
      expect(shape.contains(corner), isTrue, reason: '$corner');
    }
  });

  test('mode tampilan menentukan kecerahan', () {
    expect(
      resolveBrightness(ThemeMode.system, Brightness.dark),
      Brightness.dark,
    );
    expect(
      resolveBrightness(ThemeMode.light, Brightness.dark),
      Brightness.light,
    );
    expect(
      resolveBrightness(ThemeMode.dark, Brightness.light),
      Brightness.dark,
    );
  });

  Future<ProviderContainer> openAccount(
    WidgetTester tester, {
    LocalStore? store,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (store != null) localStoreProvider.overrideWithValue(store),
        ],
        child: const YukBadminApp(),
      ),
    );
    await tester.pumpAndSettle();
    await signInWithEmail(tester);
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Akun'));
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(YukBadminApp)));
  }

  Color scaffoldColor(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(Scaffold).first))
          .scaffoldBackgroundColor;

  testWidgets('pilih Gelap di Akun, lalu kembali ke Terang', (tester) async {
    final store = MemoryLocalStore();
    await openAccount(tester, store: store);
    expect(scaffoldColor(tester), YbPalette.light.bg);

    await tester.ensureVisible(find.text('Gelap'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelap'));
    await tester.pumpAndSettle();
    expect(YbColors.isDark, isTrue);
    expect(scaffoldColor(tester), YbPalette.dark.bg);
    expect(store.read(CacheKeys.themeMode), '"dark"');

    await tester.ensureVisible(find.text('Terang'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terang'));
    await tester.pumpAndSettle();
    expect(YbColors.isDark, isFalse);
    expect(scaffoldColor(tester), YbPalette.light.bg);
  });

  testWidgets('isian tidak hilang saat tema berganti', (tester) async {
    final c = await openAccount(tester);
    await tester.tap(cariPbTab);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'rungkut');
    await tester.pumpAndSettle();

    c.read(themeModeProvider.notifier).set(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(YbColors.isDark, isTrue);
    expect(find.text('rungkut'), findsOneWidget);
    expect(find.text('PB Kok Kuning'), findsOneWidget);
  });

  testWidgets('ikut sistem: berubah saat ponsel masuk mode gelap', (
    tester,
  ) async {
    await openAccount(tester);
    expect(YbColors.isDark, isFalse);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();
    expect(YbColors.isDark, isTrue);
    expect(scaffoldColor(tester), YbPalette.dark.bg);
  });

  testWidgets('mode gelap di layar kecil dan teks besar tidak meluber', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await openAccount(tester, size: const Size(320, 640));
    c.read(themeModeProvider.notifier).set(ThemeMode.dark);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    await tester.tap(cariPbTab);
    await tester.pumpAndSettle();
    expect(YbColors.isDark, isTrue);
  });
}
