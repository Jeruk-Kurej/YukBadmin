import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/widgets/half_sheet.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/pages/level_guide.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Tampilan level di Akun dan lembar "Arti level F sampai S".
void main() {
  Future<void> openAccount(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [localStoreProvider.overrideWithValue(MemoryLocalStore())],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/akun');
    await tester.pumpAndSettle();
  }

  testWidgets('urutan level di Akun bukan tombol', (tester) async {
    final handle = tester.ensureSemantics();
    await openAccount(tester);
    final scale = find.byType(LevelScale);
    expect(scale, findsOneWidget);
    for (final control in [InkWell, GestureDetector]) {
      expect(
        find.descendant(of: scale, matching: find.byType(control)),
        findsNothing,
      );
    }
    // Ketujuhnya berurutan, dan hanya level pemain yang menyala limau.
    Finder letter(Level level) =>
        find.descendant(of: scale, matching: find.text(level.label));
    final x = [for (final l in Level.values) tester.getCenter(letter(l)).dx];
    expect(x, orderedEquals([...x]..sort()));
    expect(
      [
        for (final l in Level.values)
          if (tester.widget<Text>(letter(l)).style!.color == YbColors.accent) l,
      ],
      [Level.f],
    );

    final node = find.semantics.byLabel(RegExp(r'Levelmu [F-S]\.')).evaluate();
    expect(node.single.getSemanticsData().actions, 0);
    handle.dispose();
  });

  testWidgets('panduan menjelaskan ketujuh level dan menandai levelmu', (
    tester,
  ) async {
    await openAccount(tester);
    await tester.tap(find.text('Arti level'));
    await tester.pumpAndSettle();
    expect(find.text('Arti level F sampai S'), findsOneWidget);
    expect(find.text('Levelmu'), findsOneWidget);

    final list = find
        .descendant(
          of: find.byType(DraggableScrollableSheet),
          matching: find.byType(Scrollable),
        )
        .first;
    for (final (name, detail) in levelMeanings.values) {
      await tester.scrollUntilVisible(
        find.descendant(
          of: find.byType(DraggableScrollableSheet),
          matching: find.text(detail),
        ),
        80,
        scrollable: list,
      );
      expect(
        find.descendant(
          of: find.byType(DraggableScrollableSheet),
          matching: find.text(name),
        ),
        findsOneWidget,
      );
    }
    await tester.scrollUntilVisible(
      find.textContaining('mulai dari F atau E'),
      80,
      scrollable: list,
    );
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openAccount(tester, size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Arti level'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('dengan huruf asli', () {
    // Huruf bawaan tes jauh lebih lebar, jadi barisnya terlipat lebih banyak
    // daripada di HP.
    setUpAll(() async {
      final files = Directory('assets/fonts').listSync().whereType<File>();
      for (final (family, name) in [
        (YbFonts.isi, 'PlusJakartaSans'),
        (YbFonts.judul, 'BricolageGrotesque'),
      ]) {
        final loader = FontLoader(family);
        for (final f in files) {
          if (f.path.contains(name) && f.path.endsWith('.ttf')) {
            loader.addFont(
              Future.value(ByteData.sublistView(f.readAsBytesSync())),
            );
          }
        }
        await loader.load();
      }
    });

    testWidgets('panduan yang belum habis tidak terlihat seperti sudah habis', (
      tester,
    ) async {
      await openAccount(tester, size: const Size(360, 800));
      await tester.tap(find.text('Arti level'));
      await tester.pumpAndSettle();
      final sheet = find.byType(DraggableScrollableSheet);
      // Bagian yang menipis di tepi bawah lembar.
      void Function(Canvas) edge() {
        final fade = tester
            .widgetList<CustomPaint>(
              find.descendant(of: sheet, matching: find.byType(CustomPaint)),
            )
            .map((paint) => paint.foregroundPainter)
            .whereType<YbSheetFade>()
            .single;
        return (canvas) => fade.paint(canvas, const Size(360, 400));
      }

      // Tiga level pertama langsung terbaca, sisanya ditandai masih ada.
      final bottom = tester.getRect(sheet).bottom;
      for (final level in [Level.f, Level.e, Level.d]) {
        final row = find.descendant(
          of: sheet,
          matching: find.text(levelMeanings[level]!.$2),
        );
        expect(tester.getRect(row).bottom, lessThan(bottom), reason: '$level');
      }
      expect(edge(), paints..rect());

      await tester.fling(
        find.text('Arti level F sampai S'),
        const Offset(0, -900),
        3000,
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.descendant(of: sheet, matching: find.byType(ListView)),
        const Offset(0, -900),
      );
      await tester.pumpAndSettle();
      expect(edge(), paintsNothing);
    });
  });
}
