import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/shop/data/customer_models.dart';
import 'package:yukbadmin/features/shop/data/shop_backend.dart';
import 'package:yukbadmin/features/shop/data/shop_offer.dart';
import 'package:yukbadmin/features/shop/state/customer_providers.dart';

final _now = DateTime(2027, 1, 1, 15);

const _andi = ShopCustomer(
  id: 'andi',
  name: 'Andi Pratama',
  phone: '6281234567890',
  promoOk: true,
);
const _sinta = ShopCustomer(
  id: 'sinta',
  name: 'Bu Sinta Maharani',
  phone: '6285700001111',
);

const _shop = Shop(
  id: 'toko-uji',
  name: 'Gesit Sport',
  address: 'Jl. Kertajaya 21',
  district: 'Gubeng',
  whatsapp: '6282199990000',
  hours: '',
  description: '',
);

ShopService _string(
  String id, {
  String customer = 'andi',
  required DateTime at,
  DateTime? taken,
  int months = 3,
  DateTime? after,
}) => ShopService(
  id: id,
  customerId: customer,
  item: 'BG-66',
  tension: 24.5,
  receivedAt: at,
  doneAt: taken,
  notifiedAt: taken,
  takenAt: taken,
  remindMonths: months,
  remindAfter: after,
);

Product _product(
  String id,
  String name,
  GearCategory category, {
  bool inStock = true,
  List<int> sizes = const [],
}) => Product(
  id: id,
  shopId: 'toko-uji',
  name: name,
  category: category,
  price: 1,
  inStock: inStock,
  description: '',
  shoeSizes: sizes,
);

StockWait _wait(
  String id, {
  String? product,
  String item = 'Sepatu',
  String variant = '',
  DateTime? told,
  DateTime? available,
  int day = 1,
}) => StockWait(
  id: id,
  customerId: 'andi',
  productId: product,
  item: item,
  variant: variant,
  createdAt: DateTime(2026, 12, day),
  notifiedAt: told,
  availableAt: available,
);

