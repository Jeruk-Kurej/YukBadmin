import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/data/photo_upload.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/gear/data/gear_codec.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/data/gear_repository.dart';
import 'package:yukbadmin/features/gear/data/supabase_gear_repository.dart';
import 'package:yukbadmin/features/gear/pages/gear_feed_page.dart';
import 'package:yukbadmin/features/gear/pages/product_detail_page.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/location/data/player_location.dart';
import 'package:yukbadmin/features/location/state/location_providers.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/shop/data/shop_backend.dart';
import 'package:yukbadmin/features/shop/data/shop_offer.dart';
import 'package:yukbadmin/features/shop/pages/shop_form.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

/// Jarak dan urutan toko: yang stoknya ada dulu, lalu yang terdekat.
const _malang = PlayerLocation(
  latitude: -7.9666,
  longitude: 112.6326,
  name: 'Alun-alun Malang',
  area: 'Klojen, Malang',
);

Shop _shop(
  String id,
  String name,
  String district, [
  double? latitude,
  double? longitude,
]) => Shop(
  id: id,
  name: name,
  address: 'Jl. Uji No. 1, $district',
  district: district,
  whatsapp: '6281234567890',
  hours: 'Setiap hari 09.00–21.00',
  description: '',
  subscribedUntil: DateTime(2999),
  latitude: latitude,
  longitude: longitude,
);

final _near = _shop('t-1', 'Toko Klojen', 'Klojen, Malang', -7.97, 112.63);
final _mid = _shop('t-2', 'Toko Arjuno', 'Singosari, Malang', -7.89, 112.665);
final _far = _shop('t-3', 'Toko Rungkut', 'Rungkut, Surabaya', -7.29, 112.78);

/// Toko lama yang belum punya titik di peta.
final _old = _shop('t-4', 'Toko Lama', 'Gubeng');

Product _product(
  String name,
  Shop shop, {
  bool inStock = true,
  GearCategory category = GearCategory.grip,
}) => Product(
  id: 'p-$name',
  shopId: shop.id,
  name: name,
  category: category,
  price: 25000,
  inStock: inStock,
  description: '',
);

/// Urutan namanya sengaja kebalikan dari jaraknya.
final _products = [
  _product('Grip A', _far),
  _product('Grip B', _old),
  _product('Grip C', _mid),
  _product('Grip D', _near),
  _product('Grip E', _near, inStock: false),
];

class _Gear implements GearRepository {
  const _Gear(this.shops, this.products);

  final List<Shop> shops;
  final List<Product> products;

  @override
  Future<List<Shop>> fetchShops() async => shops;

  @override
  Future<List<Product>> fetchProducts() async => products;
}

/// Server toko: mencatat profil yang disimpan.
class _Server implements ShopBackend {
  final saved = <Shop>[];

  @override
  Future<String> apply(Shop shop) async => 'toko-baru';

  @override
  Future<void> saveShop(Shop shop) async => saved.add(shop);

  @override
  Future<(Shop, List<Product>)?> loadMine() async => null;

