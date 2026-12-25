import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Jam dan baterai harus terbaca: gelap di layar terang, putih di atas kepala
/// layar berwarna gelap.
void main() {
  testWidgets('warna ikon status bar mengikuti latar di bawahnya', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    Brightness? icons() => SystemChrome.latestStyle?.statusBarIconBrightness;

    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    expect(icons(), Brightness.light, reason: 'Beranda berkepala gelap');

    c.read(routerProvider).go('/cari');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PbPhotoCard).first);
    await tester.pumpAndSettle();
    expect(icons(), Brightness.light, reason: 'foto PB gelap');

    c.read(routerProvider).go('/pb-ku/pb-smash-surabaya');
    await tester.pumpAndSettle();
    expect(icons(), Brightness.light, reason: 'PB-ku berkepala gelap');

    c.read(routerProvider).go('/cari/peta');
    await tester.pumpAndSettle();
    expect(icons(), Brightness.light, reason: 'Peta PB berkepala gelap');

    c.read(routerProvider).go('/preferensi/ubah');
    await tester.pumpAndSettle();
    expect(icons(), Brightness.dark, reason: 'formulir berlatar terang');
  });
}
