import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/load_state.dart';
import '../../../core/data/local_store.dart';
import '../../../core/data/photo_upload.dart';
import '../../../core/data/supabase_config.dart';
import '../../manage/state/manage_providers.dart'
    show SyncStatus, SyncStatusNotifier, nowProvider;
import '../../pb/state/providers.dart' show accountCacheKey, sessionProvider;
import '../../shop/data/shop_backend.dart';
import '../../shop/data/shop_offer.dart';
import '../data/gear_codec.dart';
import '../data/gear_models.dart';
import '../data/gear_repository.dart';
import '../data/supabase_gear_repository.dart';

/// Toko dan produk dari Supabase kalau dikonfigurasi, kalau tidak dari data
/// contoh.
final gearRepositoryProvider = Provider<GearRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null
      ? SeedGearRepository(now: ref.watch(nowProvider))
      : SupabaseGearRepository(client);
});

/// Toko milik pengguna (peran toko partner) beserta produknya.
class OwnShopState {
  const OwnShopState({
    this.shop,
    this.products = const [],
    this.offers = const [],
    this.loading = false,
  });

  final Shop? shop;
  final List<Product> products;

  /// Penawaran kerja sama dari admin, terbaru dulu.
  final List<ShopOffer> offers;

  /// Sedang mengambil toko dari server dan belum ada cache di perangkat.
  final bool loading;

  bool get hasShop => shop != null;

  /// Penawaran yang menunggu dibayar, kalau ada.
  ShopOffer? get openOffer =>
      offers.where((o) => o.status == OfferStatus.dikirim).firstOrNull;

  /// Penawaran dari tim YukBadmin yang masih bisa dibayar. Perpanjangan yang
  /// dimulai toko sendiri tidak ikut.
  ShopOffer? teamOffer(DateTime now) => switch (openOffer) {
    final o? when !o.selfRenewal && o.isPayable(now) => o,
    _ => null,
  };

  OwnShopState copyWith({
    Shop? shop,
    List<Product>? products,
    List<ShopOffer>? offers,
    bool? loading,
  }) => OwnShopState(
    shop: shop ?? this.shop,
    products: products ?? this.products,
    offers: offers ?? this.offers,
    loading: loading ?? this.loading,
  );
}

/// Toko milik pengguna. Selalu disimpan di perangkat (cache). Kalau
/// [shopBackendProvider] ada (mode Supabase), setiap perubahan juga dikirim
/// ke server: foto diunggah dulu ke `toko-media/<id toko>/`, lalu baris toko
/// dan produk disimpan. Yang gagal dicoba lagi pada perubahan berikutnya dan
/// tidak menahan perubahan lain.
class OwnShopNotifier extends Notifier<OwnShopState> {
  var _seq = 0;
  final _dirtyProducts = <String>{};
  final _deletedProducts = <String>{};
  var _shopDirty = false;

  /// Bertambah tiap ada yang terkirim, untuk mengenali data server yang basi.
  var _sent = 0;
  var _flushing = false;
  var _again = false;

  ShopBackend? get _backend => ref.read(shopBackendProvider);

