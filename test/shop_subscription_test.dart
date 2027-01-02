import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart'
    show LabeledField;
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/payment/payment.dart';
import 'package:yukbadmin/features/payment/payment_log.dart';
import 'package:yukbadmin/features/payment/purchase_channel.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/shop/data/shop_offer.dart';
import 'package:yukbadmin/features/shop/pages/shop_paywall.dart';
import 'package:yukbadmin/features/shop/pages/shop_plan_page.dart';
import 'package:yukbadmin/features/shop/pages/subscription_card.dart';
import 'package:yukbadmin/main.dart';
import 'package:yukbadmin/features/moderation/data/moderation.dart';
import 'package:yukbadmin/features/moderation/state/moderation_providers.dart';

final _now = DateTime(2026, 12, 2, 10);

Shop _shop({DateTime? until}) => Shop(
  id: 'toko-uji',
  name: 'Toko Uji Grip',
  address: 'Jl. Uji No. 1, Surabaya',
  district: 'Gubeng',
  whatsapp: '6282199990000',
  hours: 'Setiap hari 09.00–21.00',
  description: '',
  subscribedUntil: until,
);

ShopOffer _offer(ShopPlan plan, {int months = 1, int discount = 0}) =>
    ShopOffer(
      id: 'tawar-${plan.name}-$months-$discount',
      shopId: 'toko-uji',
      plan: plan,
      monthlyPrice: plan.monthlyPrice,
      maxProducts: plan.maxProducts,
      months: months,
      discount: discount,
      total: offerTotal(plan.monthlyPrice, months, discount),
      createdAt: _now,
    );

const _grip = Product(
  id: '',
  shopId: 'toko-uji',
  name: 'Grip Uji Lembut',
  category: GearCategory.grip,
  price: 25000,
  inStock: true,
  description: 'Grip handuk.',
);

