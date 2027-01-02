import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/local_store.dart';
import '../../../core/data/supabase_config.dart';
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../pb/state/providers.dart' show accountCacheKey;
import '../data/customer_models.dart';
import '../data/customer_repository.dart';
import '../data/shop_backend.dart' show ShopBackendException;
import '../data/shop_offer.dart';
import '../data/stats_models.dart' show StatsLevel;

/// Null di mode lokal: catatannya tersimpan di perangkat saja.
final customerRepositoryProvider = Provider<CustomerRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : SupabaseCustomerRepository(client);
});

/// Paket toko sendiri yang sedang berlaku. Null kalau belum berlangganan atau
/// sudah habis.
final shopLevelProvider = Provider<StatsLevel?>((ref) {
  final own = ref.watch(ownShopProvider);
  final shop = own.shop;
  if (shop == null || !shop.isSubscribed(ref.watch(nowProvider)())) return null;
  return levelOf(own.offers, shop.maxProducts);
});

/// Sama dengan `shop_stats_level` di server.
StatsLevel levelOf(List<ShopOffer> offers, int maxProducts) =>
    switch (latestPaidOffer(offers)?.plan) {
      ShopPlan.basic => StatsLevel.basic,
      ShopPlan.plus => StatsLevel.plus,
      ShopPlan.pro => StatsLevel.pro,
      _ when maxProducts >= 25 => StatsLevel.pro,
      _ when maxProducts >= 10 => StatsLevel.plus,
      _ => StatsLevel.basic,
    };

/// Riwayat dan setelan pelanggan ada di paket Pro. Yang turun dari Pro tetap
/// bisa melihat catatan lamanya.
final shopHistoryProvider = Provider<bool>((ref) {
  if (ref.watch(shopLevelProvider) == StatsLevel.pro) return true;
  return ref
      .watch(ownShopProvider)
      .offers
      .any((o) => o.status == OfferStatus.lunas && o.plan == ShopPlan.pro);
});

enum BookLoad { loading, ready, failed }

class CustomerBookLoadNotifier extends Notifier<BookLoad> {
  @override
  BookLoad build() => BookLoad.ready;

  void set(BookLoad value) => state = value;
}

/// Hanya penting selama belum ada catatan di HP ini.
final customerBookLoadProvider =
    NotifierProvider<CustomerBookLoadNotifier, BookLoad>(
      CustomerBookLoadNotifier.new,
    );

/// Pelanggan, servis, dan daftar tunggu toko sendiri. Tiap perubahan disimpan
/// ke server dulu, baru tampil; galatnya dilempar ke layar yang meminta.
class CustomerBookNotifier extends Notifier<CustomerBook> {
  CustomerRepository? get _repo => ref.read(customerRepositoryProvider);
  String get _shopId => ref.read(ownShopProvider).shop!.id;
  DateTime get _now => ref.read(nowProvider)();

