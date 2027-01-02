import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/admin/pages/admin_summary.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/competition/data/competition_models.dart';
import 'package:yukbadmin/features/competition/state/competition_providers.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/payment/payment.dart';
import 'package:yukbadmin/features/payment/payment_log.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/shop/pages/subscription_card.dart';
import 'package:yukbadmin/main.dart';

final _now = DateTime(2026, 12, 2, 10);

Competition _draft(String me) => Competition(
  id: '',
  title: 'Lomba Bayar',
  organizer: 'Panitia',
  city: 'Surabaya',
  venue: 'GOR',
  startDate: DateTime(2026, 12, 20),
  endDate: DateTime(2026, 12, 20),
  registrationDeadline: DateTime(2026, 12, 15),
  categories: 'Ganda',
  entryFee: 0,
  contactWhatsapp: '6281234567890',
  status: CompetitionStatus.menungguBayar,
  createdBy: me,
  createdAt: _now,
);

const _shop = Shop(
  id: 'toko-uji',
  name: 'Toko Uji',
  address: 'Jl. Uji 1, Surabaya',
  district: 'Gubeng',
  whatsapp: '6282199990000',
  hours: 'Setiap hari',
  description: '',
);

void main() {
  group('ringkasan admin', () {
    ProviderContainer make() {
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(MemoryLocalStore()),
          nowProvider.overrideWithValue(() => _now),
        ],
      );
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).signInDemo();
      return c;
    }

    Future<AdminSummary> summary(ProviderContainer c) async {
      await c.read(paymentLogProvider.future);
      await c.read(allShopsProvider.future);
      await c.read(competitionsProvider.future);
      return c.read(adminSummaryProvider).value!;
    }

    test('kosong di awal; angka toko dan lomba dari data', () async {
      final c = make();
      final s = await summary(c);
      expect(s.monthIncome, 0);
      expect(s.listedShops, greaterThan(0));
      expect(s.liveCompetitions, greaterThan(0));
      expect(s.waitingCompetitions, 0);
    });

    test('pembayaran demo tercatat dan masuk pemasukan bulan ini', () async {
      final c = make();
      await c.read(competitionsProvider.future);
      final lomba = await c
          .read(competitionsProvider.notifier)
          .save(_draft(c.read(myUserKeyProvider)!));
      expect((await summary(c)).waitingCompetitions, 1);

      final outcome = await c
          .read(paymentGatewayProvider)
          .start(PaymentKind.promosiLomba, lomba.id);
      expect(outcome, isA<PaymentPaid>());
      c.read(ownShopProvider.notifier).register(_shop);
      await c
          .read(shopPaymentGatewayProvider)
          .start(PaymentKind.langgananToko, 'toko-uji');

      final log = await c.read(paymentLogProvider.future);
      expect(log, hasLength(2));
      expect(
        log.every((p) => p.isDemo && p.status == PaymentStatus.lunas),
        isTrue,
      );
      final s = await summary(c);
      expect(s.promoIncome, Pricing.competitionPromo);
      expect(s.shopIncome, Pricing.shopMonthly);
      expect(s.monthIncome, Pricing.competitionPromo + Pricing.shopMonthly);
    });

    test('pembayaran bulan lalu dan yang belum lunas tidak dihitung', () async {
      final c = make();
      await c.read(paymentLogProvider.future);
      final log = c.read(paymentLogProvider.notifier);
      await log.add(
        PaymentRecord(
          orderId: 'DEMO-lama',
          kind: PaymentKind.promosiLomba,
          refId: 'l-1',
          amount: 150000,
          status: PaymentStatus.lunas,
          createdAt: DateTime(2026, 11, 20),
          paidAt: DateTime(2026, 11, 20),
        ),
      );
      await log.add(
        PaymentRecord(
          orderId: 'YB-L-tunggu',
          kind: PaymentKind.promosiLomba,
          refId: 'l-2',
          amount: 150000,
          status: PaymentStatus.menunggu,
          createdAt: _now,
        ),
      );
      expect((await summary(c)).monthIncome, 0);
    });
  });

  group('ringkasan di layar', () {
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
            nowProvider.overrideWithValue(() => _now),
            adminEmailsProvider.overrideWithValue({'bryan@contoh.id'}),
          ],
          child: const YukBadminApp(),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      return c;
    }

    testWidgets('Akun admin: kartu Ringkasan dan Riwayat pembayaran', (
      tester,
    ) async {
      final c = await start(tester);
      c.read(routerProvider).go('/admin/akun');
      await tester.pumpAndSettle();
      expect(find.text('Pemasukan Desember 2026'), findsOneWidget);
      expect(find.text('Belum ada pemasukan bulan ini.'), findsOneWidget);
      expect(find.textContaining('Mode demo'), findsOneWidget);

      await c.read(competitionsProvider.future);
      final lomba = await c
          .read(competitionsProvider.notifier)
          .save(_draft(c.read(myUserKeyProvider)!));
      await c
          .read(paymentGatewayProvider)
          .start(PaymentKind.promosiLomba, lomba.id);
      await c.read(competitionsProvider.notifier).confirmPaid(lomba.id);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Rp25.000'), findsOneWidget);
      expect(find.text('1 pembayaran baru hari ini.'), findsOneWidget);

      await tester.ensureVisible(find.text('Riwayat pembayaran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Riwayat pembayaran'));
      await tester.pumpAndSettle();
      expect(find.text('Lomba Bayar'), findsOneWidget);
      expect(find.text('Hari ini'), findsOneWidget);
      expect(find.text('25rb'), findsOneWidget);
      // Yang lunas tidak diberi label lagi.
      expect(find.text('Lunas'), findsNothing);
      expect(find.text('Promosi lomba · demo'), findsOneWidget);
      // Barisnya membuka lombanya.
      await tester.tap(find.text('Lomba Bayar'));
      await tester.pumpAndSettle();
      expect(find.text('Ubah lomba'), findsOneWidget);
    });

    testWidgets('Riwayat pembayaran kosong', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).push('/admin/pembayaran');
      await tester.pumpAndSettle();
      expect(find.text('Belum ada pembayaran'), findsOneWidget);
    });

    testWidgets('layar kecil dan teks besar: Akun admin dan riwayat', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      await c.read(paymentLogProvider.future);
      await c
          .read(paymentLogProvider.notifier)
          .recordDemo(PaymentKind.langgananToko, 'toko-gesit');
      c.read(routerProvider).go('/admin/akun');
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      c.read(routerProvider).push('/admin/pembayaran');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
