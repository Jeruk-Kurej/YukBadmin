import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/features/pb/state/join_request_providers.dart';
import 'package:yukbadmin/features/pb/state/pb_relation.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

void main() {
  group('jendela foto', () {
    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ZoomablePhoto(
                  paths: const ['https://contoh.id/poster.jpg'],
                  label: 'Perbesar poster',
                  child: const SizedBox(width: 80, height: 80),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.bySemanticsLabel('Perbesar poster'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tutup foto'), findsOneWidget);
    }

    testWidgets('tombol X menutup', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Tutup foto'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tutup foto'), findsNothing);
    });

    testWidgets('tekan foto tidak menutup, tekan area gelap menutup', (
      tester,
    ) async {
      await open(tester);
      await tester.tapAt(tester.getCenter(find.byType(PhotoPlaceholder)));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tutup foto'), findsOneWidget);

      await tester.tapAt(const Offset(20, 560));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tutup foto'), findsNothing);
    });

    testWidgets('tanpa foto, tidak ada yang bisa diperbesar', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ZoomablePhoto(
            paths: [null, ''],
            label: 'Perbesar poster',
            child: SizedBox(width: 80, height: 80),
          ),
        ),
      );
      expect(find.bySemanticsLabel('Perbesar poster'), findsNothing);
    });
  });

  group('hubungan dengan PB di Cari PB', () {
    Future<ProviderContainer> start(
      WidgetTester tester, {
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mapTilesEnabledProvider.overrideWithValue(false),
            nowProvider.overrideWithValue(() => DateTime(2026, 11, 16, 10)),
          ],
          child: const YukBadminApp(),
        ),
      );
      return ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
    }

    Pb pbById(ProviderContainer c, String id) =>
        c.read(pbListProvider).requireValue.firstWhere((pb) => pb.id == id);

    testWidgets('member dan pengurus terlihat di kartu', (tester) async {
      final c = await start(tester);
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      // Akun contoh adalah member PB Smash.
      expect(
        c.read(pbRelationProvider('pb-smash-surabaya')),
        PbRelation.member,
      );
      expect(c.read(pbRelationProvider('pb-rajawali')), isNull);

      final own = copyPb(pbById(c, 'pb-rajawali'), id: 'pb-milikku');
      c.read(manageProvider.notifier).registerPb(own);
      await tester.pumpAndSettle();
      expect(c.read(pbRelationProvider('pb-milikku')), PbRelation.pengurus);

      c.read(routerProvider).go('/cari');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byWidgetPredicate(
          (w) => w is PbRelationTag && w.relation == PbRelation.member,
        ),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(PbRelationTag), findsWidgets);
    });

    testWidgets('permintaan yang menunggu punya bagian sendiri', (
      tester,
    ) async {
      final c = await start(tester);
      c
          .read(sessionProvider.notifier)
          .signInEmail(name: 'Rina Pratiwi', email: 'rina@contoh.id');
      await tester.pumpAndSettle();
      await c
          .read(joinRequestsProvider.notifier)
          .send(
            pb: pbById(c, 'pb-rajawali'),
            name: 'Rina Pratiwi',
            whatsapp: '082222222222',
          );
      expect(c.read(pbRelationProvider('pb-rajawali')), PbRelation.menunggu);

      c.read(routerProvider).go('/cari');
      await tester.pumpAndSettle();
      expect(
        find.text('Menunggu pengurus menerima permintaanmu'),
        findsOneWidget,
      );
    });

    testWidgets('bagian menunggu tidak meluber di layar kecil dan teks besar', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      c
          .read(sessionProvider.notifier)
          .signInEmail(name: 'Rina Pratiwi', email: 'rina@contoh.id');
      await tester.pumpAndSettle();
      await c
          .read(joinRequestsProvider.notifier)
          .send(
            pb: pbById(c, 'pb-rajawali'),
            name: 'Rina Pratiwi',
            whatsapp: '082222222222',
          );
      c.read(routerProvider).go('/cari');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text('Menunggu pengurus menerima permintaanmu'),
        findsOneWidget,
      );
    });
  });
}