void main() {
  group('kerja sama toko', () {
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

    test('harga paket toko mengikuti model bisnis', () {
      expect(ShopPlan.basic.monthlyPrice, 29000);
      expect(ShopPlan.plus.monthlyPrice, 49000);
      expect(ShopPlan.pro.monthlyPrice, 99000);
      expect(
        [
          ShopPlan.basic.maxProducts,
          ShopPlan.plus.maxProducts,
          ShopPlan.pro.maxProducts,
        ],
        [5, 25, 50],
      );
      expect(Pricing.shopMonthly, 49000);
    });

    test('hanya penawaran Plus 1 bulan Rp0 yang masa coba', () {
      ShopOffer paid(ShopPlan plan, int discount, {int months = 1}) => _offer(
        plan,
        months: months,
        discount: discount,
      ).copyWith(status: OfferStatus.lunas, paidAt: _now);
      expect(isTrialOffer(paid(ShopPlan.plus, 49000)), isTrue);
      expect(isTrialOffer(paid(ShopPlan.basic, 29000)), isFalse);
      expect(isTrialOffer(paid(ShopPlan.pro, 99000)), isFalse);
      expect(isTrialOffer(paid(ShopPlan.plus, 147000, months: 3)), isFalse);
      expect(isTrialOffer(paid(ShopPlan.plus, 0)), isFalse);
      expect(isTrialOffer(paid(ShopPlan.khusus, 0)), isFalse);
      expect(isTrialOffer(_offer(ShopPlan.plus, discount: 49000)), isFalse);
    });

    test('penawaran lunas terbaru diambil dari paidAt', () {
      final a = _offer(ShopPlan.basic)
          .copyWith(status: OfferStatus.lunas, paidAt: _now);
      final b = _offer(ShopPlan.pro, months: 3).copyWith(
        status: OfferStatus.lunas,
        paidAt: _now.add(const Duration(days: 2)),
      );
      expect(latestPaidOffer([a, b, _offer(ShopPlan.plus)]), same(b));
      expect(latestPaidOffer([_offer(ShopPlan.plus)]), isNull);
    });

    group('pengingat paket', () {
      final now = DateTime(2026, 12, 10);

      test('muncul di sisa 7 hari dan setelah habis', () {
        bool at(int days) => planEndingSoon(now.add(Duration(days: days)), now);
        expect(at(8), isFalse);
        expect(at(7), isTrue);
        expect(at(-3), isTrue);
        expect(planEndingSoon(null, now), isFalse);
      });

      test('paket biasa bisa diperpanjang sendiri, harga khusus tidak', () {
        ShopOffer paid(ShopPlan plan) =>
            _offer(plan).copyWith(status: OfferStatus.lunas, paidAt: now);
        expect(renewablePlan([paid(ShopPlan.pro)]), ShopPlan.pro);
        expect(renewablePlan([paid(ShopPlan.khusus)]), isNull);
        expect(renewablePlan([_offer(ShopPlan.pro)]), isNull);
      });

      test('pengingat yang ditutup muncul lagi di masa coba berikutnya', () {
        final store = MemoryLocalStore();
        ProviderContainer open() {
          final c = ProviderContainer(
            overrides: [localStoreProvider.overrideWithValue(store)],
          );
          addTearDown(c.dispose);
          return c;
        }

        final first = DateTime(2027, 1, 2, 10);
        final c = open();
        expect(c.read(trialReminderDismissedProvider(first)), isFalse);
        c.read(trialReminderDismissedProvider(first).notifier).dismiss();
        expect(c.read(trialReminderDismissedProvider(first)), isTrue);
        final again = open();
        expect(again.read(trialReminderDismissedProvider(first)), isTrue);
        expect(
          again.read(trialReminderDismissedProvider(DateTime(2027, 2, 2, 10))),
          isFalse,
        );
      });
    });

    test('aktif hanya kalau berlangganan dan tidak diturunkan', () {
      expect(_shop().isListed(_now), isFalse);
      expect(
        _shop(until: _now.add(const Duration(days: 1)))
            .copyWith(status: ShopStatus.ditawari)
            .isListed(_now),
        isFalse,
      );
      expect(
        _shop(until: _now.add(const Duration(days: 1))).isListed(_now),
        isTrue,
      );
      expect(
        _shop(until: _now.subtract(const Duration(days: 1))).isListed(_now),
        isFalse,
      );
      expect(
        _shop(until: _now.add(const Duration(days: 1)))
            .copyWith(hidden: true)
            .isListed(_now),
        isFalse,
      );
    });

    test('pengajuan: produk belum tampil sampai penawaran dibayar', () async {
      final c = make();
      final shop = c.read(ownShopProvider.notifier);
      await shop.register(_shop());
      expect(c.read(ownShopProvider).shop!.status, ShopStatus.menungguTinjauan);
      final ids = [for (var i = 0; i < 7; i++) shop.saveProduct(_grip).id];
      expect(
        (await c.read(productsProvider.future)).map((x) => x.id),
        isNot(contains(ids.first)),
      );
      // Admin tetap melihatnya, dan pemilik bisa membuka pratinjau tokonya.
      expect(
        (await c.read(allShopsProvider.future)).map((s) => s.id),
        contains('toko-uji'),
      );
      expect(c.read(shopByIdProvider('toko-uji')).value, isNotNull);

      final offer = _offer(ShopPlan.basic, months: 3, discount: 29000);
      shop.localSendOffer(offer, _now);
      expect(c.read(ownShopProvider).shop!.status, ShopStatus.ditawari);
      expect(c.read(ownShopProvider).openOffer?.total, 29000 * 2);

      shop.activateOffer(offer, _now);
      final active = c.read(ownShopProvider).shop!;
      expect(active.status, ShopStatus.aktif);
      expect(active.maxProducts, 5);
      expect(active.subscribedUntil, DateTime(2027, 3, 2, 10));
      expect(c.read(ownShopProvider).offers.single.status, OfferStatus.lunas);
      // Hanya 5 produk terlama yang tampil; semuanya tetap tersimpan.
      final shown = [
        for (final p in await c.read(productsProvider.future))
          if (p.shopId == 'toko-uji') p.id,
      ];
      expect(shown, ids.take(5));
      expect(c.read(ownShopProvider).products, hasLength(7));

      // Mengubah profil tidak mengubah status dan batas produk.
      shop.updateShop(_shop().copyWith(name: 'Toko Uji Baru'));
      expect(c.read(ownShopProvider).shop!.status, ShopStatus.aktif);
      expect(c.read(ownShopProvider).shop!.maxProducts, 5);
    });

    test('tolak penawaran, ditolak admin, lalu ajukan ulang', () async {
      final c = make();
      final shop = c.read(ownShopProvider.notifier);
      await shop.register(_shop());
      final offer = _offer(ShopPlan.plus);
      shop.localSendOffer(offer, _now);
      await shop.declineOffer(offer);
      expect(c.read(ownShopProvider).shop!.status, ShopStatus.menungguTinjauan);
      expect(c.read(ownShopProvider).openOffer, isNull);

      shop.localReject('Alamat kurang lengkap');
      expect(c.read(ownShopProvider).shop!.status, ShopStatus.ditolak);
      expect(c.read(ownShopProvider).shop!.reviewNote, 'Alamat kurang lengkap');
      await shop.resubmit();
      expect(c.read(ownShopProvider).shop!.status, ShopStatus.menungguTinjauan);
      expect(c.read(ownShopProvider).shop!.reviewNote, isNull);
    });

    test('penawaran gratis langsung mengaktifkan toko', () async {
      final c = make();
      final shop = c.read(ownShopProvider.notifier);
      await shop.register(_shop());
      shop.localSendOffer(_offer(ShopPlan.basic, discount: 49000), _now);
      expect(c.read(ownShopProvider).shop!.isListed(_now), isTrue);
    });

    test('penawaran lewat 7 hari tidak bisa dibayar', () {
      final o = _offer(ShopPlan.pro);
      expect(o.isPayable(_now), isTrue);
      expect(o.isPayable(_now.add(const Duration(days: 8))), isFalse);
      expect(offerTotal(149000, 6, 100000), 149000 * 6 - 100000);
    });

    test(
      'toko contoh aktif; diturunkan admin menyembunyikan produknya',
      () async {
        final c = make();
        final shops = await c.read(shopsProvider.future);
        expect(shops, isNotEmpty);
        final target = shops.first;
        await c.read(hiddenShopsProvider.notifier).setHidden(target.id, true);
        expect(
          (await c.read(productsProvider.future))
              .where((p) => p.shopId == target.id),
          isEmpty,
        );
        expect(c.read(shopByIdProvider(target.id)).value, isNull);
        await c.read(hiddenShopsProvider.notifier).setHidden(target.id, false);
        expect(
          (await c.read(productsProvider.future))
              .where((p) => p.shopId == target.id),
          isNotEmpty,
        );
      },
    );
  });

  group('kerja sama toko di layar', () {
    Future<ProviderContainer> start(
      WidgetTester tester, {
      bool admin = false,
      bool appStoreRelease = false,
      DateTime? now,
      LocalStore? store,
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nowProvider.overrideWithValue(() => now ?? _now),
            appStoreReleaseProvider.overrideWithValue(appStoreRelease),
            if (store != null) localStoreProvider.overrideWithValue(store),
            if (admin)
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

    testWidgets('mode di Akun toko dipilih lewat dropdown di layar kecil', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      c
          .read(manageProvider.notifier)
          .registerPb((await const SeedPbRepository().fetchAll()).first);
      await c.read(ownShopProvider.notifier).register(_shop());
      c.read(routerProvider).go('/toko-saya/akun');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.bySemanticsLabel('Ganti mode, sekarang Toko'));
      await tester.pumpAndSettle();
      for (final title in ['Pemain', 'Pengurus PB', 'Toko']) {
        expect(
          find.descendant(
            of: find.byType(MenuItemButton),
            matching: find.text(title),
          ),
          findsOneWidget,
        );
      }
      expect(find.text('Admin'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(
        find.descendant(
          of: find.byType(MenuItemButton),
          matching: find.text('Pemain'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        c.read(routerProvider).routeInformationProvider.value.uri.path,
        '/akun',
      );
    });

    testWidgets('pindah mode dari mana pun tetap di tab Akun', (tester) async {
      final c = await start(tester, admin: true, size: const Size(390, 844));
      c
          .read(manageProvider.notifier)
          .registerPb((await const SeedPbRepository().fetchAll()).first);
      await c.read(ownShopProvider.notifier).register(_shop());
      const pages = {
        'Pemain': '/akun',
        'Pengurus PB': '/kelola/akun',
        'Toko': '/toko-saya/akun',
        'Admin': '/admin/akun',
      };
      for (final from in pages.keys) {
        for (final to in pages.keys.where((m) => m != from)) {
          c.read(routerProvider).go(pages[from]!);
          await tester.pumpAndSettle();
          await tester.tap(find.bySemanticsLabel('Ganti mode, sekarang $from'));
          await tester.pumpAndSettle();
          await tester.tap(
            find.descendant(
              of: find.byType(MenuItemButton),
              matching: find.text(to),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            c.read(routerProvider).state.uri.path,
            pages[to],
            reason: '$from ke $to',
          );
          expect(
            find.bySemanticsLabel('Ganti mode, sekarang $to'),
            findsOneWidget,
          );
        }
      }
    });

    testWidgets('tombol mode di panel biru malam tidak berlatar putih', (
      tester,
    ) async {
      final c = await start(tester, size: const Size(390, 844));
      c
          .read(manageProvider.notifier)
          .registerPb((await const SeedPbRepository().fetchAll()).first);
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      // Ditulis langsung di kepala biru malam, tanpa kotak berlatar putih.
      final mode = find.bySemanticsLabel('Ganti mode, sekarang Pemain');
      expect(mode, findsOneWidget);
      for (final box in tester.widgetList<Material>(
        find.descendant(of: mode, matching: find.byType(Material)),
      )) {
        expect(box.color, isNot(YbColors.surface));
      }
      final word = tester.widget<Text>(
        find.descendant(of: mode, matching: find.byType(Text)).first,
      );
      final color = word.style?.color ?? word.textSpan?.style?.color;
      expect(color, isNotNull);
      expect(color!.computeLuminance(), greaterThan(0.5));
    });

    testWidgets('admin melihat mode Admin di dropdown', (tester) async {
      final c = await start(tester, admin: true, size: const Size(320, 640));
      c
          .read(manageProvider.notifier)
          .registerPb((await const SeedPbRepository().fetchAll()).first);
      await c.read(ownShopProvider.notifier).register(_shop());
      c.read(routerProvider).go('/toko-saya/akun');
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Ganti mode, sekarang Toko'));
      await tester.pumpAndSettle();
      for (final title in ['Pemain', 'Pengurus PB', 'Toko', 'Admin']) {
        expect(
          find.descendant(
            of: find.byType(MenuItemButton),
            matching: find.text(title),
          ),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('toko melihat penawaran, membayar, lalu produknya tampil', (
      tester,
    ) async {
      final c = await start(tester);
      await c.read(ownShopProvider.notifier).register(_shop());
      c.read(ownShopProvider.notifier).saveProduct(_grip);
      c.read(routerProvider).go('/toko-saya/paket');
      await tester.pumpAndSettle();
      expect(find.text('Pengajuan sedang ditinjau'), findsOneWidget);
      expect(find.textContaining('Bayar'), findsNothing);

      c
          .read(ownShopProvider.notifier)
          .localSendOffer(_offer(ShopPlan.plus, months: 3), _now);
      await tester.pumpAndSettle();
      expect(find.text('Penawaran kerja sama'), findsOneWidget);
      expect(find.text('Plus'), findsOneWidget);
      expect(find.textContaining('Mode demo'), findsOneWidget);
      await tester.ensureVisible(find.text('Bayar Rp147.000'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bayar Rp147.000'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Paket Plus sampai'), findsOneWidget);
      expect(find.textContaining('1 dari 25 produk'), findsOneWidget);
      final log = await c.read(paymentLogProvider.future);
      expect(log.first.kind, PaymentKind.penawaranToko);
      expect(log.first.amount, 147000);

      c.read(routerProvider).go('/perlengkapan');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'uji lembut');
      await tester.pumpAndSettle();
      expect(find.text('Grip Uji Lembut'), findsOneWidget);

      // Stok diganti dengan sakelar yang jelas bisa ditekan.
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      final toggle = find.byType(YbSwitch);
      await tester.ensureVisible(toggle.first);
      await tester.pumpAndSettle();
      expect(find.text('Tersedia'), findsWidgets);
      await tester.tap(toggle.first);
      await tester.pumpAndSettle();
      expect(c.read(ownShopProvider).products.single.inStock, isFalse);
      expect(find.text('Habis'), findsOneWidget);
    });

    {
      testWidgets(
        'rilis App Store: iOS penawaran tanpa Bayar, Tolak tetap',
        (tester) async {
          final ios = defaultTargetPlatform == TargetPlatform.iOS;
          final c = await start(tester, appStoreRelease: true);
          await c.read(ownShopProvider.notifier).register(_shop());
          c
              .read(ownShopProvider.notifier)
              .localSendOffer(_offer(ShopPlan.plus, months: 3), _now);
          c.read(routerProvider).go('/toko-saya/paket');
          await tester.pumpAndSettle();
          expect(find.text('Penawaran kerja sama'), findsOneWidget);
          expect(
            find.textContaining('Bayar Rp'),
            ios ? findsNothing : findsOneWidget,
          );
          expect(find.text('Buka lagi halaman bayar'), findsNothing);
          expect(find.text('Tolak penawaran'), findsOneWidget);
          if (ios) {
            expect(find.text('Cek status'), findsOneWidget);
            // Tanpa teks yang mengarahkan ke tempat bayar.
            expect(find.textContaining('Bayar sebelum'), findsNothing);
            await tester.tap(find.text('Cek status'));
            await tester.pumpAndSettle();
            expect(find.textContaining('Midtrans'), findsNothing);
            expect(find.text('Penawaran ini belum lunas.'), findsOneWidget);
          }
        },
        variant: TargetPlatformVariant({
          TargetPlatform.iOS,
          TargetPlatform.android,
        }),
      );
    }

    testWidgets('Akun toko membuka halaman Paket toko', (tester) async {
      final c = await start(tester);
      await c.read(ownShopProvider.notifier).register(_shop());
      c.read(routerProvider).go('/toko-saya/akun');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Paket toko'));
      await tester.pumpAndSettle();
      // Di pita toko dan di baris Paket toko.
      expect(find.text('Pengajuan sedang ditinjau'), findsNWidgets(2));
      // Belum ada yang bisa diaktifkan selama pengajuannya ditinjau.
      expect(find.text('Aktifkan'), findsNothing);
      await tester.tap(find.text('Paket toko'));
      await tester.pumpAndSettle();
      // Belum berlangganan: paywall dulu, baru halaman Paket toko.
      expect(find.byType(ShopPaywallPage), findsOneWidget);
      expect(find.text('Produkmu tampil di depan pemain'), findsOneWidget);
      await tester.tap(find.text('Lihat paket toko'));
      await tester.pumpAndSettle();
      expect(find.byType(ShopPlanPage), findsOneWidget);
      expect(
        find.textContaining('Tim YukBadmin akan menghubungimu lewat WhatsApp'),
        findsOneWidget,
      );
    });

    testWidgets('paywall toko muat di layar kecil', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      await c.read(ownShopProvider.notifier).register(_shop());
      c.read(routerProvider).go('/toko-saya/akun');
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/toko-saya/kenalan');
      await tester.pumpAndSettle();
      expect(find.text('Produkmu tampil di depan pemain'), findsOneWidget);
      expect(find.text('Lihat paket toko'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('masa coba Plus tampil di halaman Paket dan Akun', (
      tester,
    ) async {
      final c = await start(tester);
      await c.read(ownShopProvider.notifier).register(_shop());
      c.read(ownShopProvider.notifier).saveProduct(_grip);
      c
          .read(ownShopProvider.notifier)
          .localSendOffer(_offer(ShopPlan.plus, discount: 49000), _now);
      c.read(routerProvider).go('/toko-saya/paket');
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Paket Plus, masa coba sampai'),
        findsOneWidget,
      );
      expect(find.textContaining('1 dari 25 produk tampil'), findsOneWidget);
      c.read(routerProvider).go('/toko-saya/akun');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Paket toko'));
      await tester.pumpAndSettle();
      expect(find.text('Plus · Masa coba'), findsOneWidget);
    });

    testWidgets('tab Produk memuat baris status yang membuka Paket', (
      tester,
    ) async {
      final c = await start(tester);
      await c.read(ownShopProvider.notifier).register(_shop());
      c
          .read(ownShopProvider.notifier)
          .localSendOffer(_offer(ShopPlan.plus), _now);
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      expect(find.byType(ShopSubscriptionCard), findsNothing);
      expect(find.text('Penawaran menunggu dibayar'), findsOneWidget);
      await tester.tap(find.text('Lihat paket'));
      await tester.pumpAndSettle();
      expect(find.byType(ShopPlanPage), findsOneWidget);
      expect(find.text('Penawaran kerja sama'), findsOneWidget);
      expect(find.text('Bayar Rp49.000'), findsOneWidget);
      expect(find.text('Tolak penawaran'), findsOneWidget);
    });

    testWidgets('admin memakai pintasan Masa coba 30 hari', (tester) async {
      final c = await start(tester, admin: true);
      await c.read(ownShopProvider.notifier).register(_shop());
      c.read(routerProvider).go('/admin/toko/toko-uji');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kirim penawaran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Masa coba 30 hari'));
      await tester.pumpAndSettle();
      expect(find.text('Gratis'), findsOneWidget);
      await tester.ensureVisible(find.text('Kirim penawaran').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kirim penawaran').last);
      await tester.pumpAndSettle();
      final own = c.read(ownShopProvider);
      final offer = own.offers.first;
      expect(offer.plan, ShopPlan.plus);
      expect(offer.months, 1);
      expect(offer.discount, 49000);
      expect(offer.total, 0);
      expect(own.shop!.status, ShopStatus.aktif);
    });

    testWidgets('pengingat masa coba di tab Produk bisa ditutup', (
      tester,
    ) async {
      // Masa coba diaktifkan 2 Des sampai 2 Jan; "sekarang" 28 Des.
      final store = MemoryLocalStore();
      final later = DateTime(2026, 12, 28, 10);
      Future<ProviderContainer> open() async {
        final c = await start(tester, now: later, store: store);
        if (c.read(ownShopProvider).shop == null) {
          await c.read(ownShopProvider.notifier).register(_shop());
          c
              .read(ownShopProvider.notifier)
              .localSendOffer(_offer(ShopPlan.plus, discount: 49000), _now);
        }
        c.read(routerProvider).go('/toko-saya/produk');
        await tester.pumpAndSettle();
        return c;
      }

      await open();
      const text = 'Masa coba Plus berakhir 2 Januari 2027';
      expect(find.text(text), findsOneWidget);
      await tester.tap(find.text('Perpanjang'));
      await tester.pumpAndSettle();
      expect(find.byType(ShopPlanPage), findsOneWidget);
      expect(find.text('Perpanjang Plus'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tutup pengingat'));
      await tester.pumpAndSettle();
      expect(find.text(text), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await open();
      expect(find.text(text), findsNothing);
    });

    group('minta ganti paket', () {
      Future<ProviderContainer> activeBasic(
        WidgetTester tester, {
        bool admin = false,
        Size size = const Size(390, 844),
      }) async {
        final c = await start(tester, admin: admin, size: size);
        await c.read(ownShopProvider.notifier).register(_shop());
        c
            .read(ownShopProvider.notifier)
            .localSendOffer(
              _offer(ShopPlan.basic, discount: 29000).copyWith(),
              _now,
            );
        return c;
      }

      Future<void> openSheet(WidgetTester tester) async {
        final ask = find.text('Minta ganti ke Plus');
        for (var i = 0; i < 20 && ask.evaluate().isEmpty; i++) {
          await tester.drag(find.byType(ListView).last, const Offset(0, -300));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(ask);
        await tester.pumpAndSettle();
        await tester.tap(ask);
        await tester.pumpAndSettle();
      }

      testWidgets('toko mengirim lalu membatalkan permintaan', (tester) async {
        final c = await activeBasic(tester);
        c.read(routerProvider).go('/toko-saya/paket');
        await tester.pumpAndSettle();
        await openSheet(tester);

        // Paket yang sedang berlaku tidak bisa dipilih.
        final basic = tester.widget<InkWell>(
          find.descendant(
            of: find.byKey(const Key('paket-basic')),
            matching: find.byType(InkWell),
          ),
        );
        expect(basic.onTap, isNull);
        expect(find.text('Paketmu sekarang'), findsOneWidget);
        // Beda tiap paket dari yang sedang berlaku langsung tertulis.
        expect(
          find.text('+20 produk, tambah Rp20rb per bulan'),
          findsOneWidget,
        );
        expect(
          find.text('+45 produk, tambah Rp70rb per bulan'),
          findsOneWidget,
        );

        // Paket di tombol yang ditekan langsung terpilih, tapi belum terkirim.
        final plus = tester.widget<InkWell>(
          find.descendant(
            of: find.byKey(const Key('paket-plus')),
            matching: find.byType(InkWell),
          ),
        );
        expect(plus.onTap, isNotNull);
        expect(c.read(ownShopProvider).shop!.planRequest, isNull);

        await tester.ensureVisible(find.byKey(const Key('paket-plus')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('paket-plus')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Mau tambah produk.');
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Kirim permintaan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kirim permintaan'));
        await tester.pumpAndSettle();
        final shop = c.read(ownShopProvider).shop!;
        expect(shop.planRequest, ShopPlan.plus);
        expect(shop.planRequestNote, 'Mau tambah produk.');
        expect(shop.planRequestedAt, _now);
        expect(
          find.text(
            'Permintaan ganti ke Plus terkirim. Tim YukBadmin akan '
            'menghubungimu.',
          ),
          findsOneWidget,
        );
        expect(find.text('Minta ganti ke Plus'), findsNothing);

        await tester.ensureVisible(find.text('Batalkan permintaan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Batalkan permintaan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Batalkan permintaan').last);
        await tester.pumpAndSettle();
        expect(c.read(ownShopProvider).shop!.planRequest, isNull);
        expect(find.text('Minta ganti ke Plus'), findsOneWidget);
      });

      testWidgets('admin melihat permintaan lalu mengirim penawaran', (
        tester,
      ) async {
        final c = await activeBasic(tester, admin: true);
        await c
            .read(ownShopProvider.notifier)
            .requestPlanChange(ShopPlan.pro, note: 'Butuh 25 produk.');
        c.read(routerProvider).go('/admin/toko');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Aktif'));
        await tester.pumpAndSettle();
        expect(find.text('Perlu ditindak'), findsOneWidget);
        expect(find.text('Minta ganti ke Pro'), findsOneWidget);
        await tester.tap(find.text('Toko Uji Grip'));
        await tester.pumpAndSettle();
        expect(find.text('Minta ganti ke Pro'), findsOneWidget);
        expect(find.textContaining('Butuh 25 produk.'), findsOneWidget);
        await tester.tap(find.text('Kirim penawaran perpanjangan'));
        await tester.pumpAndSettle();
        final pro = tester.widget<YbChoiceChip>(
          find.ancestor(
            of: find.textContaining('Pro ·'),
            matching: find.byType(YbChoiceChip),
          ),
        );
        expect(pro.selected, isTrue);
        await tester.ensureVisible(find.text('Kirim penawaran').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kirim penawaran').last);
        await tester.pumpAndSettle();
        expect(c.read(ownShopProvider).shop!.planRequest, isNull);
        expect(c.read(ownShopProvider).openOffer!.plan, ShopPlan.pro);
      });

      test('permintaan dikosongkan saat pengajuan ditolak', () async {
        final c = ProviderContainer(
          overrides: [
            localStoreProvider.overrideWithValue(MemoryLocalStore()),
            nowProvider.overrideWithValue(() => _now),
          ],
        );
        addTearDown(c.dispose);
        c.read(sessionProvider.notifier).signInDemo();
        final own = c.read(ownShopProvider.notifier);
        await own.register(_shop());
        await own.requestPlanChange(ShopPlan.plus);
        own.localReject('Alamat belum lengkap.');
        expect(c.read(ownShopProvider).shop!.planRequest, isNull);
      });

      testWidgets('lembar permintaan di layar kecil dan teks besar', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final c = await activeBasic(tester, size: const Size(320, 640));
        c.read(routerProvider).go('/toko-saya/paket');
        await tester.pumpAndSettle();
        await openSheet(tester);
        expect(tester.takeException(), isNull);
      });
    });

    testWidgets('toko yang ditolak melihat alasan lalu mengajukan ulang', (
      tester,
    ) async {
      final c = await start(tester);
      await c.read(ownShopProvider.notifier).register(_shop());
      c.read(ownShopProvider.notifier).localReject('Foto produk buram');
      c.read(routerProvider).go('/toko-saya/paket');
      await tester.pumpAndSettle();
      expect(find.text('Pengajuan belum diterima'), findsOneWidget);
      await tester.tap(find.text('Lihat alasannya'));
      await tester.pumpAndSettle();
      expect(find.text('Belum diterima'), findsOneWidget);
      expect(find.textContaining('Foto produk buram'), findsOneWidget);
      await tester.tap(find.text('Perbaiki dan ajukan lagi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan dan ajukan lagi'));
      await tester.pumpAndSettle();
      expect(c.read(ownShopProvider).shop!.status, ShopStatus.menungguTinjauan);
    });

    testWidgets('admin mengirim penawaran untuk pengajuan toko', (
      tester,
    ) async {
      final c = await start(tester, admin: true);
      await c.read(ownShopProvider.notifier).register(_shop());
      c.read(ownShopProvider.notifier).saveProduct(_grip);
      c.read(routerProvider).go('/admin/toko');
      await tester.pumpAndSettle();
      expect(find.text('Toko Uji Grip'), findsOneWidget);
      await tester.tap(find.text('Toko Uji Grip'));
      await tester.pumpAndSettle();
      expect(find.text('Chat via WhatsApp'), findsOneWidget);
      expect(find.text('Grip Uji Lembut'), findsOneWidget);

      await tester.tap(find.text('Kirim penawaran'));
      await tester.pumpAndSettle();
      // Kesepakatan khusus wajib berisi harga dan batas produk.
      await tester.tap(find.text('Khusus'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Kirim penawaran').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kirim penawaran').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Isi harga per bulan hasil kesepakatan.'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.textContaining('Plus ·'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Plus ·'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('3 bulan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3 bulan'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.widgetWithText(LabeledField, 'Potongan total'),
          matching: find.byType(TextField),
        ),
        '47000',
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp100.000'), findsOneWidget);
      await tester.ensureVisible(find.text('Kirim penawaran').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kirim penawaran').last);
      await tester.pumpAndSettle();

      final own = c.read(ownShopProvider);
      expect(own.shop!.status, ShopStatus.ditawari);
      expect(own.openOffer!.plan, ShopPlan.plus);
      expect(own.openOffer!.total, 100000);
      expect(find.text('Riwayat penawaran'), findsOneWidget);
    });

    testWidgets('admin menolak pengajuan dengan alasan', (tester) async {
      final c = await start(tester, admin: true);
      await c.read(ownShopProvider.notifier).register(_shop());
      c.read(routerProvider).go('/admin/toko/toko-uji');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tolak pengajuan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tolak'));
      await tester.pumpAndSettle();
      expect(
        find.text('Tulis alasannya supaya bisa diperbaiki.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.byType(TextField).last,
        'Alamat kurang lengkap',
      );
      await tester.tap(find.text('Tolak'));
      await tester.pumpAndSettle();
      expect(c.read(ownShopProvider).shop!.status, ShopStatus.ditolak);
      expect(c.read(ownShopProvider).shop!.reviewNote, 'Alamat kurang lengkap');
    });

    testWidgets('admin menonaktifkan toko dengan alasan, lalu mengaktifkan', (
      tester,
    ) async {
      final c = await start(tester, admin: true);
      final target = (await c.read(shopsProvider.future)).first;
      c.read(routerProvider).go('/admin/toko');
      await tester.pumpAndSettle();
      // "Aktif 4" kalau tidak ada yang perlu ditindak.
      await tester.tap(find.textContaining(RegExp(r'^Aktif( \d+)?$')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Aktif sampai'), findsWidgets);
      unawaited(c.read(routerProvider).push('/admin/toko/${target.id}'));
      await tester.pumpAndSettle();

      Future<void> tap(Finder f) async {
        for (var i = 0; i < 20 && f.evaluate().isEmpty; i++) {
          await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -300));
          await tester.pumpAndSettle();
        }
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Nonaktifkan toko'));
      await tap(find.text('Dugaan penipuan'));
      await tap(find.text('Nonaktifkan'));
      expect(c.read(hiddenShopsProvider), contains(target.id));
      await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, 5000));
      await tester.pumpAndSettle();
      expect(find.text('Sedang nonaktif'), findsOneWidget);
      expect(find.text('Dugaan penipuan'), findsOneWidget);

      await tap(find.text('Aktifkan lagi'));
      await tap(find.text('Aktifkan'));
      expect(c.read(hiddenShopsProvider), isNot(contains(target.id)));
    });

    testWidgets('toko nonaktif melihat alasannya dan minta ditinjau', (
      tester,
    ) async {
      final c = await start(tester);
      await c.read(ownShopProvider.notifier).register(_shop());
      c
          .read(ownShopProvider.notifier)
          .localSendOffer(_offer(ShopPlan.basic, discount: 49000), _now);
      await c
          .read(moderationDeskProvider)
          .suspend(
            ModerationTarget.toko,
            'toko-uji',
            SuspendReason.spam,
            'Produknya dobel.',
          );
      c.read(routerProvider).go('/toko-saya/paket');
      await tester.pumpAndSettle();
      expect(find.text('Toko ini dinonaktifkan'), findsOneWidget);
      expect(find.text('Produknya dobel.'), findsOneWidget);
      expect(find.text('Ajukan tinjau ulang'), findsOneWidget);
    });

    testWidgets('perpanjang paket yang sama langsung bayar', (tester) async {
      final c = await start(tester);
      final shop = c.read(ownShopProvider.notifier);
      await shop.register(_shop());
      final offer = _offer(ShopPlan.plus);
      shop
        ..localSendOffer(offer, _now)
        ..activateOffer(offer, _now);
      c.read(routerProvider).go('/toko-saya/paket');
      await tester.pumpAndSettle();
      expect(find.text('Perpanjang Plus'), findsOneWidget);
      await tester.tap(find.text('3 bulan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bayar Rp147.000'));
      await tester.pumpAndSettle();
      expect(
        c.read(ownShopProvider).shop!.subscribedUntil,
        DateTime(2027, 4, 2, 10),
      );
    });

    testWidgets('hapus toko: bisa dibatalkan, akun tetap ada', (tester) async {
      final c = await start(tester);
      await c.read(ownShopProvider.notifier).register(_shop());
      c.read(ownShopProvider.notifier).saveProduct(_grip);
      final name = c.read(ownShopProvider).shop!.name;
      c.read(routerProvider).go('/toko-saya/akun');
      await tester.pumpAndSettle();
      unawaited(c.read(routerProvider).push('/toko-saya/hapus'));
      await tester.pumpAndSettle();
      final button = find.ancestor(
        of: find.text('Hapus toko'),
        matching: find.bySubtype<FilledButton>(),
      );
      final typed = find.byType(TextField);
      for (var i = 0; i < 20 && typed.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(typed);
      await tester.enterText(find.byType(TextField), name);
      await tester.pumpAndSettle();
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        c.read(ownShopProvider).shop!.deleteAt,
        _now.add(const Duration(days: 7)),
      );
      expect(find.text('Toko ini akan dihapus'), findsOneWidget);
      await tester.tap(find.text('Batalkan penghapusan'));
      await tester.pumpAndSettle();
      expect(c.read(ownShopProvider).shop!.deleteAt, isNull);
      expect(c.read(ownShopProvider).products, hasLength(1));
      expect(c.read(sessionProvider), isNotNull);
    });

    testWidgets('layar kecil dan teks besar: kartu langganan dan tab Toko', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, admin: true, size: const Size(320, 640));
      await c.read(ownShopProvider.notifier).register(_shop());
      c
          .read(ownShopProvider.notifier)
          .localSendOffer(
            _offer(ShopPlan.pro, months: 6, discount: 5000),
            _now,
          );
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      c.read(routerProvider).go('/toko-saya/paket');
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      c.read(routerProvider).go('/admin/toko/toko-uji');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Kirim penawaran'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/admin/toko');
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