  @override
  CustomerBook build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.shopCustomers);
    final shopId = ref.watch(ownShopProvider.select((s) => s.shop?.id));
    if (shopId == null) return const CustomerBook();
    listenSelf((_, next) => writeCached(store, key, _toJson(shopId, next)));
    if (ref.watch(customerRepositoryProvider) != null) {
      Future.microtask(reload);
    }
    return readCached(
      store,
      key,
      (json) => _fromJson(shopId, json),
      const CustomerBook(),
    );
  }

  Future<void> reload() async {
    final repo = _repo;
    if (repo == null || !ref.mounted) return;
    final load = ref.read(customerBookLoadProvider.notifier);
    load.set(BookLoad.loading);
    try {
      final book = await repo.load(_shopId);
      if (!ref.mounted) return;
      state = book;
      load.set(BookLoad.ready);
    } on Object {
      // Catatan di HP tetap tampil.
      if (ref.mounted) load.set(BookLoad.failed);
    }
  }

  /// Pelanggan dengan nomor itu, dibuat atau diperbarui.
  Future<ShopCustomer> _customer(
    String name,
    String phone,
    bool promoOk,
  ) async {
    final old = state.byPhone(phone);
    final next = old == null
        ? ShopCustomer(
            id: _id('pelanggan'),
            name: name,
            phone: phone,
            promoOk: promoOk,
          )
        : old.copyWith(name: name, promoOk: promoOk);
    if (old != null && old.name == name && old.promoOk == promoOk) return old;
    await saveCustomer(next);
    return next;
  }

  Future<void> saveCustomer(ShopCustomer next) async {
    final same = state.byPhone(next.phone);
    if (same != null && same.id != next.id) {
      throw ShopBackendException('Nomor ini sudah dipakai ${same.name}.');
    }
    await _repo?.saveCustomer(_shopId, next);
    if (!ref.mounted) return;
    final exists = state.customer(next.id) != null;
    state = state.copyWith(
      customers: exists
          ? [for (final c in state.customers) c.id == next.id ? next : c]
          : [...state.customers, next],
    );
  }

  /// Menghapus pelanggan beserta semua catatannya.
  Future<void> deleteCustomer(String id) async {
    await _repo?.deleteCustomer(id);
    if (!ref.mounted) return;
    state = state.copyWith(
      customers: [
        for (final c in state.customers)
          if (c.id != id) c,
      ],
      services: [
        for (final s in state.services)
          if (s.customerId != id) s,
      ],
      waits: [
        for (final w in state.waits)
          if (w.customerId != id) w,
      ],
    );
  }

  /// Mencatat raket yang masuk. Pengingatnya mengikuti pilihan terakhir
  /// pelanggan itu.
  Future<ShopService> addService({
    required String name,
    required String phone,
    required bool promoOk,
    required String item,
    required double tension,
    String racket = '',
    int? price,
    String note = '',
    DateTime? promisedAt,
  }) => _add(
    name,
    phone,
    promoOk,
    (customerId, previous) => ShopService(
      id: _id('servis'),
      customerId: customerId,
      item: item,
      tension: tension,
      racket: racket,
      price: price,
      note: note,
      receivedAt: _now,
      promisedAt: promisedAt,
      remindMonths: previous?.remindMonths ?? CareKind.senar.months,
    ),
    CareKind.senar,
  );

  /// Mencatat grip atau shuttlecock yang dibeli, supaya bisa diingatkan.
  Future<ShopService> addPurchase({
    required ShopCustomer customer,
    required CareKind kind,
    required String item,
    required int remindMonths,
    int? price,
  }) => _add(customer.name, customer.phone, customer.promoOk, (customerId, _) {
    final now = _now;
    return ShopService(
      id: _id('servis'),
      customerId: customerId,
      kind: kind,
      item: item,
      price: price,
      receivedAt: now,
      doneAt: now,
      notifiedAt: now,
      takenAt: now,
      remindMonths: remindMonths,
    );
  }, kind);

  Future<ShopService> _add(
    String name,
    String phone,
    bool promoOk,
    ShopService Function(String customerId, ShopService? previous) make,
    CareKind kind,
  ) async {
    _check(pro: kind != CareKind.senar, quota: kind == CareKind.senar);
    final customer = await _customer(name, phone, promoOk);
    final previous = state
        .historyOf(customer.id)
        .where((s) => s.kind == kind)
        .firstOrNull;
    final service = make(customer.id, previous);
    await _repo?.addService(_shopId, service);
    if (!ref.mounted) return service;
    final month = CustomerBook.monthKey(_now);
    state = state.copyWith(
      services: [service, ...state.services],
      usage: kind == CareKind.senar
          ? {...state.usage, month: (state.usage[month] ?? 0) + 1}
          : null,
    );
    return service;
  }

  /// Aturan paket yang sama dengan server, supaya mode lokal tidak berbeda.
  void _check({bool pro = false, bool quota = false}) {
    final level = ref.read(shopLevelProvider);
    if (level == null) {
      throw const ShopBackendException(
        'Paket tokomu sudah habis. Perpanjang dulu untuk mencatat lagi.',
      );
    }
    if (level == StatsLevel.pro) return;
    if (pro) throw const ShopBackendException('Catatan ini ada di paket Pro.');
    if (quota && state.usedIn(_now) >= freeServicesPerMonth) {
      throw const ShopBackendException(
        'Jatah $freeServicesPerMonth catatan bulan ini sudah habis.',
      );
    }
  }

  Future<void> saveService(ShopService next) async {
    await _repo?.updateService(next);
    if (!ref.mounted) return;
    state = state.copyWith(
      services: [for (final s in state.services) s.id == next.id ? next : s],
    );
  }

  Future<void> markDone(ShopService s) => saveService(s.copyWith(doneAt: _now));

  Future<void> markNotified(ShopService s) =>
      saveService(s.copyWith(doneAt: s.doneAt ?? _now, notifiedAt: _now));

  Future<void> markTaken(ShopService s) => saveService(
    s.copyWith(
      doneAt: s.doneAt ?? _now,
      notifiedAt: s.notifiedAt ?? _now,
      takenAt: _now,
    ),
  );

  Future<void> deleteService(String id) async {
    await _repo?.deleteService(id);
    if (!ref.mounted) return;
    state = state.copyWith(
      services: [
        for (final s in state.services)
          if (s.id != id) s,
      ],
    );
  }

  /// Mengganti jarak pengingat; 0 berarti jangan diingatkan.
  Future<void> setReminder(ShopService s, int months) =>
      saveService(s.copyWith(remindMonths: months, clearRemindAfter: true));

  /// Disembunyikan dari Waktunya ganti selama [days] hari.
  Future<void> snooze(ShopService s, int days) =>
      saveService(s.copyWith(remindAfter: _now.add(Duration(days: days))));

  Future<void> addWait({
    required String name,
    required String phone,
    required bool promoOk,
    required String item,
    String? productId,
    String variant = '',
  }) async {
    _check(pro: true);
    final customer = await _customer(name, phone, promoOk);
    final wait = StockWait(
      id: _id('tunggu'),
      customerId: customer.id,
      productId: productId,
      item: item,
      variant: variant,
      createdAt: _now,
    );
    await _repo?.addWait(_shopId, wait);
    if (!ref.mounted) return;
    state = state.copyWith(waits: [...state.waits, wait]);
  }

  Future<void> _saveWait(StockWait next) async {
    await _repo?.updateWait(next);
    if (!ref.mounted) return;
    state = state.copyWith(
      waits: [for (final w in state.waits) w.id == next.id ? next : w],
    );
  }

  Future<void> markWaitNotified(StockWait w) =>
      _saveWait(w.copyWith(notifiedAt: _now));

  /// Barang yang ditulis sendiri sudah ada lagi.
  Future<void> markAvailable(WaitGroup group) async {
    for (final w in group.waits) {
      if (w.availableAt == null) await _saveWait(w.copyWith(availableAt: _now));
    }
  }

  Future<void> deleteWait(String id) async {
    await _repo?.deleteWait(id);
    if (!ref.mounted) return;
    state = state.copyWith(
      waits: [
        for (final w in state.waits)
          if (w.id != id) w,
      ],
    );
  }
}

