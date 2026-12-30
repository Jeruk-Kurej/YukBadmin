import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/photo_upload.dart' show isLocalPhoto;
import '../../../core/data/supabase_config.dart';
import '../../gear/data/gear_models.dart';
import 'shop_offer.dart';
import '../../gear/data/supabase_gear_repository.dart'
    show productFromRow, shopFromRow;

/// Galat dari server yang pesannya boleh ditampilkan ke pengguna, misalnya
/// "Akun ini sudah punya toko."
class ShopBackendException implements Exception {
  const ShopBackendException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Toko partner milik pengguna di Supabase: tabel `shops` dan `products`.
/// Foto sudah harus berupa alamat web sebelum disimpan (lihat
/// [isLocalPhoto]); foto yang belum terunggah tidak dikirim.
abstract interface class ShopBackend {
  /// Mengajukan kerja sama: toko dibuat berstatus menunggu tinjauan.
  /// Mengembalikan id toko. Jam per hari, titik di peta, dan foto tidak ikut;
  /// ketiganya disimpan sesudahnya lewat [saveShop].
  Future<String> apply(Shop shop);

  /// Mengajukan ulang setelah ditolak.
  Future<void> resubmit();

  /// Penawaran untuk toko ini, terbaru dulu.
  Future<List<ShopOffer>> offers(String shopId);

  /// Pemilik menolak penawaran; pengajuan kembali ke admin.
  Future<void> declineOffer(String offerId);

  /// Memperpanjang paket yang sama. Mengembalikan id penawaran yang langsung
  /// bisa dibayar.
  Future<String> renewPlan(int months);

  /// Pemilik meminta ganti paket; [plan] null membatalkan permintaan.
  Future<void> requestPlanChange(ShopPlan? plan, {String? note});

  /// Admin: menolak pengajuan dengan alasan.
  Future<void> rejectShop(String shopId, String reason);

  /// Admin: mengirim penawaran hasil negosiasi.
  Future<void> sendOffer({
    required String shopId,
    required ShopPlan plan,
    required int months,
    int discount = 0,
    String? note,
    int? monthlyPrice,
    int? maxProducts,
  });

  /// Toko milik akun ini beserta produknya, atau null kalau belum punya.
  Future<(Shop, List<Product>)?> loadMine();

  Future<void> saveShop(Shop shop);
  Future<void> saveProduct(Product product);
  Future<void> deleteProduct(String productId);
}

String? _remote(String? path) => isLocalPhoto(path) ? null : path;

Map<String, Object?> shopToRow(Shop s) => {
  'name': s.name,
  'whatsapp': s.whatsapp,
  'address': s.address,
  'district': s.district,
  'hours': s.hours,
  if (s.openingHours != null) 'opening_hours': s.openingHours!.toJson(),
  'description': s.description,
  'maps_url': s.mapsUrl,
  // Toko lama yang belum memilih titiknya tidak menghapus titik di server.
  if (s.latitude != null) 'latitude': s.latitude,
  if (s.longitude != null) 'longitude': s.longitude,
  // Foto yang belum terunggah tidak menimpa foto di server.
  if (!isLocalPhoto(s.logoPath)) 'logo_url': s.logoPath,
  if (!isLocalPhoto(s.coverPath)) 'cover_url': s.coverPath,
};

Map<String, Object?> productToRow(Product p) {
  final photos = [for (final x in p.photoPaths) ?_remote(x)];
  return {
    'id': p.id,
    'shop_id': p.shopId,
    'name': p.name,
    'category': p.category.name,
    'price': p.price,
    'in_stock': p.inStock,
    'description': p.description,
    'racket_weight': p.racket?.weight.name,
    'racket_balance': p.racket?.balance.name,
    'racket_flex': p.racket?.flex.name,
    'shoe_sizes': p.shoeSizes,
    'string_type': p.stringType?.name,
    'photo_url': photos.firstOrNull,
    'photo_urls': photos,
  };
}

class SupabaseShopBackend implements ShopBackend {
  const SupabaseShopBackend(this.client);
  final SupabaseClient client;

