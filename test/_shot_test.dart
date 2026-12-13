import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/gear/pages/gear_feed_page.dart';
import 'package:yukbadmin/core/widgets/covers.dart';
import 'package:yukbadmin/main.dart';

void main() {
  testWidgets('hero', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(tester.element(find.byType(YukBadminApp)));
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    Future<void> fly(String route, Finder card, Finder image) async {
      c.read(routerProvider).go(route);
      await tester.pumpAndSettle();
      if (card.evaluate().isEmpty) {
        await tester.scrollUntilVisible(card, 250, scrollable: find.byType(Scrollable).first);
      }
      await tester.ensureVisible(card.first);
      await tester.pumpAndSettle();
      await tester.tap(card.first);
      await tester.pump();
      final widths = <String>[];
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 80));
        widths.add([for (final e in image.evaluate()) (e.renderObject! as RenderBox).hasSize ? (e.renderObject! as RenderBox).size.toString() : '-'].join(' '));
      }
      debugPrint('$route ${card.toString().substring(0, 0)}$widths');
      await tester.pumpAndSettle();
      c.read(routerProvider).pop();
      await tester.pumpAndSettle();
    }
    await fly('/cari', find.byType(PbPhotoCard), find.byType(PbCover));
    await fly('/beranda', find.byType(PbTallCard), find.byType(PbCover));
    await fly('/perlengkapan', find.byType(ProductCard), find.byType(ProductImage));
    await fly('/tersimpan', find.byType(PbListCard), find.byType(PbCover));
  });
}