  @override
  OwnShopState build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.ownShop);
    listenSelf(
      (_, next) => writeCached(
        store,
        key,
        next.shop == null
            ? null
            : {
                'shop': shopToJson(next.shop!),
                'products': [for (final p in next.products) productToJson(p)],
                'offers': [for (final o in next.offers) shopOfferToJson(o)],
              },
      ),
    );
    final restored = readCached(store, key, (json) {
      final m = json! as Map<String, Object?>;
      return OwnShopState(
        shop: shopFromJson(m['shop']),
        products: [for (final p in m['products']! as List) productFromJson(p)],
        offers: [
          for (final o in (m['offers'] as List?) ?? const [])
            shopOfferFromJson(o),
        ],
      );
    }, const OwnShopState());
    _seq = maxIdSeq(restored.products.map((p) => p.id));
    final backend = ref.watch(shopBackendProvider);
    // Dengan server, toko yang masa batalnya habis dihapus di sana.
    if (backend == null &&
        restored.shop?.deleteAt?.isAfter(ref.read(nowProvider)()) == false) {
      return const OwnShopState();
    }
    final signedIn = ref.watch(sessionProvider.select((s) => s != null));
    if (backend != null && signedIn) Future.microtask(reloadFromServer);
    return restored;
  }

  /// Mengambil toko dari server (sumber utama di mode Supabase), misalnya
  /// saat app dibuka atau setelah membayar langganan.
  Future<void> reloadFromServer() async {
    final backend = _backend;
    if (backend == null) return;
    if (state.shop == null) state = state.copyWith(loading: true);
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        final sent = _sent;
        final remote = await backend.loadMine();
        if (!ref.mounted) return;
        if (remote == null) {
          if (!_pendingChanges) state = const OwnShopState();
          return;
        }
        final offers = await backend.offers(remote.$1.id);
        if (!ref.mounted) return;
        // Ada yang terkirim selagi mengunduh: hasil unduhannya sudah basi.
        if (sent != _sent) continue;
        state = OwnShopState(
          shop: _withLocalEdits(remote.$1),
          products: _withLocalProducts(remote.$2),
          offers: offers,
        );
        break;
      }
      if (_pendingChanges) unawaited(_flush());
    } on Exception {
      // Tetap memakai cache di perangkat.
    } finally {
      if (ref.mounted && state.loading) state = state.copyWith(loading: false);
    }
  }

  /// Toko dari server dengan isian profil yang belum terkirim. Status, batas
  /// produk, dan masa berlaku selalu dari server.
  Shop _withLocalEdits(Shop remote) {
    final local = state.shop;
    if (!_shopDirty || local == null) return remote;
    return _keepStatus(local, remote);
  }

  /// Produk dari server, dengan yang belum terkirim tetap versi HP ini.
  List<Product> _withLocalProducts(List<Product> remote) {
    final waiting = {
      for (final p in state.products)
        if (_dirtyProducts.contains(p.id)) p.id: p,
    };
    return [
      for (final p in remote)
        if (!_deletedProducts.contains(p.id)) waiting.remove(p.id) ?? p,
      ...waiting.values,
    ];
  }

  /// [shop] dengan status kerja sama dari [from], yang tidak diatur lewat
  /// formulir profil.
  static Shop _keepStatus(Shop shop, Shop? from) => shop
      .copyWith(
        clearPlanRequest: true,
        clearReviewNote: true,
        clearDeleteAt: true,
      )
      .copyWith(
        subscribedUntil: from?.subscribedUntil,
        hidden: from?.hidden,
        status: from?.status,
        reviewNote: from?.reviewNote,
        reviewedAt: from?.reviewedAt,
        maxProducts: from?.maxProducts,
        planRequest: from?.planRequest,
        planRequestNote: from?.planRequestNote,
        planRequestedAt: from?.planRequestedAt,
        deleteAt: from?.deleteAt,
      );

  bool get _pendingChanges =>
      _shopDirty || _dirtyProducts.isNotEmpty || _deletedProducts.isNotEmpty;

  /// Mengajukan kerja sama. Toko berstatus menunggu tinjauan; produk boleh
  /// diisi tetapi belum tampil ke pemain. Mode Supabase memakai
  /// apply_partner (galat dilempar sebagai [ShopBackendException]).
  Future<void> register(Shop shop) async {
    final pending = shop.copyWith(
      status: ShopStatus.menungguTinjauan,
      maxProducts: 0,
      clearReviewNote: true,
    );
    final backend = _backend;
    if (backend == null) {
      state = OwnShopState(shop: pending);
      return;
    }
    final id = await backend.apply(pending);
    if (!ref.mounted) return;
    state = OwnShopState(shop: pending.copyWith(id: id));
    // Jam per hari, titik di peta, logo, dan sampul disimpan setelah tokonya
    // ada. Kalau ini gagal, pengajuannya tetap terkirim.
    if (shop.openingHours != null ||
        shop.latitude != null ||
        isLocalPhoto(shop.logoPath) ||
        isLocalPhoto(shop.coverPath)) {
      _shopDirty = true;
      unawaited(_flush());
    }
  }

  /// Menandai toko sedang dihapus, atau batal dihapus kalau [at] null.
  void setClosing(DateTime? at) => state = state.copyWith(
    shop: state.shop?.copyWith(deleteAt: at, clearDeleteAt: at == null),
  );

  /// Mengajukan ulang setelah pengajuan ditolak.
  Future<void> resubmit() async {
    final shop = state.shop;
    if (shop == null) return;
    await _backend?.resubmit();
    if (!ref.mounted) return;
    state = state.copyWith(
      shop: shop.copyWith(
        status: ShopStatus.menungguTinjauan,
        clearReviewNote: true,
      ),
    );
  }

  /// Menolak penawaran; pengajuan kembali ke admin untuk dibicarakan lagi.
  Future<void> declineOffer(ShopOffer offer) async {
    await _backend?.declineOffer(offer.id);
    if (!ref.mounted) return;
    state = state.copyWith(
      shop: state.shop?.copyWith(status: ShopStatus.menungguTinjauan),
      offers: [
        for (final o in state.offers)
          o.id == offer.id ? o.copyWith(status: OfferStatus.ditolak) : o,
      ],
    );
  }

  /// Setelah membayar penawaran di mode demo: toko aktif sesuai penawaran.
  /// Dengan Midtrans, server yang mengaktifkan ([reloadFromServer]).
  void activateOffer(ShopOffer offer, DateTime now) {
    final shop = state.shop;
    if (shop == null) return;
    final until = shop.subscribedUntil;
    final base = until != null && until.isAfter(now) ? until : now;
    state = state.copyWith(
      shop: shop.copyWith(
        status: ShopStatus.aktif,
        maxProducts: offer.maxProducts,
        clearReviewNote: true,
        subscribedUntil: DateTime(
          base.year,
          base.month + offer.months,
          base.day,
          base.hour,
          base.minute,
        ),
      ),
      offers: [
        for (final o in state.offers)
          o.id == offer.id
              ? o.copyWith(status: OfferStatus.lunas, paidAt: now)
              : o,
      ],
    );
  }

  /// Memperpanjang paket yang sama selama [months] bulan. Mengembalikan
  /// penawaran yang siap dibayar.
  Future<ShopOffer> renewPlan(int months) async {
    final backend = _backend;
    final shop = state.shop!;
    if (backend != null) {
      final id = await backend.renewPlan(months);
      final offers = await backend.offers(shop.id);
      if (ref.mounted) state = state.copyWith(offers: offers);
      return offers.firstWhere((o) => o.id == id);
    }
    final plan = renewablePlan(state.offers)!;
    final now = ref.read(nowProvider)();
    final offer = ShopOffer(
      id: 'perpanjang-${now.microsecondsSinceEpoch}',
      shopId: shop.id,
      plan: plan,
      monthlyPrice: plan.monthlyPrice,
      maxProducts: plan.maxProducts,
      months: months,
      discount: 0,
      total: offerTotal(plan.monthlyPrice, months, 0),
      createdAt: now,
      selfRenewal: true,
    );
    state = state.copyWith(
      offers: [
        offer,
        for (final o in state.offers)
          o.status == OfferStatus.dikirim
              ? o.copyWith(status: OfferStatus.diganti)
              : o,
      ],
    );
    return offer;
  }

  /// Mode lokal: admin di HP yang sama menolak pengajuan toko ini.
  void localReject(String reason) {
    state = state.copyWith(
      shop: state.shop?.copyWith(
        status: ShopStatus.ditolak,
        reviewNote: reason,
        reviewedAt: ref.read(nowProvider)(),
        clearPlanRequest: true,
      ),
      offers: [
        for (final o in state.offers)
          o.status == OfferStatus.dikirim
              ? o.copyWith(status: OfferStatus.diganti)
              : o,
      ],
    );
  }

  /// Meminta ganti paket ke tim YukBadmin; [plan] null membatalkan
  /// permintaan. Admin menanggapinya dengan penawaran.
  Future<void> requestPlanChange(ShopPlan? plan, {String? note}) async {
    final shop = state.shop;
    if (shop == null) return;
    if (plan != null && (shop.status == ShopStatus.ditolak || shop.hidden)) {
      return;
    }
    final trimmed = note?.trim();
    final cleanNote = trimmed == null || trimmed.isEmpty ? null : trimmed;
    await _backend?.requestPlanChange(plan, note: cleanNote);
    if (!ref.mounted) return;
    state = state.copyWith(
      shop: plan == null
          ? shop.copyWith(clearPlanRequest: true)
          : shop
                .copyWith(clearPlanRequest: true)
                .copyWith(
                  planRequest: plan,
                  planRequestNote: cleanNote,
                  planRequestedAt: ref.read(nowProvider)(),
                ),
    );
  }

  /// Mode lokal: admin di HP yang sama mengirim penawaran untuk toko ini.
  /// Permintaan ganti paket dianggap sudah ditanggapi.
  void localSendOffer(ShopOffer offer, DateTime now) {
    final shop = state.shop!.copyWith(clearPlanRequest: true);
    state = state.copyWith(
      shop: shop.status == ShopStatus.aktif
          ? shop
          : shop.copyWith(status: ShopStatus.ditawari, clearReviewNote: true),
      offers: [
        offer,
        for (final o in state.offers)
          o.status == OfferStatus.dikirim
              ? o.copyWith(status: OfferStatus.diganti)
              : o,
      ],
    );
    if (offer.total == 0) activateOffer(offer, now);
  }

  /// Mengganti profil toko. Langganan dan status turun tetap dari data
  /// sebelumnya (formulir profil tidak memuatnya).
  void updateShop(Shop shop) {
    state = state.copyWith(shop: _keepStatus(shop, state.shop));
    _shopDirty = true;
    unawaited(_flush());
  }

  String _newProductId() {
    if (_backend == null) return 'pm-${++_seq}';
    // Id dibuat di HP supaya produk bisa langsung dipakai dan disimpan ulang
    // ke server tanpa menunggu.
    final r = Random.secure();
    final hex = [
      for (var i = 0; i < 16; i++)
        r.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    return 'produk-$hex';
  }

  Product saveProduct(Product product) {
    final exists = state.products.any((p) => p.id == product.id);
    final saved = exists
        ? product
        : product.copyWith(id: _newProductId()).withShop(state.shop!.id);
    state = state.copyWith(
      products: exists
          ? [for (final p in state.products) p.id == saved.id ? saved : p]
          : [...state.products, saved],
    );
    _dirtyProducts.add(saved.id);
    unawaited(_flush());
    return saved;
  }

  void setStock(String productId, bool inStock) {
    state = state.copyWith(
      products: [
        for (final p in state.products)
          p.id == productId ? p.copyWith(inStock: inStock) : p,
      ],
    );
    _dirtyProducts.add(productId);
    unawaited(_flush());
  }

  void removeProduct(String productId) {
    state = state.copyWith(
      products: state.products.where((p) => p.id != productId).toList(),
    );
    _dirtyProducts.remove(productId);
    _deletedProducts.add(productId);
    unawaited(_flush());
  }

  void clear() => state = const OwnShopState();

  /// Mengirim lagi yang tertunda atau tadi ditolak.
  void retry() => unawaited(_flush());

  /// Mengunggah foto lalu mengirim perubahan ke server, berurutan. Yang
  /// ditolak server dilewati supaya tidak menahan yang lain.
  Future<void> _flush() async {
    final backend = _backend;
    final uploader = ref.read(photoUploaderProvider);
    if (backend == null || uploader == null || state.shop == null) return;
    if (_flushing) {
      _again = true;
      return;
    }
    _flushing = true;
    final status = ref.read(shopSyncStatusProvider.notifier);
    final error = ref.read(shopSyncErrorProvider.notifier);
    status.set(SyncStatus.mengirim);
    String? rejected;
    Future<void> send(
      Future<void> Function() save,
      void Function() done,
    ) async {
      try {
        await save();
        done();
        _sent++;
      } on ShopBackendException catch (e) {
        rejected ??= e.message;
      }
    }

    try {
      do {
        _again = false;
        rejected = null;
        await _uploadPhotos(uploader);
        final shop = state.shop;
        if (!ref.mounted || shop == null) return;
        if (_shopDirty) {
          await send(() => backend.saveShop(shop), () {
            // Diubah lagi selagi mengirim: dikirim sekali lagi.
            if (!_again) _shopDirty = false;
          });
        }
        // Yang dihapus lebih dulu, supaya tempatnya bisa dipakai produk baru.
        for (final id in [..._deletedProducts]) {
          await send(
            () => backend.deleteProduct(id),
            () => _deletedProducts.remove(id),
          );
        }
        for (final id in [..._dirtyProducts]) {
          final p = state.products.where((x) => x.id == id).firstOrNull;
          if (p == null) {
            _dirtyProducts.remove(id);
            continue;
          }
          await send(() => backend.saveProduct(p), () {
            if (!_again) _dirtyProducts.remove(id);
          });
        }
      } while (_again && ref.mounted);
      if (!ref.mounted) return;
      error.set(rejected);
      status.set(rejected == null ? SyncStatus.tersimpan : SyncStatus.ditolak);
    } on Object {
      if (ref.mounted) status.set(SyncStatus.tertunda);
    } finally {
      _flushing = false;
    }
  }

  /// Foto toko dan produk yang masih di HP diunggah, lalu path-nya diganti
  /// alamat web.
  Future<void> _uploadPhotos(PhotoUploader uploader) async {
    final shop = state.shop!;
    Future<String> up(String local) => uploader.upload(
      bucket: 'toko-media',
      folder: shop.id,
      localPath: local,
    );
    var next = shop;
    if (isLocalPhoto(shop.logoPath)) {
      next = next.copyWith(logoPath: await up(shop.logoPath!));
      _shopDirty = true;
    }
    if (isLocalPhoto(shop.coverPath)) {
      next = next.copyWith(coverPath: await up(shop.coverPath!));
      _shopDirty = true;
    }
    final products = <Product>[];
    for (final p in state.products) {
      if (!p.photoPaths.any(isLocalPhoto)) {
        products.add(p);
        continue;
      }
      products.add(
        p.copyWith(
          photoPaths: [
            for (final x in p.photoPaths) isLocalPhoto(x) ? await up(x) : x,
          ],
        ),
      );
      _dirtyProducts.add(p.id);
    }
    if (!ref.mounted) return;
    // Perubahan yang masuk selama mengunggah tetap dipakai; hanya path foto
    // yang diganti.
    final byId = {for (final p in products) p.id: p};
    state = state.copyWith(
      shop: state.shop?.copyWith(
        logoPath: next.logoPath,
        coverPath: next.coverPath,
      ),
      products: [
        for (final p in state.products)
          byId[p.id] != null && p.photoPaths.any(isLocalPhoto)
              ? p.copyWith(photoPaths: byId[p.id]!.photoPaths)
              : p,
      ],
    );
  }
}