  Never _fail(PostgrestException e) =>
      // Pesan dari fungsi server sudah berbahasa Indonesia.
      throw ShopBackendException(e.message);

  @override
  Future<String> apply(Shop shop) async {
    try {
      return await client.rpc<String>(
        'apply_partner',
        params: {
          'p_name': shop.name,
          'p_whatsapp': shop.whatsapp,
          'p_address': shop.address,
          'p_district': shop.district,
          'p_hours': shop.hours,
          'p_description': shop.description,
          'p_maps_url': shop.mapsUrl,
        },
      );
    } on PostgrestException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<void> resubmit() async {
    try {
      await client.rpc('resubmit_partner');
    } on PostgrestException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<List<ShopOffer>> offers(String shopId) async {
    final rows = await client
        .from('shop_offers')
        .select()
        .eq('shop_id', shopId)
        .order('created_at', ascending: false);
    return [for (final r in rows) shopOfferFromRow(r)];
  }

  @override
  Future<String> renewPlan(int months) async {
    try {
      return await client.rpc<String>(
        'renew_shop_plan',
        params: {'p_months': months},
      );
    } on PostgrestException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<void> requestPlanChange(ShopPlan? plan, {String? note}) async {
    try {
      await client.rpc(
        'request_plan_change',
        params: {'p_plan': plan?.name, 'p_note': note},
      );
    } on PostgrestException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<void> declineOffer(String offerId) async {
    try {
      await client.rpc('decline_offer', params: {'p_offer': offerId});
    } on PostgrestException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<void> rejectShop(String shopId, String reason) async {
    try {
      await client.rpc(
        'admin_reject_shop',
        params: {'p_shop': shopId, 'p_reason': reason},
      );
    } on PostgrestException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<void> sendOffer({
    required String shopId,
    required ShopPlan plan,
    required int months,
    int discount = 0,
    String? note,
    int? monthlyPrice,
    int? maxProducts,
  }) async {
    try {
      await client.rpc(
        'admin_send_offer',
        params: {
          'p_shop': shopId,
          'p_plan': plan.name,
          'p_months': months,
          'p_discount': discount,
          'p_note': note,
          'p_monthly_price': monthlyPrice,
          'p_max_products': maxProducts,
        },
      );
    } on PostgrestException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<(Shop, List<Product>)?> loadMine() async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) return null;
    final row = await client
        .from('shops')
        .select()
        .eq('owner_id', uid)
        .maybeSingle();
    if (row == null) return null;
    final shop = shopFromRow(row);
    final rows = await client
        .from('products')
        .select()
        .eq('shop_id', shop.id)
        // Yang terlama dulu, sama dengan urutan batas paket di server.
        .order('created_at')
        .order('id');
    return (shop, [for (final r in rows) productFromRow(r)]);
  }

  @override
  Future<void> saveShop(Shop shop) async {
    try {
      await client.from('shops').update(shopToRow(shop)).eq('id', shop.id);
    } on PostgrestException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<void> saveProduct(Product product) async {
    final row = productToRow(product);
    try {
      // Bukan upsert: server menghitungnya sebagai produk baru, jadi toko yang
      // pas di batas paket tidak bisa mengubah harga atau stok.
      final changed = await client
          .from('products')
          .update(row)
          .eq('id', product.id)
          .select('id');
      if (changed.isEmpty) await client.from('products').insert(row);
    } on PostgrestException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<void> deleteProduct(String productId) async {
    try {
      await client.from('products').delete().eq('id', productId);
    } on PostgrestException catch (e) {
      _fail(e);
    }
  }
}

/// Null di mode lokal: toko tersimpan di perangkat saja.
final shopBackendProvider = Provider<ShopBackend?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : SupabaseShopBackend(client);
});
