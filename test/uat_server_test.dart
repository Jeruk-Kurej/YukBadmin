import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:yukbadmin/core/data/photo_upload.dart';
import 'package:yukbadmin/core/data/supabase_config.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/pb/data/join_request.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/data/supabase_membership.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/payment/payment.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/pb_plus/pb_plus_page.dart';
import 'package:yukbadmin/features/shop/data/shop_backend.dart';
import 'package:yukbadmin/features/shop/data/shop_offer.dart';
import 'package:yukbadmin/main.dart';

import 'fake_server.dart';

/// Temuan uji skenario UAT yang hanya terjadi di mode server.
final _now = DateTime(2026, 12, 25, 10);

const _shop = Shop(
  id: 'toko-1',
  name: 'Toko Uji',
  address: 'Jl. Uji 1',
  district: 'Gubeng',
  whatsapp: '6281234567890',
  hours: 'Setiap hari 09.00–21.00',
  description: '',
  status: ShopStatus.aktif,
  maxProducts: 2,
);

Product _product(String id, {int price = 25000}) => Product(
  id: id,
  shopId: 'toko-1',
  name: 'Grip $id',
  category: GearCategory.grip,
  price: price,
  inStock: true,
  description: '',
);

/// Server toko: produk baru ditolak saat batas paket tercapai.
class _Backend implements ShopBackend {
  _Backend(this.shop, List<Product> list)
    : products = {for (final p in list) p.id: p};

  Shop shop;
  final Map<String, Product> products;
  var offerList = <ShopOffer>[];
  final saves = <String>[];
  Object? shopError;

  @override
  Future<(Shop, List<Product>)?> loadMine() async =>
      (shop, [...products.values]);

  @override
  Future<List<ShopOffer>> offers(String shopId) async => offerList;

  @override
  Future<String> apply(Shop s) async => s.id;

  @override
  Future<void> saveShop(Shop s) async {
    if (shopError case final e?) throw e;
    shop = s;
  }

  @override
  Future<void> saveProduct(Product p) async {
    saves.add(p.id);
    if (!products.containsKey(p.id) && products.length >= shop.maxProducts) {
      throw ShopBackendException(
        'Batas ${shop.maxProducts} produk di paketmu sudah tercapai.',
      );
    }
    products[p.id] = p;
  }

  @override
  Future<void> deleteProduct(String id) async => products.remove(id);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Uploader implements PhotoUploader {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Halaman bayar terbuka, tetapi uangnya baru masuk kalau [paid] dipanggil.
class _Gateway implements PaymentGateway {
  void Function()? paid;

  @override
  bool get isDemo => false;

  @override
  Future<PaymentOutcome> start(PaymentKind kind, String refId) async =>
      const PaymentPending('order-1');

  @override
  Future<void> check(PaymentKind kind, String refId) async => paid?.call();
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('member membaca cara bayar PB dari server', () async {
    final server = FakeServer();
    await server.signIn();
    server.tables['members'] = [
      {
        'id': 'm-1',
        'pb_id': 'pb-1',
        'type': 'tetap',
        'user_id': 'akun-1',
        'archived_at': null,
        'pbs': {
          'fee_per_session': 50000,
          'dues_system': null,
          'pb_private': {'payment_info': 'Transfer BCA 123 a.n. Hendra'},
        },
      },
    ];
    server.tables['session_events'] = [];
    final mine = (await SupabaseMembership(server.client).fetch()).single;
    expect(mine.paymentInfo, 'Transfer BCA 123 a.n. Hendra');
    final read = server.reads.firstWhere((u) => u.path.endsWith('members'));
    expect(
      read.queryParameters['select'],
      contains('pb_private(payment_info)'),
    );
    // Bertahan di HP, jadi tetap terbaca tanpa internet.
    expect(
      membershipFromJson(membershipToJson(mine)).paymentInfo,
      mine.paymentInfo,
    );
  });

  test('mengubah produk lama tidak dikirim sebagai produk baru', () async {
    final server = FakeServer();
    await server.signIn();
    server.tables['products'] = [
      {'id': 'p-1'},
    ];
    final backend = SupabaseShopBackend(server.client);
    server.calls.clear();
    await backend.saveProduct(_product('p-1'));
    expect(server.calls, ['PATCH products']);

    server.calls.clear();
    await backend.saveProduct(_product('p-2'));
    expect(server.calls, ['PATCH products', 'POST products']);
  });

  test('penolakan server saat menyimpan produk membawa pesannya', () async {
    final server = FakeServer();
    await server.signIn();
    server.tables['products'] = [];
    server.rejected['POST products'] = ('23514', 'Batas 5 produk tercapai.');
    await expectLater(
      SupabaseShopBackend(server.client).saveProduct(_product('p-9')),
      throwsA(
        isA<ShopBackendException>().having(
          (e) => e.message,
          'pesan',
          'Batas 5 produk tercapai.',
        ),
      ),
    );
  });

  test('permintaan gabung yang ditolak server memakai pesan server', () {
    expect(
      joinRequestError(
        const PostgrestException(message: 'Permintaan sudah diputuskan.'),
      ),
      'Permintaan sudah diputuskan.',
    );
    expect(joinRequestError(Exception()), contains('Periksa koneksi'));
  });

  test('pengajuan pengembalian yang gagal tidak dianggap terkirim', () async {
    final server = FakeServer();
    await server.signIn();
    server.rejected['member_request_refund'] = ('P0001', 'Ditolak.');
    final c = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
        nowProvider.overrideWithValue(() => _now),
        supabaseClientProvider.overrideWithValue(server.client),
      ],
    );
    addTearDown(c.dispose);
    final club = c.read(membershipProvider.notifier);
    expect(await club.requestRefund('pb-1', 's-1', 'Sakit'), isFalse);
    server.rejected.clear();
    expect(await club.requestRefund('pb-1', 's-1', 'Sakit'), isTrue);
  });