void main() {
  test('tarikan: koma atau titik, dan yang tidak wajar ditolak', () {
    expect(parseTension('24,5'), 24.5);
    expect(parseTension(' 24.5 '), 24.5);
    expect(parseTension('9'), isNull);
    expect(parseTension('41'), isNull);
    expect(parseTension('kencang'), isNull);
    expect(formatTension(24), '24');
    expect(formatTension(24.5), '24,5');
  });

  test('tanggal 31 menjadi akhir bulan yang dituju', () {
    expect(addMonths(DateTime(2026, 11, 30), 3), DateTime(2027, 2, 28));
    expect(addMonths(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 31));
  });

  test('nama panggilan menjaga sapaannya', () {
    expect(_andi.shortName, 'Andi');
    expect(_sinta.shortName, 'Bu Sinta');
  });

  test('tahap raket mengikuti tanggal yang terisi', () {
    final s = _string('a', at: _now);
    expect(s.stage, ServiceStage.dikerjakan);
    expect(s.copyWith(doneAt: _now).stage, ServiceStage.jadi);
    expect(
      s.copyWith(doneAt: _now, notifiedAt: _now).stage,
      ServiceStage.dikabari,
    );
    expect(s.copyWith(takenAt: _now).stage, ServiceStage.diambil);
  });

  test('cari nama, atau nomor yang diawali 0', () {
    const book = CustomerBook(customers: [_sinta, _andi]);
    List<String> ids(String q) => [for (final c in book.search(q)) c.id];
    expect(ids('pratama'), ['andi']);
    expect(ids('0812 3456'), ['andi']);
    expect(ids('62857'), ['sinta']);
    expect(ids('zzz'), isEmpty);
    expect(ids(''), hasLength(2));
  });

  group('waktunya ganti', () {
    final old = DateTime(2026, 9, 1);
    List<CareDue> due(List<ShopService> services, {bool promo = true}) =>
        careDue(
          CustomerBook(
            customers: [_andi.copyWith(promoOk: promo)],
            services: services,
          ),
          _now,
        );

    test('lewat tiga bulan, hanya kalau mengizinkan tawaran', () {
      final found = due([_string('a', at: old, taken: old)]);
      expect(found.single.isDue, isTrue);
      expect(found.single.days, 31);
      expect(due([_string('a', at: old, taken: old)], promo: false), isEmpty);
    });

    test('tidak untuk yang masih di toko, sudah ganti lagi, atau ditunda', () {
      expect(due([_string('a', at: old)]), isEmpty);
      final recent = DateTime(2026, 12, 20);
      expect(
        due([
          _string('a', at: old, taken: old),
          _string('b', at: recent, taken: recent),
        ]),
        isEmpty,
      );
      expect(
        due([
          _string(
            'a',
            at: old,
            taken: old,
            after: _now.add(const Duration(days: 3)),
          ),
        ]),
        isEmpty,
      );
      expect(due([_string('a', at: old, taken: old, months: 0)]), isEmpty);
    });

    test('empat belas hari sebelumnya masuk "sebentar lagi"', () {
      DateTime takenFor(int daysLeft) =>
          DateTime(2026, 10, 1).add(Duration(days: daysLeft));
      final soon = due([_string('a', at: takenFor(14), taken: takenFor(14))]);
      expect(soon.single.isDue, isFalse);
      expect(
        due([_string('a', at: takenFor(16), taken: takenFor(16))]),
        isEmpty,
      );
    });
  });

  group('tunggu stok', () {
    final shoes = _product(
      'p1',
      'Sepatu Pro',
      GearCategory.sepatu,
      sizes: [41, 42],
    );
    List<WaitGroup> groups(List<StockWait> waits, [List<Product>? products]) =>
        waitGroups(CustomerBook(waits: waits), products ?? [shoes], _now);

    test('ukuran yang sama jadi satu, yang lama menunggu dulu', () {
      final found = groups([
        _wait('b', product: 'p1', variant: '42', day: 5),
        _wait('a', product: 'p1', variant: '42', day: 2),
        _wait('c', product: 'p1', variant: '44'),
      ]);
      expect(found, hasLength(2));
      expect(found.first.waits.map((w) => w.id), ['a', 'b']);
      expect(found.first.item, 'Sepatu Pro');
      expect(found.first.variantText, 'Ukuran 42');
      // Sepatunya ada, tapi ukuran 44 belum.
      expect(found.map((g) => g.available), [true, false]);
    });

    test('barang tulisan sendiri menunggu ditandai ada', () {
      expect(groups([_wait('a', item: 'Tas')]).single.available, isFalse);
      expect(
        groups([_wait('a', item: 'Tas', available: _now)]).single.available,
        isTrue,
      );
    });

    test('yang sudah dikabari hilang setelah tujuh hari', () {
      WaitGroup? told(int days) => groups([
        _wait(
          'a',
          product: 'p1',
          variant: '42',
          told: _now.subtract(Duration(days: days)),
        ),
      ]).firstOrNull;
      expect(told(7), isNotNull);
      expect(told(8), isNull);
    });
  });

  test('pesan raket jadi menyebut raket, senar, harga, dan jam tutup', () {
    final shop = _shop.copyWith(
      openingHours: OpeningHours([
        for (var i = 0; i < 7; i++) const DayHours(open: 540, close: 1200),
      ]),
    );
    final s = _string(
      'a',
      at: _now,
    ).copyWith(racket: 'Yonex Astrox 77', price: 45000);
    expect(
      readyMessage(s, _andi, shop, _now),
      'Halo **Andi**, raket **Yonex Astrox 77** sudah jadi. Senar BG-66, '
      'tarikan 24,5 lbs, totalnya **Rp45.000**.\n\n'
      'Bisa diambil sampai jam 20.00 di Gesit Sport, Jl. Kertajaya 21. '
      'Terima kasih.',
    );
    // Sudah tutup: jamnya tidak disebut.
    expect(
      readyMessage(s, _andi, shop, DateTime(2027, 1, 1, 21)),
      isNot(contains('sampai jam')),
    );
  });

  group('catatan toko', () {
    ProviderContainer open(MemoryLocalStore store, {ShopPlan? plan}) {
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nowProvider.overrideWithValue(() => _now),
        ],
      );
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).signInDemo();
      if (plan != null) {
        final own = c.read(ownShopProvider.notifier)..register(_shop);
        final offer = ShopOffer(
          id: 'tawar-${plan.name}',
          shopId: _shop.id,
          plan: plan,
          monthlyPrice: plan.monthlyPrice,
          maxProducts: plan.maxProducts,
          months: 1,
          discount: 0,
          total: plan.monthlyPrice,
          createdAt: _now,
        );
        own
          ..localSendOffer(offer, _now)
          ..activateOffer(offer, _now);
      }
      c.listen(customerBookProvider, (_, _) {});
      return c;
    }

    Future<ShopService> add(ProviderContainer c, {String phone = '62811'}) => c
        .read(customerBookProvider.notifier)
        .addService(
          name: 'Andi',
          phone: phone,
          promoOk: true,
          item: 'BG-66',
          tension: 24,
        );

    Matcher refused(String text) => throwsA(
      isA<ShopBackendException>().having(
        (e) => e.message,
        'message',
        contains(text),
      ),
    );

    test(
      'sepuluh catatan sebulan di luar Pro, hapus tidak mengembalikannya',
      () async {
        final c = open(MemoryLocalStore(), plan: ShopPlan.plus);
        late ShopService last;
        for (var i = 0; i < freeServicesPerMonth; i++) {
          last = await add(c);
        }
        // Nomor yang sama tetap satu pelanggan.
        expect(c.read(customerBookProvider).customers, hasLength(1));
        await expectLater(add(c), refused('sudah habis'));
        await c.read(customerBookProvider.notifier).deleteService(last.id);
        await expectLater(add(c), refused('sudah habis'));
      },
    );

    test('Pro tanpa batas, dan tunggu stok hanya di Pro', () async {
      final pro = open(MemoryLocalStore(), plan: ShopPlan.pro);
      for (var i = 0; i < freeServicesPerMonth + 2; i++) {
        await add(pro);
      }
      expect(pro.read(customerBookProvider).services, hasLength(12));

      final basic = open(MemoryLocalStore(), plan: ShopPlan.basic);
      await expectLater(
        basic
            .read(customerBookProvider.notifier)
            .addWait(name: 'A', phone: '62811', promoOk: true, item: 'Tas'),
        refused('paket Pro'),
      );
    });

    test('nomor milik pelanggan lain ditolak', () async {
      final c = open(MemoryLocalStore(), plan: ShopPlan.pro);
      await add(c, phone: '62811');
      await add(c, phone: '62822');
      final second = c.read(customerBookProvider).byPhone('62822')!;
      await expectLater(
        c
            .read(customerBookProvider.notifier)
            .saveCustomer(second.copyWith(phone: '62811')),
        refused('sudah dipakai'),
      );
    });

    test('ditandai jadi masuk lencana, dihapus bersama pelanggannya', () async {
      final c = open(MemoryLocalStore(), plan: ShopPlan.plus);
      final s = await add(c);
      final book = c.read(customerBookProvider.notifier);
      await book.markDone(s);
      expect(c.read(customersToTellProvider).services, 1);
      await book.markNotified(c.read(customerBookProvider).services.single);
      expect(c.read(customersToTellProvider).services, 0);
      await book.deleteCustomer(s.customerId);
      expect(c.read(customerBookProvider).services, isEmpty);
    });

    test('tersimpan di HP sampai app dibuka lagi', () async {
      final store = MemoryLocalStore();
      final first = open(store, plan: ShopPlan.plus);
      await add(first);
      final again = open(store);
      final book = again.read(customerBookProvider);
      expect(book.services.single.tensionText, '24');
      expect(book.usedIn(_now), 1);
    });
  });
}
