import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/data/photo_upload.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/features/account/state/avatar.dart';
import 'package:yukbadmin/features/gear/data/gear_codec.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/payment/payment.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/shop/data/shop_backend.dart';
import 'package:yukbadmin/features/shop/data/shop_offer.dart';
import 'package:yukbadmin/features/shop/pages/subscription_card.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

final _now = DateTime(2026, 12, 4, 10);

Shop _shop({String id = 'toko-uji', DateTime? until}) => Shop(
  id: id,
  name: 'Toko Uji Grip',
  address: 'Jl. Uji No. 1, Surabaya',
  district: 'Gubeng',
  whatsapp: '6282199990000',
  hours: 'Setiap hari 09.00–21.00',
  description: '',
  subscribedUntil: until,
  logoPath: '/hp/foto/logo.jpg',
);

const _grip = Product(
  id: '',
  shopId: 'toko-uji',
  name: 'Grip Uji Lembut',
  category: GearCategory.grip,
  price: 25000,
  inStock: true,
  description: 'Grip handuk.',
  photoPaths: ['/hp/foto/a.jpg', '/hp/foto/b.jpg'],
);

class _FakeUploader implements PhotoUploader {
  final uploads = <String>[];

  @override
  Future<String> upload({
    required String bucket,
    required String folder,
    required String localPath,
  }) async {
    uploads.add('$bucket/$folder/${localPath.split('/').last}');
    return 'https://cdn.uji/$bucket/$folder/${localPath.split('/').last}';
  }
}

class _FakeShopBackend implements ShopBackend {
  (Shop, List<Product>)? mine;
  final saved = <Product>[];
  final shops = <Shop>[];
  final deleted = <String>[];
  Shop? applied;

  /// Pesan galat server untuk pengajuan, kalau diisi.
  String? applyError;
  final offerList = <ShopOffer>[];
  final declined = <String>[];
  var resubmitted = 0;

  @override
  Future<String> apply(Shop shop) async {
    if (applyError != null) throw ShopBackendException(applyError!);
    if (mine != null) {
      throw const ShopBackendException('Akun ini sudah punya toko.');
    }
    applied = shop;
    mine = (shop.copyWith(id: 'toko-server'), const []);
    return 'toko-server';
  }

  @override
  Future<void> resubmit() async => resubmitted++;

  @override
  Future<List<ShopOffer>> offers(String shopId) async => offerList;

  @override
  Future<void> declineOffer(String offerId) async => declined.add(offerId);

  @override
  Future<String> renewPlan(int months) async => 'perpanjang';

  @override
  Future<void> requestPlanChange(ShopPlan? plan, {String? note}) async {}

  @override
  Future<void> rejectShop(String shopId, String reason) async {}

  @override
  Future<void> sendOffer({
    required String shopId,
    required ShopPlan plan,
    required int months,
    int discount = 0,
    String? note,
    int? monthlyPrice,
    int? maxProducts,
  }) async {}

  @override
  Future<(Shop, List<Product>)?> loadMine() async => mine;

  @override
  Future<void> saveShop(Shop shop) async => shops.add(shop);

  @override
  Future<void> saveProduct(Product product) async => saved.add(product);

  @override
  Future<void> deleteProduct(String productId) async => deleted.add(productId);
}

class _FakeAvatarBackend implements AvatarBackend {
  String? url;
  final saves = <String?>[];

  @override
  String? get userId => 'akun-1';

  @override
  Future<String?> load() async => url;

  @override
  Future<void> save(String? url) async {
    saves.add(url);
    this.url = url;
  }
}

/// Mengembalikan path berurutan, seperti memilih foto dari galeri.
class _FakePicker implements PhotoPicker {
  _FakePicker(this.paths);
  final List<String> paths;

  @override
  Future<String?> pick(PhotoSource source) async =>
      paths.isEmpty ? null : paths.removeAt(0);
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test(
    'produk: beberapa foto tersimpan; data lama satu foto tetap terbaca',
    () {
      final json = productToJson(_grip.copyWith(id: 'p-1'));
      expect(productFromJson(json).photoPaths, _grip.photoPaths);
      final old = Map<String, Object?>.of(json)
        ..remove('photoPaths')
        ..['photoPath'] = '/hp/foto/lama.jpg';
      expect(productFromJson(old).photoPaths, ['/hp/foto/lama.jpg']);
      expect(productFromJson(old).photoPath, '/hp/foto/lama.jpg');
    },
  );

