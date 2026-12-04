import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/local_store.dart';
import '../../../core/data/photo_upload.dart';
import '../../../core/data/supabase_config.dart';
import '../../manage/state/manage_providers.dart'
    show SyncStatus, SyncStatusNotifier, nowProvider;
import '../../pb/state/providers.dart' show accountCacheKey, sessionProvider;
import '../../shop/data/shop_backend.dart';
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
  const OwnShopState({this.shop, this.products = const []});

  final Shop? shop;
  final List<Product> products;

  bool get hasShop => shop != null;
}

/// Toko milik pengguna. Selalu disimpan di perangkat (cache). Kalau
/// [shopBackendProvider] ada (mode Supabase), setiap perubahan juga dikirim
/// ke server: foto diunggah dulu ke `toko-media/<id toko>/`, lalu baris toko
/// dan produk disimpan. Yang gagal dicoba lagi pada perubahan berikutnya.
class OwnShopNotifier extends Notifier<OwnShopState> {
  var _seq = 0;
  final _dirtyProducts = <String>{};
  final _deletedProducts = <String>{};
  var _shopDirty = false;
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
              },
      ),
    );
    final restored = readCached(store, key, (json) {
      final m = json! as Map<String, Object?>;
      return OwnShopState(
        shop: shopFromJson(m['shop']),
        products: [for (final p in m['products']! as List) productFromJson(p)],
      );
    }, const OwnShopState());
    _seq = maxIdSeq(restored.products.map((p) => p.id));
    final backend = ref.watch(shopBackendProvider);
    final signedIn = ref.watch(sessionProvider.select((s) => s != null));
    if (backend != null && signedIn) Future.microtask(reloadFromServer);
    return restored;
  }

  /// Mengambil toko dari server (sumber utama di mode Supabase), misalnya
  /// saat app dibuka atau setelah membayar langganan.
  Future<void> reloadFromServer() async {
    final backend = _backend;
    if (backend == null || _pendingChanges) return;
    try {
      final remote = await backend.loadMine();
      if (!ref.mounted || _pendingChanges) return;
      state = remote == null
          ? const OwnShopState()
          : OwnShopState(shop: remote.$1, products: remote.$2);
    } on Exception {
      // Tetap memakai cache di perangkat.
    }
  }

  bool get _pendingChanges =>
      _shopDirty || _dirtyProducts.isNotEmpty || _deletedProducts.isNotEmpty;

  /// Mendaftarkan toko. Mode Supabase memakai kode undangan dan
  /// redeem_partner_invite (galat dilempar sebagai [ShopBackendException]);
  /// mode lokal langsung tersimpan.
  Future<void> register(Shop shop, {String code = ''}) async {
    final backend = _backend;
    if (backend == null) {
      state = OwnShopState(shop: shop);
      return;
    }
    final id = await backend.redeem(code, shop);
    if (!ref.mounted) return;
    state = OwnShopState(shop: shop.copyWith(id: id));
    // Logo dan sampul diunggah, lalu disimpan ke baris toko.
    if (isLocalPhoto(shop.logoPath) || isLocalPhoto(shop.coverPath)) {
      _shopDirty = true;
      unawaited(_flush());
    }
  }

  /// Mengganti profil toko. Langganan dan status turun tetap dari data
  /// sebelumnya (formulir profil tidak memuatnya).
  void updateShop(Shop shop) {
    state = OwnShopState(
      shop: shop.copyWith(
        subscribedUntil: state.shop?.subscribedUntil,
        hidden: state.shop?.hidden,
      ),
      products: state.products,
    );
    _shopDirty = true;
    unawaited(_flush());
  }

  /// Setelah membayar langganan demo: aktif 30 hari dari sekarang, atau dari
  /// akhir langganan yang masih berjalan. Dengan Midtrans, server yang
  /// memperpanjang ([reloadFromServer]).
  void extendSubscription(DateTime now) {
    final shop = state.shop;
    if (shop == null) return;
    final until = shop.subscribedUntil;
    final base = until != null && until.isAfter(now) ? until : now;
    state = OwnShopState(
      shop: shop.copyWith(subscribedUntil: base.add(subscriptionPeriod)),
      products: state.products,
    );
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
    state = OwnShopState(
      shop: state.shop,
      products: exists
          ? [for (final p in state.products) p.id == saved.id ? saved : p]
          : [...state.products, saved],
    );
    _dirtyProducts.add(saved.id);
    unawaited(_flush());
    return saved;
  }

  void setStock(String productId, bool inStock) {
    state = OwnShopState(
      shop: state.shop,
      products: [
        for (final p in state.products)
          p.id == productId ? p.copyWith(inStock: inStock) : p,
      ],
    );
    _dirtyProducts.add(productId);
    unawaited(_flush());
  }

  void removeProduct(String productId) {
    state = OwnShopState(
      shop: state.shop,
      products: state.products.where((p) => p.id != productId).toList(),
    );
    _dirtyProducts.remove(productId);
    _deletedProducts.add(productId);
    unawaited(_flush());
  }

  void clear() => state = const OwnShopState();

  /// Mengunggah foto lalu mengirim perubahan ke server, berurutan.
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
    status.set(SyncStatus.mengirim);
    try {
      do {
        _again = false;
        await _uploadPhotos(uploader);
        final shop = state.shop;
        if (!ref.mounted || shop == null) return;
        if (_shopDirty) {
          await backend.saveShop(shop);
          _shopDirty = false;
        }
        for (final id in [..._deletedProducts]) {
          await backend.deleteProduct(id);
          _deletedProducts.remove(id);
        }
        for (final id in [..._dirtyProducts]) {
          final p = state.products.where((x) => x.id == id).firstOrNull;
          if (p != null) await backend.saveProduct(p);
          _dirtyProducts.remove(id);
        }
      } while (_again && ref.mounted);
      if (ref.mounted) status.set(SyncStatus.tersimpan);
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
    state = OwnShopState(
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

final ownShopProvider = NotifierProvider<OwnShopNotifier, OwnShopState>(
  OwnShopNotifier.new,
);

/// Satu kali bayar langganan toko.
const subscriptionPeriod = Duration(days: 30);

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

/// Toko yang tampil ke pemain: langganan aktif dan tidak diturunkan.
final shopsProvider = FutureProvider<List<Shop>>((ref) async {
  final now = ref.watch(nowProvider)();
  final all = await ref.watch(allShopsProvider.future);
  return all.where((s) => s.isListed(now)).toList();
});

/// Produk yang tampil ke pemain: hanya dari toko di [shopsProvider].
final productsProvider = FutureProvider<List<Product>>((ref) async {
  final ids = {for (final s in await ref.watch(shopsProvider.future)) s.id};
  final all = await ref.watch(allProductsProvider.future);
  return all.where((p) => ids.contains(p.shopId)).toList();
});

/// Toko yang boleh dibuka di Detail toko: yang tampil ke pemain, ditambah
/// toko milik sendiri (pratinjau) walau belum berlangganan.
bool _canOpenShop(Ref ref, Shop s) =>
    s.isListed(ref.watch(nowProvider)()) ||
    s.id == ref.watch(ownShopProvider.select((o) => o.shop?.id));

final shopByIdProvider = Provider.family<AsyncValue<Shop?>, String>(
  (ref, id) => ref
      .watch(allShopsProvider)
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
  return ref.watch(allProductsProvider).whenData((list) {
    final p = list.where((p) => p.id == id).firstOrNull;
    if (p == null) return null;
    final shop = shops.value?.where((s) => s.id == p.shopId).firstOrNull;
    return shop != null && _canOpenShop(ref, shop) ? p : null;
  });
});
