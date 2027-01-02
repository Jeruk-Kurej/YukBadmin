import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

void main() {
  Future<ProviderContainer> open(WidgetTester tester, String route) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    c.read(routerProvider).push(route);
    await tester.pumpAndSettle();
    return c;
  }

  testWidgets('Bantuan: pengurus PB-ku bisa langsung ditanya', (tester) async {
    final launched = <String>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'launch') {
        launched.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final c = await open(tester, '/bantuan');
    final joined = c.read(membershipProvider).map((m) => m.pbId).toSet();
    final pb = c
        .read(pbListProvider)
        .value!
        .firstWhere((p) => joined.contains(p.id));
    expect(find.text('Tanya pengurus'), findsOneWidget);
    await tester.tap(find.text(pb.name));
    await tester.pump();
    expect(launched.single, contains(pb.manager.whatsapp));
  });

  testWidgets('PB tersimpan kosong: menunjuk bintang yang memang ada', (
    tester,
  ) async {
    final c = await open(tester, '/tersimpan');
    expect(find.text('Simpan PB yang kamu suka'), findsOneWidget);
    expect(find.textContaining('Tekan bintang di halaman PB'), findsOneWidget);
    expect(find.textContaining('Status gabung'), findsNothing);

    // Bintangnya memang ada di halaman PB.
    c.read(routerProvider).push('/pb/pb-smash-surabaya');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Simpan PB'), findsOneWidget);
  });
}