  group('toko di Supabase (server tiruan)', () {
    late _FakeShopBackend backend;
    late _FakeUploader uploader;

    ProviderContainer make() {
      backend = _FakeShopBackend();
      uploader = _FakeUploader();
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(MemoryLocalStore()),
          nowProvider.overrideWithValue(() => _now),
          shopBackendProvider.overrideWithValue(backend),
          photoUploaderProvider.overrideWithValue(uploader),
        ],
      );
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).signInDemo();
      return c;
    }

    test('pengajuan kedua ditolak server', () async {
      final c = make();
      c.read(ownShopProvider);
      backend.mine = (_shop(id: 'toko-lama'), const <Product>[]);
      await expectLater(
        c.read(ownShopProvider.notifier).register(_shop()),
        throwsA(isA<ShopBackendException>()),
      );
    });

    test('daftar, unggah logo, simpan produk dengan foto, hapus', () async {
      final c = make();
      c.read(ownShopProvider);
      await _settle();
      await c.read(ownShopProvider.notifier).register(_shop());
      await _settle();
      final shop = c.read(ownShopProvider).shop!;
      expect(shop.id, 'toko-server');
      expect(shop.status, ShopStatus.menungguTinjauan);
      expect(backend.applied, isNotNull);
      // Logo diunggah ke toko-media/<id toko>/ dan disimpan ke baris toko.
      expect(uploader.uploads, contains('toko-media/toko-server/logo.jpg'));
      expect(shop.logoPath, startsWith('https://'));
      expect(backend.shops.last.logoPath, startsWith('https://'));

      final p = c.read(ownShopProvider.notifier).saveProduct(_grip);
      expect(p.id, startsWith('produk-'));
      expect(p.shopId, 'toko-server');
      await _settle();
      final sent = backend.saved.lastWhere((x) => x.id == p.id);
      expect(sent.photoPaths, [
        'https://cdn.uji/toko-media/toko-server/a.jpg',
        'https://cdn.uji/toko-media/toko-server/b.jpg',
      ]);
      expect(
        c
            .read(ownShopProvider)
            .products
            .single
            .photoPaths
            .every((x) => x.startsWith('https://')),
        isTrue,
      );
      expect(c.read(shopSyncStatusProvider), SyncStatus.tersimpan);

      c.read(ownShopProvider.notifier).setStock(p.id, false);
      await _settle();
      expect(backend.saved.last.inStock, isFalse);

      c.read(ownShopProvider.notifier).removeProduct(p.id);
      await _settle();
      expect(backend.deleted, [p.id]);
    });

    test('baris kirim produk tanpa foto lokal', () {
      final row = productToRow(
        _grip.copyWith(
          id: 'produk-1',
          photoPaths: ['https://a.id/1.jpg', '/hp/foto/belum.jpg'],
        ),
      );
      expect(row['photo_urls'], ['https://a.id/1.jpg']);
      expect(row['photo_url'], 'https://a.id/1.jpg');
    });

    test('langganan toko server memakai gerbang yang sama dengan lomba', () {
      // Di app sungguhan gerbang itu Midtrans; di sini tanpa klien Supabase.
      final c = make();
      expect(
        c.read(shopPaymentGatewayProvider),
        same(c.read(paymentGatewayProvider)),
      );
    });

    test('muat ulang mengambil langganan dari server', () async {
      final c = make();
      c.read(ownShopProvider);
      await c.read(ownShopProvider.notifier).register(_shop());
      await _settle();
      backend.mine = (
        _shop(id: 'toko-server', until: _now.add(const Duration(days: 30))),
        const <Product>[],
      );
      await c.read(ownShopProvider.notifier).reloadFromServer();
      expect(c.read(ownShopProvider).shop!.isSubscribed(_now), isTrue);
    });
  });

  test('foto profil diunggah ke folder akun lalu disimpan', () async {
    final backend = _FakeAvatarBackend();
    final uploader = _FakeUploader();
    final c = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
        avatarBackendProvider.overrideWithValue(backend),
        photoUploaderProvider.overrideWithValue(uploader),
      ],
    );
    addTearDown(c.dispose);
    c.read(sessionProvider.notifier).signInDemo();
    expect(c.read(avatarProvider), isNull);
    await c.read(avatarProvider.notifier).change('/hp/foto/aku.jpg');
    expect(uploader.uploads, ['profil-media/akun-1/aku.jpg']);
    expect(backend.saves.single, 'https://cdn.uji/profil-media/akun-1/aku.jpg');
    expect(c.read(avatarProvider), startsWith('https://'));

    await c.read(avatarProvider.notifier).change(null);
    expect(backend.saves.last, isNull);
    expect(c.read(avatarProvider), isNull);
  });

  group('di layar', () {
    Future<ProviderContainer> start(
      WidgetTester tester, {
      List<Override> overrides = const [],
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nowProvider.overrideWithValue(() => _now),
            geocodingProvider.overrideWithValue(const FakeGeocoding()),
            ...overrides,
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

    Product addListedProduct(ProviderContainer c) {
      final shop = c.read(ownShopProvider.notifier)..register(_shop());
      // Penawaran gratis langsung mengaktifkan toko.
      shop.localSendOffer(
        ShopOffer(
          id: 'tawar-uji',
          shopId: 'toko-uji',
          plan: ShopPlan.basic,
          monthlyPrice: 49000,
          maxProducts: 5,
          months: 1,
          discount: 49000,
          total: 0,
          createdAt: _now,
        ),
        _now,
      );
      return shop.saveProduct(_grip);
    }

    testWidgets('foto produk bisa digeser dan ditandai urutannya', (
      tester,
    ) async {
      final c = await start(tester);
      final p = addListedProduct(c);
      c.read(routerProvider).go('/perlengkapan');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'uji lembut');
      await tester.pumpAndSettle();
      // Fotonya ditandai di halaman produknya, bukan di kartunya.
      expect(find.text('1 dari 2'), findsNothing);

      c.read(routerProvider).push('/produk/${p.id}');
      await tester.pumpAndSettle();
      expect(find.byType(PhotoCarousel), findsOneWidget);
      expect(find.text('1 dari 2'), findsOneWidget);
      await tester.drag(find.byType(PageView), const Offset(-380, 0));
      await tester.pumpAndSettle();
      expect(find.text('2 dari 2'), findsOneWidget);

      await tester.tap(find.byType(PageView));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tutup foto'), findsOneWidget);
      await tester.tap(find.byTooltip('Tutup foto'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Tutup foto'), findsNothing);
    });

    testWidgets('formulir produk: tambah dua foto lalu pilih foto utama', (
      tester,
    ) async {
      final c = await start(
        tester,
        overrides: [
          photoPickerProvider.overrideWithValue(
            _FakePicker(['/hp/foto/satu.jpg', '/hp/foto/dua.jpg']),
          ),
        ],
      );
      c.read(ownShopProvider.notifier).register(_shop());
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/toko-saya/produk/baru');
      await tester.pumpAndSettle();

      for (var i = 0; i < 2; i++) {
        await tester.tap(find.bySemanticsLabel(RegExp(r'^Tambah foto')).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pilih dari galeri'));
        await tester.pumpAndSettle();
      }
      expect(find.bySemanticsLabel('Foto 1, utama'), findsOneWidget);
      await tester.ensureVisible(find.bySemanticsLabel('Foto 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Foto 2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jadikan foto utama'));
      await tester.pumpAndSettle();

      Finder field(String hint) => find.widgetWithText(TextFormField, hint);
      await tester.ensureVisible(find.text('Grip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grip'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(field('Misal: Raket Falcon 80'));
      await tester.enterText(field('Misal: Raket Falcon 80'), 'Grip Dua Foto');
      await tester.enterText(field('Misal: 1.250.000'), '30000');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan produk'));
      await tester.pumpAndSettle();

      final saved = c
          .read(ownShopProvider)
          .products
          .firstWhere((p) => p.name == 'Grip Dua Foto');
      expect(saved.photoPaths, ['/hp/foto/dua.jpg', '/hp/foto/satu.jpg']);
    });

    testWidgets('Daftarkan toko: penolakan server tampil di halaman', (
      tester,
    ) async {
      final c = await start(
        tester,
        overrides: [
          shopBackendProvider.overrideWithValue(
            _FakeShopBackend()..applyError = 'Akun ini sudah punya toko.',
          ),
          photoUploaderProvider.overrideWithValue(_FakeUploader()),
        ],
      );
      c.read(routerProvider).push('/daftar-toko');
      await tester.pumpAndSettle();
      Finder field(String hint) => find.widgetWithText(TextFormField, hint);
      Future<void> type(String hint, String text) async {
        await tester.ensureVisible(field(hint));
        await tester.pumpAndSettle();
        await tester.enterText(field(hint), text);
        await tester.pumpAndSettle();
      }

      await type('Misal: Toko Gesit Sport', 'Toko Uji');
      await type('Misal: 0821 5555 0101', '0821 9999 0000');
      await type(
        'Misal: Jl. Merdeka No. 12, Klojen, Malang',
        'Jl. Uji 1, Surabaya',
      );
      await pickLocation(tester, 'Toko Uji');
      await tester.tap(find.text('Ajukan kerja sama'));
      await tester.pumpAndSettle();
      expect(find.text('Akun ini sudah punya toko.'), findsOneWidget);
    });

    testWidgets('Akun: foto profil bisa ditambah dari galeri', (tester) async {
      final c = await start(
        tester,
        overrides: [
          photoPickerProvider.overrideWithValue(
            _FakePicker(['/hp/foto/aku.jpg']),
          ),
        ],
      );
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Tambah foto profil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih dari galeri'));
      await tester.pumpAndSettle();
      expect(c.read(avatarProvider), '/hp/foto/aku.jpg');
      expect(find.bySemanticsLabel('Ubah foto profil'), findsOneWidget);
    });

    testWidgets('layar kecil dan teks besar: produk berfoto dan formulir', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      final p = addListedProduct(c);
      c.read(routerProvider).push('/produk/${p.id}');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/toko-saya/produk/${p.id}');
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  test('gerbang langganan mode lokal tetap demo', () {
    final c = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(MemoryLocalStore())],
    );
    addTearDown(c.dispose);
    expect(c.read(shopPaymentGatewayProvider), isA<DemoPaymentGateway>());
  });
}