final shopSyncStatusProvider = NotifierProvider<SyncStatusNotifier, SyncStatus>(
  SyncStatusNotifier.new,
);

/// Alasan server menolak perubahan toko, atau null kalau tidak ada.
class ShopSyncErrorNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? error) => state = error;
}

final shopSyncErrorProvider = NotifierProvider<ShopSyncErrorNotifier, String?>(
  ShopSyncErrorNotifier.new,
);

final ownShopProvider = NotifierProvider<OwnShopNotifier, OwnShopState>(
  OwnShopNotifier.new,
);

/// Toko yang diturunkan admin di mode lokal. Dengan Supabase, status turun
/// disimpan di kolom `shops.hidden`.
class HiddenShopsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final store = ref.watch(localStoreProvider);
    listenSelf(
      (_, next) => writeCached(store, CacheKeys.hiddenShops, [...next]),
    );
    return readCached<Set<String>>(
      store,
      CacheKeys.hiddenShops,
      (json) => {for (final id in json! as List) id as String},
      const {},
    );
  }

  Future<void> setHidden(String shopId, bool hidden) async {
    final client = ref.read(supabaseClientProvider);
    if (client != null) {
      await client.from('shops').update({'hidden': hidden}).eq('id', shopId);
      ref.invalidate(allShopsProvider);
      return;
    }
    state = hidden ? {...state, shopId} : ({...state}..remove(shopId));
  }
}

