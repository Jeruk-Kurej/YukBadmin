import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/platform.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/app/theme_mode.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/data/gear_repository.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/shop/data/shop_offer.dart';
import 'package:yukbadmin/features/shop/pages/shop_pages.dart';
import 'package:yukbadmin/features/shop/pages/shop_paywall.dart';
import 'package:yukbadmin/features/shop/pages/shop_stats_page.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

final _now = DateTime(2026, 12, 2, 10);

/// Kedua gaya app.
final _both = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.android,
});

const _shop = Shop(
  id: 'toko-uji',
  name: 'Toko Uji Grip',
  address: 'Jl. Uji No. 1, Surabaya',
  district: 'Gubeng',
  whatsapp: '6282199990000',
  hours: 'Setiap hari 09.00–21.00',
  description: '',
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

/// Server tiruan yang bisa dibuat gagal, lalu pulih.
class _FlakyGear implements GearRepository {
  _FlakyGear({this.shopError, this.productError});

  Object? shopError;
  Object? productError;

  final _seed = SeedGearRepository(now: () => _now);

  @override
  Future<List<Shop>> fetchShops() async =>
      shopError == null ? _seed.fetchShops() : throw shopError!;

  @override
  Future<List<Product>> fetchProducts() async =>
      productError == null ? _seed.fetchProducts() : throw productError!;
}

/// Toko sendiri yang belum termuat dari server.
class _NoShop extends OwnShopNotifier {
  _NoShop(this.loading);

  final bool loading;
  int reloads = 0;

  @override
  OwnShopState build() => OwnShopState(loading: loading);

  @override
  Future<void> reloadFromServer() async => reloads++;
}

class _Picker implements PhotoPicker {
  const _Picker();

  @override
  Future<String?> pick(PhotoSource source) async => '/tmp/foto-uji.jpg';
}

void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    bool withShop = true,
    GearRepository? gear,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nowProvider.overrideWithValue(() => _now),
          geocodingProvider.overrideWithValue(const FakeGeocoding()),
          photoPickerProvider.overrideWithValue(const _Picker()),
          if (gear != null) gearRepositoryProvider.overrideWithValue(gear),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    if (withShop) {
      await c.read(ownShopProvider.notifier).register(_shop);
      c.read(ownShopProvider.notifier).saveProduct(_grip);
    }
    await tester.pumpAndSettle();
    return c;
  }

  String location(ProviderContainer c) => c
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .last
      .matchedLocation;

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
    of: find.widgetWithText(LabeledField, label),
    matching: find.byType(TextFormField),
  );

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.ensureVisible(field(label));
    await tester.pumpAndSettle();
    await tester.enterText(field(label), text);
    await tester.pumpAndSettle();
  }

  /// Tombol kembali HP (Android) atau gestur kembali.
  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  const question = 'Buang perubahan?';

  group('isian tidak hilang diam-diam', () {
    Future<ProviderContainer> openProduct(WidgetTester tester) async {
      final c = await start(tester);
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      final id = c.read(ownShopProvider).products.single.id;
      c.read(routerProvider).push('/toko-saya/produk/$id');
      await tester.pumpAndSettle();
      expect(find.text('Simpan produk'), findsOneWidget);
      return c;
    }

    testWidgets('produk yang tidak diubah langsung tertutup', (tester) async {
      await openProduct(tester);
      // Menekan pilihan yang sudah aktif bukan perubahan.
      await tapVisible(tester, find.widgetWithText(YbChoiceChip, 'Tersedia'));
      await tapVisible(tester, find.byTooltip('Kembali').first);
      expect(find.text(question), findsNothing);
      expect(find.text('Simpan produk'), findsNothing);
    }, variant: _both);

    testWidgets('produk yang diubah bertanya dulu, isiannya bisa dilanjutkan', (
      tester,
    ) async {
      final c = await openProduct(tester);
      await type(tester, 'Nama produk', 'Grip Baru');
      await systemBack(tester);
      expect(find.text(question), findsOneWidget);
      await tester.tap(find.text('Lanjut mengedit'));
      await tester.pumpAndSettle();
      expect(find.text('Grip Baru'), findsOneWidget);

      await tapVisible(tester, find.byTooltip('Kembali').first);
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(find.text('Simpan produk'), findsNothing);
      expect(c.read(ownShopProvider).products.single.name, 'Grip Uji Lembut');
    }, variant: _both);

    testWidgets('mengganti pilihan produk juga dihitung perubahan', (
      tester,
    ) async {
      await openProduct(tester);
      await tapVisible(tester, find.widgetWithText(YbChoiceChip, 'Habis'));
      await systemBack(tester);
      expect(find.text(question), findsOneWidget);
    });

    testWidgets('menambah foto produk juga dihitung perubahan', (tester) async {
      await openProduct(tester);
      await tapVisible(tester, find.byTooltip('Tambah foto'));
      await tester.tap(find.text('Pilih dari galeri'));
      await tester.pumpAndSettle();
      await systemBack(tester);
      expect(find.text(question), findsOneWidget);
    });

    testWidgets('menyimpan produk tidak bertanya', (tester) async {
      final c = await openProduct(tester);
      await type(tester, 'Nama produk', 'Grip Baru');
      await tester.tap(find.text('Simpan produk'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      expect(c.read(ownShopProvider).products.single.name, 'Grip Baru');
      expect(find.text('Simpan produk'), findsNothing);
    });

    testWidgets('profil toko: bertanya sebelum disimpan, tidak sesudahnya', (
      tester,
    ) async {
      final c = await start(tester);
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/toko-saya/profil');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        field('Deskripsi toko'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await type(tester, 'Deskripsi toko', 'Bisa pasang senar.');
      await systemBack(tester);
      expect(find.text(question), findsOneWidget);
      await tester.tap(find.text('Lanjut mengedit'));
      await tester.pumpAndSettle();

      await tapVisible(tester, find.text('Simpan profil'));
      expect(c.read(ownShopProvider).shop!.description, 'Bisa pasang senar.');
      await systemBack(tester);
      expect(find.text(question), findsNothing);
      expect(location(c), '/toko-saya/produk');
    });

    testWidgets('profil toko: logo baru dihitung perubahan', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/toko-saya/profil');
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byTooltip('Ubah logo toko'));
      await tester.tap(find.text('Pilih dari galeri'));
      await tester.pumpAndSettle();
      await systemBack(tester);
      expect(find.text(question), findsOneWidget);
    });

    testWidgets('daftar toko: hanya bertanya setelah diisi', (tester) async {
      final c = await start(tester, withShop: false);
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/daftar-toko');
      await tester.pumpAndSettle();
      await systemBack(tester);
      expect(find.text(question), findsNothing);
      expect(location(c), '/akun');

      c.read(routerProvider).push('/daftar-toko');
      await tester.pumpAndSettle();
      // Hanya mengubah hari buka, tanpa mengetik apa pun.
      await tapVisible(tester, find.text('Min'));
      await systemBack(tester);
      expect(find.text(question), findsOneWidget);
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(location(c), '/akun');
    }, variant: _both);

    testWidgets('lembar ganti paket: pilihan tidak hilang saat ditutup', (
      tester,
    ) async {
      // Layar tinggi supaya masih ada tempat di luar lembar untuk ditekan.
      final c = await start(tester, size: const Size(390, 1000));
      c.read(routerProvider).go('/toko-saya/paket');
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Minta ganti paket'));
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      expect(find.text(question), findsNothing);
      expect(find.text('Kirim permintaan'), findsNothing);

      await tapVisible(tester, find.text('Minta ganti paket'));
      await tapVisible(tester, find.byKey(const Key('paket-plus')));
      // Menekan di luar lembar.
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
      expect(find.text(question), findsOneWidget);
      await tester.tap(find.text('Lanjut mengedit'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Kirim permintaan'));
      expect(find.text(question), findsNothing);
      expect(c.read(ownShopProvider).shop!.planRequest, ShopPlan.plus);
    }, variant: _both);
  });

  group('kontrol sesuai platform', () {
    testWidgets('menu produk menempel di tombolnya, sakelar stok sesuai HP', (
      tester,
    ) async {
      final c = await start(tester);
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      expect(
        find.byType(CupertinoSwitch),
        ybIos ? findsOneWidget : findsNothing,
      );
      expect(find.byType(Switch), ybIos ? findsNothing : findsOneWidget);
      await tapVisible(tester, find.byType(YbSwitch));
      expect(c.read(ownShopProvider).products.single.inStock, isFalse);

      final more = find.byTooltip('Ubah atau hapus Grip Uji Lembut');
      await tapVisible(tester, more);
      expect(find.byType(PopupMenuItem<bool>), findsNothing);
      // Tepi kanannya lurus dengan tombolnya, tidak menempel di tepi layar.
      expect(
        tester
            .getRect(find.widgetWithText(MenuItemButton, 'Ubah produk'))
            .right,
        tester
            .getRect(find.ancestor(of: more, matching: find.byType(IconButton)))
            .right,
      );
      expect(
        find.widgetWithText(MenuItemButton, 'Ubah produk'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(MenuItemButton, 'Hapus produk'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus Grip Uji Lembut?'), findsOneWidget);
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();
      expect(c.read(ownShopProvider).products, isEmpty);
    }, variant: _both);

    testWidgets('batalkan permintaan paket: kedua tombolnya jelas', (
      tester,
    ) async {
      final c = await start(tester);
      await c.read(ownShopProvider.notifier).requestPlanChange(ShopPlan.pro);
      c.read(routerProvider).go('/toko-saya/paket');
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Batalkan permintaan'));
      expect(find.text('Batal'), findsNothing);
      expect(find.text('Batalkan'), findsNothing);
      await tester.tap(find.text('Tetap minta'));
      await tester.pumpAndSettle();
      expect(c.read(ownShopProvider).shop!.planRequest, ShopPlan.pro);

      await tapVisible(tester, find.text('Batalkan permintaan'));
      await tester.tap(find.text('Batalkan permintaan').last);
      await tester.pumpAndSettle();
      expect(c.read(ownShopProvider).shop!.planRequest, isNull);
    }, variant: _both);

    testWidgets('jam buka per hari: sakelar dan tombol jam', (tester) async {
      final handle = tester.ensureSemantics();
      final c = await start(tester);
      c.read(routerProvider).push('/toko-saya/profil');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Sen'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      // Tombol hari bisa ditekan lewat pembaca layar.
      final day = find.bySemanticsLabel('Senin');
      expect(
        tester
            .getSemantics(day)
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      expect(tester.getSize(day).height, greaterThanOrEqualTo(ybMinTap));

      await tapVisible(tester, find.text('Atur jam berbeda per hari'));
      final time = find.byKey(const ValueKey('buka-Senin'));
      await tester.ensureVisible(time);
      await tester.pumpAndSettle();
      expect(tester.getSize(time).height, greaterThanOrEqualTo(ybMinTap));
      expect(
        tester
            .getSemantics(find.bySemanticsLabel(RegExp('^Jam buka Senin')))
            .getSemanticsData()
            .hasAction(SemanticsAction.tap),
        isTrue,
      );
      expect(find.byType(YbSwitch), findsNWidgets(7));
      expect(tester.takeException(), isNull);
      handle.dispose();
    }, variant: _both);

    testWidgets('kolom cari produk punya garis tepi', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      final search = tester.widget<TextField>(find.byType(TextField).first);
      expect(
        search.decoration!.enabledBorder!.borderSide.color,
        YbColors.control,
      );
    });

    testWidgets('paywall toko diam saat animasi dikurangi', (tester) async {
      for (final reduce in [true, false]) {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(disableAnimations: reduce),
                  child: const ShopPaywallPage(),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final bubble = tester.widget<AnimatedScale>(
          find.ancestor(
            of: find.text('Halo, raketnya masih ada?'),
            matching: find.byType(AnimatedScale),
          ),
        );
        expect(
          bubble.duration,
          reduce ? Duration.zero : greaterThan(Duration.zero),
        );
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('gagal memuat bukan berarti dihapus', () {
    for (final (route, title) in [
      ('/produk/p-falcon-80', 'Produk'),
      ('/toko/t-gesit', 'Toko'),
    ]) {
      testWidgets('$title: galat dengan Coba lagi yang memuat ulang', (
        tester,
      ) async {
        final gear = _FlakyGear(
          shopError: StateError('putus'),
          productError: StateError('putus'),
        );
        final c = await start(tester, withShop: false, gear: gear);
        final id = title == 'Produk'
            ? (await gear._seed.fetchProducts()).first.id
            : (await gear._seed.fetchShops()).first.id;
        c
            .read(routerProvider)
            .push(title == 'Produk' ? '/produk/$id' : '/toko/$id');
        await tester.pumpAndSettle();
        expect(find.text('$title gagal dimuat'), findsOneWidget);
        expect(find.textContaining('dihapus'), findsNothing);
        expect(find.byTooltip('Kembali'), findsOneWidget);

        gear
          ..shopError = null
          ..productError = null;
        await tester.tap(find.text('Coba lagi'));
        await tester.pumpAndSettle();
        expect(find.text('$title gagal dimuat'), findsNothing);
        expect(find.text('$title tidak ditemukan'), findsNothing);
        expect(find.textContaining('WhatsApp'), findsWidgets);
      }, variant: _both);

      testWidgets('$title: yang memang tidak ada tetap diberi tahu', (
        tester,
      ) async {
        final c = await start(tester, withShop: false);
        c.read(routerProvider).push('${route.split('-').first}-tidak-ada');
        await tester.pumpAndSettle();
        expect(find.text('$title tidak ditemukan'), findsOneWidget);
      });
    }

    testWidgets('galat yang masih dicoba ulang otomatis tetap diberi tahu', (
      tester,
    ) async {
      final gear = _FlakyGear(productError: Exception('putus'));
      final c = await start(tester, withShop: false, gear: gear);
      c.read(routerProvider).push('/produk/p-falcon-80');
      await tester.pumpAndSettle();
      expect(find.text('Produk gagal dimuat'), findsOneWidget);
    });

    testWidgets('detail toko: produk gagal dimuat, bukan "Belum ada produk"', (
      tester,
    ) async {
      final gear = _FlakyGear(productError: StateError('putus'));
      final c = await start(tester, withShop: false, gear: gear);
      final shop = (await gear.fetchShops()).first;
      c.read(routerProvider).push('/toko/${shop.id}');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Coba lagi'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Produk gagal dimuat'), findsOneWidget);
      expect(find.text('Belum ada produk'), findsNothing);
      gear.productError = null;
      await tapVisible(tester, find.text('Coba lagi'));
      expect(find.text('Produk gagal dimuat'), findsNothing);
    });

    testWidgets('Perlengkapan: Coba lagi memuat ulang toko yang gagal', (
      tester,
    ) async {
      final gear = _FlakyGear(shopError: StateError('putus'));
      final c = await start(tester, withShop: false, gear: gear);
      c.read(routerProvider).go('/perlengkapan');
      await tester.pumpAndSettle();
      expect(find.text('Produk gagal dimuat'), findsOneWidget);
      gear.shopError = null;
      await tapVisible(tester, find.text('Coba lagi'));
      expect(find.text('Produk gagal dimuat'), findsNothing);
      expect(find.text('Raket Falcon 80'), findsOneWidget);
    });

    testWidgets('hasil saran: gagal memuat bukan "belum ada raket"', (
      tester,
    ) async {
      final gear = _FlakyGear(productError: StateError('putus'));
      final c = await start(tester, withShop: false, gear: gear);
      c.read(routerProvider).push('/saran');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lihat saran'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada raket di toko partner'), findsNothing);
      expect(find.text('Produk gagal dimuat'), findsOneWidget);
      gear.productError = null;
      await tapVisible(tester, find.text('Coba lagi'));
      expect(find.text('Paling cocok'), findsOneWidget);
    });
  });

  testWidgets('data toko belum termuat bukan berarti belum ada produk', (
    tester,
  ) async {
    for (final loading in [true, false]) {
      for (final page in const [
        ShopProductsPage(),
        ShopProfilePage(),
        ProductFormPage(),
        ProductFormPage(productId: 'p-1'),
        ShopStatsPage(),
      ]) {
        final own = _NoShop(loading);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [ownShopProvider.overrideWith(() => own)],
            child: MaterialApp(home: Scaffold(body: page)),
          ),
        );
        await tester.pump();
        final reason = '$page, memuat: $loading';
        expect(find.text('Belum ada produk'), findsNothing, reason: reason);
        expect(
          find.byType(YbLoading),
          loading ? findsOneWidget : findsNothing,
          reason: reason,
        );
        expect(
          find.text('Data toko belum termuat'),
          loading ? findsNothing : findsOneWidget,
          reason: reason,
        );
        if (!loading) {
          await tester.tap(find.text('Coba lagi'));
          expect(own.reloads, 1, reason: reason);
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('detail toko: tombol kembali tetap ada setelah digulir', (
    tester,
  ) async {
    final c = await start(tester, withShop: false);
    c.read(routerProvider).go('/perlengkapan');
    await tester.pumpAndSettle();
    final shop = (await c.read(shopsProvider.future)).first;
    c.read(routerProvider).push('/toko/${shop.id}');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Kembali').hitTestable(), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    final back = find.byTooltip('Kembali').hitTestable();
    expect(back, findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('Tanya stok via WhatsApp'), findsNothing);
  }, variant: _both);

  testWidgets('jawaban di Saran perlengkapan tidak hilang diam-diam', (
    tester,
  ) async {
    final c = await start(tester);
    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    String where() => c.read(routerProvider).state.matchedLocation;
    c.read(routerProvider).push('/saran');
    await tester.pumpAndSettle();
    await back();
    expect(where(), isNot('/saran'));

    c.read(routerProvider).push('/saran');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sepatu'));
    await tester.pumpAndSettle();
    await back();
    expect(find.text('Buang perubahan?'), findsOneWidget);
    await tester.tap(find.text('Lanjut mengedit'));
    await tester.pumpAndSettle();
    expect(where(), '/saran');

    // Setelah sarannya dilihat, jawaban boleh ditinggal.
    await tester.tap(find.text('Raket'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lihat saran'));
    await tester.pumpAndSettle();
    await back();
    expect(where(), '/saran');
    await back();
    expect(find.text('Buang perubahan?'), findsNothing);
    expect(where(), isNot('/saran'));
  }, variant: _both);

  testWidgets('pilihan di Saran perlengkapan bisa ditekan pembaca layar', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final c = await start(tester, withShop: false);
    c.read(routerProvider).push('/saran');
    await tester.pumpAndSettle();
    final level = find.bySemanticsLabel(RegExp('^Baru mulai, '));
    await tester.scrollUntilVisible(
      level,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester
          .getSemantics(level)
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    handle.dispose();
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    final c = await start(tester, size: const Size(320, 640), textScale: 1.3);
    c.read(routerProvider).go('/toko-saya/produk');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byTooltip('Ubah atau hapus Grip Uji Lembut'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tapVisible(tester, find.byTooltip('Ubah atau hapus Grip Uji Lembut'));
    final menu = tester.getRect(
      find.widgetWithText(MenuItemButton, 'Hapus produk'),
    );
    expect(menu.left, greaterThanOrEqualTo(8));
    expect(menu.right, lessThanOrEqualTo(312));
    expect(tester.takeException(), isNull);
    await tester.tapAt(const Offset(10, 300));
    await tester.pumpAndSettle();

    c.read(routerProvider).push('/toko-saya/profil');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Atur jam berbeda per hari'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tapVisible(tester, find.text('Atur jam berbeda per hari'));
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    c.read(routerProvider).go('/toko-saya/paket');
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Minta ganti paket'));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Tutup'));
    await tester.pumpAndSettle();

    final shop = (await c.read(shopsProvider.future)).first;
    c.read(routerProvider).push('/toko/${shop.id}');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }, variant: _both);

  testWidgets('kontras teks dan area sentuh, terang dan gelap', (tester) async {
    final handle = tester.ensureSemantics();
    addTearDown(() => YbColors.use(Brightness.light));
    final c = await start(tester);
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      c.read(themeModeProvider.notifier).set(mode);
      await tester.pumpAndSettle();
      for (final route in [
        '/toko-saya/produk',
        '/toko-saya/paket',
        '/toko-saya/profil',
        '/perlengkapan',
        '/saran',
      ]) {
        c.read(routerProvider).go(route);
        await tester.pumpAndSettle();
        await expectLater(
          tester,
          meetsGuideline(textContrastGuideline),
          reason: '$route ${mode.name}',
        );
      }
    }
    handle.dispose();
  }, variant: _both);
}