  @override
  Future<List<ShopOffer>> offers(String shopId) async => const [];

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Uploader implements PhotoUploader {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Yang terbaca [text], juga yang disusun per kata. Spasi tak-putusnya
/// dianggap spasi biasa.
Finder said(String text) => find.byWidgetPredicate((w) {
  final shown = switch (w) {
    Text(:final data) => data,
    Semantics(:final properties) => properties.label,
    _ => null,
  };
  return shown?.replaceAll('\u00A0', ' ') == text;
});

void main() {
  group('titik toko', () {
    test('tersimpan di HP dan terbaca ulang', () {
      final back = shopFromJson(shopToJson(_near));
      expect((back.latitude, back.longitude), (-7.97, 112.63));
      // Data dari app versi lama.
      final old = shopFromJson(
        shopToJson(_near)
          ..remove('latitude')
          ..remove('longitude'),
      );
      expect((old.latitude, old.longitude), (null, null));
    });

    test('terbaca dari server, juga sebelum kolomnya ada', () {
      final row = {
        'id': 't-1',
        'name': 'Toko Klojen',
        'address': 'Jl. Uji No. 1',
        'district': 'Klojen, Malang',
        'whatsapp': '6281234567890',
        'hours': 'Setiap hari',
      };
      expect(shopFromRow(row).latitude, isNull);
      final shop = shopFromRow({...row, 'latitude': -8, 'longitude': 112.63});
      expect((shop.latitude, shop.longitude), (-8.0, 112.63));
    });

    test('dikirim ke server, tapi yang belum ada tidak menghapus isinya', () {
      expect(shopToRow(_near), containsPair('latitude', -7.97));
      expect(shopToRow(_near), containsPair('longitude', 112.63));
      expect(shopToRow(_old).keys, isNot(contains('latitude')));
      expect(shopToRow(_old).keys, isNot(contains('longitude')));
    });

    test('ikut tersimpan saat mengajukan kerja sama', () async {
      final server = _Server();
      final c = ProviderContainer(
        overrides: [
          shopBackendProvider.overrideWithValue(server),
          photoUploaderProvider.overrideWithValue(_Uploader()),
        ],
      );
      addTearDown(c.dispose);
      await c.read(ownShopProvider.notifier).register(_near);
      await pumpEventQueue();
      expect(server.saved.single.id, 'toko-baru');
      expect(server.saved.single.latitude, -7.97);
    });
  });

  group('formulir toko', () {
    Future<ShopFieldsState> open(WidgetTester tester, Shop? initial) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final fields = GlobalKey<ShopFieldsState>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mapTilesEnabledProvider.overrideWithValue(false),
            geocodingProvider.overrideWithValue(const FakeGeocoding()),
          ],
          child: MaterialApp(
            theme: buildYbTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: ShopFields(
                  key: fields,
                  formKey: GlobalKey<FormState>(),
                  initial: initial,
                  onChanged: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return fields.currentState!;
    }

    testWidgets('link pendek yang ditempel tetap menyimpan titiknya', (
      tester,
    ) async {
      final form = await open(tester, _old);
      const link = 'https://maps.app.goo.gl/AbCdEf123';
      await pickLocation(tester, link);
      final shop = form.read('t-4');
      expect((shop.latitude, shop.longitude), (-7.2795, 112.7639));
      expect(shop.mapsUrl, link);
      expect(shop.district, 'Gubeng, Surabaya');
    });

    testWidgets('titiknya tidak hilang saat yang diubah hanya isian lain', (
      tester,
    ) async {
      final form = await open(
        tester,
        _near.copyWith(mapsUrl: 'https://maps.app.goo.gl/AbCdEf123'),
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Toko Klojen'),
        'Toko Klojen Baru',
      );
      final shop = form.read('t-1');
      expect(shop.name, 'Toko Klojen Baru');
      expect((shop.latitude, shop.longitude), (-7.97, 112.63));
    });

    testWidgets('toko lama tanpa titik tidak dianggap di titik 0,0', (
      tester,
    ) async {
      final shop = (await open(tester, _old)).read('t-4');
      expect((shop.latitude, shop.longitude), (null, null));
    });
  });

  Future<ProviderContainer> open(
    WidgetTester tester,
    String route, {
    PlayerLocation? from,
    List<Shop>? shops,
    List<Product>? products,
    List<PlayerLocation> recent = const [],
    Size size = const Size(390, 1800),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          gearRepositoryProvider.overrideWithValue(
            _Gear(shops ?? [_near, _mid, _far, _old], products ?? _products),
          ),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(playerLocationProvider.notifier).set(from);
    for (final l in recent) {
      c.read(recentLocationsProvider.notifier).add(l);
    }
    await tester.pumpAndSettle();
    c.read(routerProvider).go(route);
    await tester.pumpAndSettle();
    return c;
  }

  List<String> shown(WidgetTester tester) => [
    for (final card in tester.widgetList<ProductCard>(find.byType(ProductCard)))
      card.product.name,
  ];

  group('Perlengkapan', () {
    const invite = 'Isi lokasi';

    // Daftar lengkap satu kategori, lewat fotonya di kepala halaman.
    Future<void> grips(WidgetTester tester) async {
      await tester.tap(find.text('Grip'));
      await tester.pumpAndSettle();
    }

    testWidgets('stok ada dulu, lalu terdekat, lalu yang belum bertitik', (
      tester,
    ) async {
      await open(tester, '/perlengkapan', from: _malang);
      expect(find.text('Alun-alun Malang'), findsOneWidget);
      expect(find.text(invite), findsNothing);
      // Toko yang paling dekat, lalu semuanya berurutan.
      expect(find.text('Toko terdekat'), findsOneWidget);
      expect(
        find.text('Klojen, Malang\u00A0· <\u00A01\u00A0km'),
        findsOneWidget,
      );
      await grips(tester);
      expect(shown(tester), ['Grip D', 'Grip C', 'Grip A', 'Grip B', 'Grip E']);
    });

    testWidgets('semua toko urut dari yang terdekat', (tester) async {
      await open(tester, '/perlengkapan', from: _malang);
      await tester.tap(find.text('Lihat semua').first);
      await tester.pumpAndSettle();
      expect(
        tester
            .widgetList<ShopPhotoCard>(find.byType(ShopPhotoCard))
            .map((card) => card.shop.id),
        ['t-1', 't-2', 't-3', 't-4'],
      );
      await tester.tap(find.text('Lihat semua barang'));
      await tester.pumpAndSettle();
      expect(find.byType(ShopPhotoCard), findsOneWidget);
    });

    testWidgets('belum ada lokasi: urut nama, dan bisa diisi dari sana', (
      tester,
    ) async {
      final c = await open(tester, '/perlengkapan', recent: [_malang]);
      // Tanpa lokasi, tokonya tidak disebut terdekat.
      expect(find.text('Toko'), findsOneWidget);
      expect(find.textContaining('km'), findsNothing);
      await grips(tester);
      expect(shown(tester), ['Grip A', 'Grip B', 'Grip C', 'Grip D', 'Grip E']);

      await tester.tap(find.text(invite));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alun-alun Malang'));
      await tester.pumpAndSettle();
      expect(
        c.read(routerProvider).routerDelegate.currentConfiguration.uri.path,
        '/perlengkapan',
      );
      expect(shown(tester).first, 'Grip D');
    });

    testWidgets('belum ada toko yang bertitik: urut nama, tanpa jarak', (
      tester,
    ) async {
      await open(
        tester,
        '/perlengkapan',
        from: _malang,
        shops: [_old],
        products: [_product('Grip B', _old), _product('Grip A', _old)],
      );
      expect(shown(tester), ['Grip A', 'Grip B']);
      expect(find.textContaining('km'), findsNothing);
    });

    testWidgets('kota yang tertulis di kartu bisa dicari', (tester) async {
      await open(tester, '/perlengkapan', from: _malang);
      await tester.enterText(find.byType(TextField), 'surabaya');
      await tester.pumpAndSettle();
      expect(shown(tester), ['Grip A']);
    });

    testWidgets('produk pertama tetap terlihat tanpa menggulir', (
      tester,
    ) async {
      await open(
        tester,
        '/perlengkapan',
        from: _malang,
        size: const Size(390, 844),
      );
      await grips(tester);
      final price = find.descendant(
        of: find.byType(ProductCard).first,
        matching: find.text('Rp25.000'),
      );
      expect(
        tester.getBottomLeft(price).dy,
        lessThan(tester.getTopLeft(find.byType(YbTabBar)).dy),
      );
    });

    testWidgets('kota panjang di HP kecil dengan huruf besar tidak meluber', (
      tester,
    ) async {
      final long = _shop(
        't-5',
        'Toko Perlengkapan Bulu Tangkis Serba Ada',
        'Tanimbar Selatan, Kabupaten Kepulauan Tanimbar',
        -7.98,
        131.3,
      );
      await open(
        tester,
        '/perlengkapan',
        from: _malang,
        shops: [long, _near],
        products: [
          _product('Grip Panjang', long),
          _product('Grip Pendek', _near),
        ],
        size: const Size(320, 1800),
        textScale: 1.3,
      );
      expect(tester.takeException(), isNull);
      // Tempat dan jaraknya terbaca utuh di kartu tokonya.
      await tester.tap(find.text('Lihat semua').first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final place = tester.renderObject<RenderParagraph>(
        find.textContaining('Kabupaten Kepulauan Tanimbar\u00A0· 2.058'),
      );
      expect(place.didExceedMaxLines, isFalse);
    });
  });

  testWidgets('halaman toko menulis kecamatan, kota, dan jaraknya', (
    tester,
  ) async {
    await open(tester, '/toko/t-2', from: _malang);
    expect(said('Singosari, Malang · 9,2 km'), findsOneWidget);
  });

  testWidgets('detail produk menulis jarak tokonya', (tester) async {
    await open(tester, '/produk/p-Grip C', from: _malang);
    expect(
      find.descendant(
        of: find.byType(ShopTile),
        matching: said('Singosari, Malang · 9,2 km'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('hasil saran menulis jarak tokonya', (tester) async {
    final racket = Product(
      id: 'p-raket',
      shopId: _mid.id,
      name: 'Raket Uji',
      category: GearCategory.raket,
      price: 500000,
      inStock: true,
      description: '',
      racket: const RacketSpec(
        weight: RacketWeight.u5,
        balance: RacketBalance.even,
        flex: RacketFlex.flexible,
      ),
    );
    await open(tester, '/saran', from: _malang, products: [racket]);
    await tester.tap(find.text('Lihat saran'));
    await tester.pumpAndSettle();
    expect(find.text('Toko Arjuno · 9,2\u00A0km'), findsOneWidget);
  });
}
