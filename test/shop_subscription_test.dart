import 'package:flutter/cupertino.dart' show CupertinoSwitch;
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
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/payment/payment.dart';
import 'package:yukbadmin/features/payment/payment_log.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/shop/data/shop_offer.dart';
import 'package:yukbadmin/main.dart';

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

      final offer = _offer(ShopPlan.basic, months: 3, discount: 49000);
      shop.localSendOffer(offer, _now);
      expect(c.read(ownShopProvider).shop!.status, ShopStatus.ditawari);
      expect(c.read(ownShopProvider).openOffer?.total, 49000 * 2);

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
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nowProvider.overrideWithValue(() => _now),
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
        '/beranda',
      );
    });

    testWidgets('tombol mode di panel biru malam tidak berlatar putih', (
      tester,
    ) async {
      final c = await start(tester, size: const Size(390, 844));
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      final button = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.byIcon(Icons.arrow_drop_down_rounded),
          matching: find.byType(OutlinedButton),
        ),
      );
      final bg = button.style!.backgroundColor!.resolve({});
      // Teksnya putih (onNight); latar putih membuat teksnya hilang.
      expect(bg, isNot(YbColors.surface));
      expect(bg!.a, lessThan(0.5));
    });

    testWidgets('admin melihat mode Admin di dropdown', (tester) async {
      final c = await start(tester, admin: true, size: const Size(320, 640));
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
      c.read(routerProvider).go('/toko-saya/produk');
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
      await tester.ensureVisible(find.text('Bayar Rp297.000'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bayar Rp297.000'));
      await tester.pumpAndSettle();
      expect(find.text('Kerja sama aktif'), findsOneWidget);
      expect(find.textContaining('1 dari 10 produk'), findsOneWidget);
      final log = await c.read(paymentLogProvider.future);
      expect(log.first.kind, PaymentKind.penawaranToko);
      expect(log.first.amount, 297000);

      c.read(routerProvider).go('/perlengkapan');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'uji lembut');
      await tester.pumpAndSettle();
      expect(find.text('Grip Uji Lembut'), findsOneWidget);

      // Stok diganti dengan sakelar yang jelas bisa ditekan.
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      final toggle = find.byType(CupertinoSwitch);
      await tester.ensureVisible(toggle.first);
      await tester.pumpAndSettle();
      expect(find.text('Tersedia'), findsWidgets);
      await tester.tap(toggle.first);
      await tester.pumpAndSettle();
      expect(c.read(ownShopProvider).products.single.inStock, isFalse);
      expect(find.text('Habis'), findsOneWidget);
    });

    testWidgets('toko yang ditolak melihat alasan lalu mengajukan ulang', (
      tester,
    ) async {
      final c = await start(tester);
      await c.read(ownShopProvider.notifier).register(_shop());
      c.read(ownShopProvider.notifier).localReject('Foto produk buram');
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      expect(find.text('Pengajuan ditolak'), findsOneWidget);
      expect(find.textContaining('Foto produk buram'), findsOneWidget);
      await tester.tap(find.text('Ajukan ulang'));
      await tester.pumpAndSettle();
      expect(find.text('Pengajuan sedang ditinjau'), findsOneWidget);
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

      await tester.tap(find.textContaining('Plus ·'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3 bulan'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Potongan total (Rp, opsional)'),
        '97000',
      );
      await tester.pumpAndSettle();
      expect(find.text('Rp200.000'), findsOneWidget);
      await tester.ensureVisible(find.text('Kirim penawaran').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kirim penawaran').last);
      await tester.pumpAndSettle();

      final own = c.read(ownShopProvider);
      expect(own.shop!.status, ShopStatus.ditawari);
      expect(own.openOffer!.plan, ShopPlan.plus);
      expect(own.openOffer!.total, 200000);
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

    testWidgets('admin menurunkan toko lalu menayangkannya lagi', (
      tester,
    ) async {
      final c = await start(tester, admin: true);
      final target = (await c.read(shopsProvider.future)).first;
      c.read(routerProvider).go('/admin/toko');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aktif'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Aktif sampai'), findsWidgets);

      final row = find.widgetWithText(YbListRow, target.name);
      await tester.tap(
        find.descendant(of: row, matching: find.text('Turunkan')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Turunkan ${target.name}?'), findsOneWidget);
      await tester.tap(find.text('Turunkan').last);
      await tester.pumpAndSettle();
      expect(c.read(hiddenShopsProvider), contains(target.id));
      expect(find.textContaining('Diturunkan'), findsOneWidget);

      await tester.tap(
        find.descendant(of: row, matching: find.text('Tayangkan')),
      );
      await tester.pumpAndSettle();
      expect(c.read(hiddenShopsProvider), isNot(contains(target.id)));
    });

    testWidgets('toko yang diturunkan melihat kartu Bantuan', (tester) async {
      final c = await start(tester);
      await c.read(ownShopProvider.notifier).register(_shop());
      c
          .read(ownShopProvider.notifier)
          .localSendOffer(_offer(ShopPlan.basic, discount: 49000), _now);
      await c.read(hiddenShopsProvider.notifier).setHidden('toko-uji', true);
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      expect(find.text('Toko diturunkan'), findsOneWidget);
      expect(find.text('Buka Bantuan'), findsOneWidget);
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