final _random = Random.secure();

/// Id dibuat di HP, jadi catatan baru langsung bisa dibuka.
String _id(String prefix) {
  final hex = [
    for (var i = 0; i < 12; i++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
  return '$prefix-$hex';
}

/// Catatan di HP memakai bentuk baris yang sama dengan server.
Map<String, Object?> _toJson(String shopId, CustomerBook b) => {
  'shop': shopId,
  'customers': [for (final c in b.customers) c.toRow()],
  'services': [for (final s in b.services) s.toRow()],
  'waits': [for (final w in b.waits) w.toRow()],
  'usage': b.usage,
};

CustomerBook _fromJson(String shopId, Object? json) {
  final m = json! as Map<String, dynamic>;
  // Toko lama di akun yang sama: catatannya bukan milik toko ini.
  if (m['shop'] != shopId) return const CustomerBook();
  List<T> rows<T>(String key, T Function(Map<String, dynamic>) read) => [
    for (final r in m[key] as List) read(r as Map<String, dynamic>),
  ];
  return CustomerBook(
    customers: rows('customers', ShopCustomer.fromRow),
    services: rows('services', ShopService.fromRow),
    waits: rows('waits', StockWait.fromRow),
    usage: {
      for (final e in (m['usage'] as Map<String, dynamic>).entries)
        e.key: (e.value as num).toInt(),
    },
  );
}

final customerBookProvider =
    NotifierProvider<CustomerBookNotifier, CustomerBook>(
      CustomerBookNotifier.new,
    );

final careDueProvider = Provider<List<CareDue>>(
  (ref) => careDue(ref.watch(customerBookProvider), ref.watch(nowProvider)()),
);

final waitGroupsProvider = Provider<List<WaitGroup>>(
  (ref) => waitGroups(
    ref.watch(customerBookProvider),
    ref.watch(ownShopProvider.select((s) => s.products)),
    ref.watch(nowProvider)(),
  ),
);

/// Yang perlu dikabari, untuk lencana di tab Pelanggan: raket yang sudah jadi
/// dan orang yang barangnya sudah ada.
final customersToTellProvider = Provider<({int services, int waits})>((ref) {
  final book = ref.watch(customerBookProvider);
  return (
    services: book.services.where((s) => s.stage == ServiceStage.jadi).length,
    waits: [
      for (final g in ref.watch(waitGroupsProvider))
        if (g.available) ...g.unnotified,
    ].length,
  );
});

/// Berapa orang menunggu tiap produk, dan berapa yang sudah bisa dikabari.
/// Untuk baris kuning di daftar produk.
final productWaitsProvider = Provider<Map<String, ({int count, bool ready})>>((
  ref,
) {
  final out = <String, ({int count, bool ready})>{};
  for (final g in ref.watch(waitGroupsProvider)) {
    final Product? p = g.product;
    final n = g.unnotified.length;
    if (p == null || n == 0) continue;
    final old = out[p.id];
    // Yang sudah bisa dikabari lebih penting daripada ukuran lain yang habis.
    if (old != null && old.ready && !g.available) continue;
    out[p.id] = old != null && old.ready == g.available
        ? (count: old.count + n, ready: old.ready)
        : (count: n, ready: g.available);
  }
  return out;
});
