import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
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
  group('langganan toko', () {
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

    test('perpanjang 30 hari dari sekarang atau dari akhir langganan', () {
      final c = make();
      final shop = c.read(ownShopProvider.notifier);
      shop.register(_shop());
      shop.extendSubscription(_now);
      expect(
        c.read(ownShopProvider).shop!.subscribedUntil,
        _now.add(subscriptionPeriod),
      );
      // Masih aktif: ditambahkan di akhir langganan.
      shop.extendSubscription(_now);
      expect(
        c.read(ownShopProvider).shop!.subscribedUntil,
        _now.add(subscriptionPeriod * 2),
      );
      // Mengubah profil tidak menghapus langganan.
      shop.updateShop(_shop().copyWith(name: 'Toko Uji Baru'));
      expect(c.read(ownShopProvider).shop!.name, 'Toko Uji Baru');
      expect(
        c.read(ownShopProvider).shop!.subscribedUntil,
        _now.add(subscriptionPeriod * 2),
      );
    });

    test('berakhir: dihitung lagi dari sekarang', () {
      final c = make();
      c
          .read(ownShopProvider.notifier)
          .register(_shop(until: _now.subtract(const Duration(days: 5))));
      c.read(ownShopProvider.notifier).extendSubscription(_now);
      expect(
        c.read(ownShopProvider).shop!.subscribedUntil,
        _now.add(subscriptionPeriod),
      );
    });

    test(
      'produk toko yang belum berlangganan tidak tampil ke pemain',
      () async {
        final c = make();
        c.read(ownShopProvider.notifier).register(_shop());
        final p = c.read(ownShopProvider.notifier).saveProduct(_grip);
        expect(
          (await c.read(productsProvider.future)).map((x) => x.id),
          isNot(contains(p.id)),
        );
        // Admin tetap melihatnya.
        expect(
          (await c.read(allShopsProvider.future)).map((s) => s.id),
          contains('toko-uji'),
        );
        // Pemilik tetap bisa membuka pratinjau tokonya.
        expect(c.read(shopByIdProvider('toko-uji')).value, isNotNull);

        c.read(ownShopProvider.notifier).extendSubscription(_now);
        expect(
          (await c.read(productsProvider.future)).map((x) => x.id),
          contains(p.id),
        );
      },
    );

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

  group('langganan toko di layar', () {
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

    testWidgets('toko berakhir melihat Perpanjang lalu aktif lagi', (
      tester,
    ) async {
      final c = await start(tester);
      c
          .read(ownShopProvider.notifier)
          .register(_shop(until: _now.subtract(const Duration(days: 3))));
      c.read(ownShopProvider.notifier).saveProduct(_grip);
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      expect(find.text('Langganan berakhir'), findsOneWidget);
      expect(find.textContaining('Mode demo'), findsOneWidget);
      // Tanggal langganan tidak ditampilkan ke toko.
      expect(find.textContaining('Des'), findsNothing);

      await tester.tap(find.text('Perpanjang Rp99.000/bulan'));
      await tester.pumpAndSettle();
      expect(find.text('Langganan aktif'), findsOneWidget);
      expect(find.text('Perpanjang Rp99.000/bulan'), findsNothing);

      c.read(routerProvider).go('/perlengkapan');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'uji lembut');
      await tester.pumpAndSettle();
      expect(find.text('Grip Uji Lembut'), findsOneWidget);
    });

    testWidgets('admin menurunkan toko lalu menayangkannya lagi', (
      tester,
    ) async {
      final c = await start(tester, admin: true);
      final target = (await c.read(shopsProvider.future)).first;
      c.read(routerProvider).go('/admin/toko');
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
      c
          .read(ownShopProvider.notifier)
          .register(_shop(until: _now.add(const Duration(days: 10))));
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
      c.read(ownShopProvider.notifier).register(_shop());
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      c.read(routerProvider).go('/admin/toko');
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