  group('sinkron toko', () {
    late _Backend backend;

    Future<ProviderContainer> open(List<Product> products) async {
      backend = _Backend(_shop, products);
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(MemoryLocalStore()),
          nowProvider.overrideWithValue(() => _now),
          shopBackendProvider.overrideWithValue(backend),
          photoUploaderProvider.overrideWithValue(_Uploader()),
        ],
      );
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).signInDemo();
      c.listen(ownShopProvider, (_, _) {});
      await _settle();
      return c;
    }

    test('satu produk ditolak tidak menahan perubahan lain', () async {
      final c = await open([_product('a'), _product('b')]);
      final own = c.read(ownShopProvider.notifier);
      own.saveProduct(_product(''));
      await _settle();
      expect(c.read(shopSyncStatusProvider), SyncStatus.ditolak);
      expect(c.read(shopSyncErrorProvider), contains('Batas 2 produk'));

      own.saveProduct(_product('a', price: 30000));
      own.setStock('b', false);
      await _settle();
      expect(backend.products['a']!.price, 30000);
      expect(backend.products['b']!.inStock, isFalse);
    });

    test('profil toko yang ditolak tidak menahan produk', () async {
      final c = await open([_product('a')]);
      backend.shopError = const ShopBackendException('Nama tidak boleh.');
      final own = c.read(ownShopProvider.notifier);
      own.updateShop(_shop.copyWith(name: 'X'));
      own.setStock('a', false);
      await _settle();
      expect(backend.products['a']!.inStock, isFalse);
      expect(c.read(shopSyncErrorProvider), contains('Nama tidak boleh.'));
    });

    test('penawaran baru tetap termuat walau ada yang tertunda', () async {
      final c = await open([_product('a'), _product('b')]);
      final own = c.read(ownShopProvider.notifier);
      final extra = own.saveProduct(_product(''));
      await _settle();

      final offer = ShopOffer(
        id: 'tawar-1',
        shopId: 'toko-1',
        plan: ShopPlan.basic,
        monthlyPrice: 29000,
        maxProducts: 5,
        months: 1,
        discount: 0,
        total: 29000,
        createdAt: _now,
      );
      backend.offerList = [offer];
      await own.reloadFromServer();
      expect(c.read(ownShopProvider).openOffer?.id, 'tawar-1');
      // Produk yang belum terkirim tidak hilang dari HP.
      expect(
        c.read(ownShopProvider).products.map((p) => p.id),
        contains(extra.id),
      );

      // Setelah paket naik, produk yang tadi ditolak dikirim lagi.
      backend.shop = _shop.copyWith(maxProducts: 5);
      await own.reloadFromServer();
      await _settle();
      expect(c.read(ownShopProvider).shop!.maxProducts, 5);
      expect(backend.products.keys, contains(extra.id));
      expect(c.read(shopSyncStatusProvider), SyncStatus.tersimpan);
      expect(c.read(shopSyncErrorProvider), isNull);
    });
  });

  group('PB Plus dibayar lewat Midtrans', () {
    late _Gateway gateway;

    Future<ProviderContainer> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      gateway = _Gateway();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nowProvider.overrideWithValue(() => _now),
            pbPlusPaymentGatewayProvider.overrideWithValue(gateway),
          ],
          child: const YukBadminApp(),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      final manage = c.read(manageProvider.notifier)
        ..registerPb((await const SeedPbRepository().fetchAll()).first);
      manage.extendPlusLocal(1, _now);
      c.read(routerProvider).push('/kelola/paket');
      await tester.pumpAndSettle();
      return c;
    }

    testWidgets('memperpanjang: belum dibayar tidak dianggap diterima', (
      tester,
    ) async {
      final c = await open(tester);
      await tester.tap(find.text('Perpanjang Rp49.000'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cek status'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Pembayaran belum kami terima'),
        findsOneWidget,
      );
      expect(find.text('Cek status'), findsOneWidget);

      gateway.paid = () =>
          c.read(manageProvider.notifier).extendPlusLocal(1, _now);
      ScaffoldMessenger.of(tester.element(find.text('Cek status')))
          .clearSnackBars();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cek status'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pembayaran diterima'), findsOneWidget);
      expect(find.text('Cek status'), findsNothing);
    });

    testWidgets('memperpanjang dua kali di hari yang sama tetap ditunggu', (
      tester,
    ) async {
      final c = await open(tester);
      await tester.tap(find.text('Perpanjang Rp49.000'));
      await tester.pumpAndSettle();
      // Lunas dan terbaca sendiri, tanpa menekan Cek status.
      c.read(manageProvider.notifier).extendPlusLocal(1, _now);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perpanjang Rp49.000'));
      await tester.pumpAndSettle();
      expect(find.text('Cek status'), findsOneWidget);
    });

    testWidgets('halaman ditutup lalu dibuka lagi: Cek status masih ada', (
      tester,
    ) async {
      final c = await open(tester);
      await tester.tap(find.text('Perpanjang Rp49.000'));
      await tester.pumpAndSettle();
      c.read(routerProvider).pop();
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/kelola/paket');
      await tester.pumpAndSettle();
      expect(find.text('Cek status'), findsOneWidget);

      // Bisa kembali memilih lama langganan.
      await tester.ensureVisible(find.text('Pilih ulang'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih ulang'));
      await tester.pumpAndSettle();
      expect(find.text('Perpanjang Rp49.000'), findsOneWidget);
    });
  });
}
