import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/covers.dart';
import 'package:yukbadmin/features/pb/pages/detail_page.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Pindah halaman harus beranimasi. Sebelumnya semua halaman muncul seketika
/// dan tidak ada tes yang menyadarinya.
void main() {
  testWidgets('kartu PB membesar ke detail, halaman bergeser masuk', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/cari');
    await tester.pumpAndSettle();
    final from = tester.getSize(find.byType(PbCover).first);

    await tester.tap(find.byType(PbPhotoCard).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Halaman detail masih dalam perjalanan.
    expect(tester.getTopLeft(find.byType(PbDetailPage)).dx, greaterThan(0));
    // Fotonya berada di antara ukuran kartu dan ukuran di detail.
    final flying = tester.getSize(find.byType(PbCover).last);
    expect(flying.height, greaterThan(from.height));
    expect(flying.height, lessThan(380));

    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(PbDetailPage)).dx, 0);
  });
}