final hiddenShopsProvider = NotifierProvider<HiddenShopsNotifier, Set<String>>(
  HiddenShopsNotifier.new,
);

/// Semua toko, termasuk toko milik pengguna dan toko yang tidak aktif.
/// Untuk admin; pemain memakai [shopsProvider].
final allShopsProvider = FutureProvider<List<Shop>>((ref) async {
  final own = ref.watch(ownShopProvider.select((s) => s.shop));
  final hiddenIds = ref.watch(hiddenShopsProvider);
  final list = await ref.watch(gearRepositoryProvider).fetchShops();
  // Di mode Supabase toko sendiri juga ada di daftar server; versi di HP
  // dipakai karena bisa lebih baru.
  return [
    for (final s in [...list.where((x) => x.id != own?.id), ?own])
      hiddenIds.contains(s.id) ? s.copyWith(hidden: true) : s,
  ];
});

/// Semua produk, termasuk produk toko yang tidak aktif.
final allProductsProvider = FutureProvider<List<Product>>((ref) async {
  final own = ref.watch(ownShopProvider.select((s) => s.products));
  final list = await ref.watch(gearRepositoryProvider).fetchProducts();
  final ownIds = {for (final p in own) p.id};
  return [...list.where((p) => !ownIds.contains(p.id)), ...own];
});

