import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/platform.dart';
import 'package:yukbadmin/core/widgets/level_bar.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';

import 'page_walk.dart';

/// Panduan resmi kedua HP, di setiap halaman: semua yang bisa ditekan cukup
/// besar dan punya nama untuk pembaca layar, dan pesan singkat tidak menutupi
/// tombol di bawah halaman.
///
/// Ukurannya layar yang sempit, tempat tombol paling mudah kekecilan.
const _android = Size(360, 800);
const _iphone = Size(375, 812);

/// Tujuh kotak hari atau level tidak muat selebar 48 dp di layar 360 dp. Level
/// di kartu member 41 dp, tetapi tingginya penuh dan kotaknya berdempet.
const _sevenChips = MinimumTapTargetGuideline(
  size: Size(41, 44),
  link: 'docs/DESIGN.md',
);

void main() {
  setUpAll(loadAppFonts);

  Future<Set<String>> problems(WidgetTester tester) async {
    final chips =
        find.byType(YbEqualChips).evaluate().isNotEmpty ||
        find.byType(YbLevelBar).evaluate().isNotEmpty;
    return {
      for (final guide in [
        if (chips)
          _sevenChips
        else if (ybIos)
          iOSTapTargetGuideline
        else
          androidTapTargetGuideline,
        labeledTapTargetGuideline,
      ])
        if (await guide.evaluate(tester) case final result
            when !result.passed &&
                // Petanya 180 dp; yang terukur hanya sisa di tepi layar.
                !(result.reason ?? '').contains('Peta lokasi GOR'))
          result.reason ?? guide.description,
    };
  }

  /// Pesan di halaman dengan bar tombol. Null kalau tidak menutupi barnya.
  Future<String?> message(WidgetTester tester) async {
    final bars = find.byType(BottomActionBar).hitTestable().evaluate();
    if (bars.isEmpty) return null;
    // Diukur dulu: bar yang tertutup pesan tidak ketemu lagi sesudahnya.
    final bar = bars.last.renderObject! as RenderBox;
    final top = bar.localToGlobal(Offset.zero).dy;
    final messenger = ScaffoldMessenger.of(bars.last)
      ..showSnackBar(const SnackBar(content: Text('Gambar dihapus')));
    await tester.pumpAndSettle();
    final box = find.descendant(
      of: find.byType(SnackBar),
      matching: find.byType(Material),
    );
    final gap = top - tester.getRect(box.first).bottom;
    messenger.removeCurrentSnackBar();
    await tester.pumpAndSettle();
    return gap >= 0 && gap <= 24 ? null : 'jarak pesan ke bar tombol $gap';
  }

  for (final (who, fresh, paid) in [
    for (final who in PageRole.values) (who, false, null),
    for (final who in PageRole.canBeFresh) (who, true, null),
    for (final e in PageWalk.paidPaths.entries) (e.key, false, e.value),
  ]) {
    testWidgets(
      '${who.name}${fresh ? ' baru' : ''}'
      '${paid == null ? '' : ' yang berlangganan'}: tombol cukup besar dan '
      'bernama, '
      'pesan di atas bar tombol',
      (tester) async {
        final handle = tester.ensureSemantics();
        final w = PageWalk(tester);
        await w.start(
          who,
          inset: ybIos ? 34 : 48,
          fresh: fresh,
          paid: paid != null,
          size: ybIos ? _iphone : _android,
        );
        final wrong = <String>[];
        for (final path in paid ?? w.paths(who)) {
          await w.open(path);
          final found = await problems(tester);
          if (await message(tester) case final text?) found.add(text);
          while (await w.down(420)) {
            found.addAll(await problems(tester));
          }
          wrong.addAll(found.map((text) => '$path: $text'));
        }
        expect(wrong, isEmpty);
        handle.dispose();
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );
  }
}