/// "Coba lagi" untuk toko dan produk. Keduanya diambil terpisah dan daftar
/// lain diturunkan dari sini, jadi keduanya dimuat ulang.
void reloadGear(WidgetRef ref) {
  ref.invalidate(allShopsProvider);
  ref.invalidate(allProductsProvider);
}

/// Toko yang tampil ke pemain: langganan aktif dan tidak diturunkan.
final shopsProvider = FutureProvider<List<Shop>>((ref) async {
  final now = ref.watch(nowProvider)();
  final all = await ref.watch(allShopsProvider.future);
  return all.where((s) => s.isListed(now)).toList();
});

/// Produk yang tampil ke pemain: hanya dari toko di [shopsProvider], paling
/// banyak sebatas paket tokonya (produk terlama dulu, sama dengan server).
final productsProvider = FutureProvider<List<Product>>((ref) async {
  final limits = {
    for (final s in await ref.watch(shopsProvider.future)) s.id: s.maxProducts,
  };
  final all = await ref.watch(allProductsProvider.future);
  final used = <String, int>{};
  return [
    for (final p in all)
      if (limits[p.shopId] case final limit?)
        if ((used[p.shopId] = (used[p.shopId] ?? 0) + 1) <= limit) p,
  ];
});

/// Toko yang boleh dibuka di Detail toko: yang tampil ke pemain, ditambah
/// toko milik sendiri (pratinjau) walau belum berlangganan.
bool _canOpenShop(Ref ref, Shop s) =>
    s.isListed(ref.watch(nowProvider)()) ||
    s.id == ref.watch(ownShopProvider.select((o) => o.shop?.id));

final shopByIdProvider = Provider.family<AsyncValue<Shop?>, String>(
  (ref, id) => ref
      .watch(allShopsProvider)
      .orFailed
      .whenData(
        (list) =>
            list.where((s) => s.id == id && _canOpenShop(ref, s)).firstOrNull,
      ),
);

final productByIdProvider = Provider.family<AsyncValue<Product?>, String>((
  ref,
  id,
) {
  final shops = ref.watch(allShopsProvider);
  return ref.watch(allProductsProvider).orFailed.whenData((list) {
    final p = list.where((p) => p.id == id).firstOrNull;
    if (p == null) return null;
    final shop = shops.value?.where((s) => s.id == p.shopId).firstOrNull;
    return shop != null && _canOpenShop(ref, shop) ? p : null;
  });
});
