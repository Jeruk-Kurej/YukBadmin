import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/photo_upload.dart' show isLocalPhoto;
import '../../../core/data/supabase_config.dart';
import '../../gear/data/gear_models.dart';
import '../../gear/data/supabase_gear_repository.dart'
    show productFromRow, shopFromRow;

/// Galat dari server yang pesannya boleh ditampilkan ke pengguna, misalnya
/// "Kode undangan tidak dikenal atau sudah dipakai."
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
  /// Mendaftarkan toko lewat kode undangan. Mengembalikan id toko.
  Future<String> redeem(String code, Shop shop);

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
  'description': s.description,
  'maps_url': s.mapsUrl,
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

  @override
  Future<String> redeem(String code, Shop shop) async {
    try {
      final id = await client.rpc<String>(
        'redeem_partner_invite',
        params: {
          'p_code': code,
          'p_name': shop.name,
          'p_whatsapp': shop.whatsapp,
          'p_address': shop.address,
          'p_district': shop.district,
          'p_hours': shop.hours,
          'p_description': shop.description,
          'p_maps_url': shop.mapsUrl,
        },
      );
      return id;
    } on PostgrestException catch (e) {
      // Pesan dari fungsi redeem_partner_invite sudah berbahasa Indonesia.
      throw ShopBackendException(e.message);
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
        .order('name');
    return (shop, [for (final r in rows) productFromRow(r)]);
  }

  @override
  Future<void> saveShop(Shop shop) =>
      client.from('shops').update(shopToRow(shop)).eq('id', shop.id);

  @override
  Future<void> saveProduct(Product product) =>
      client.from('products').upsert(productToRow(product));

  @override
  Future<void> deleteProduct(String productId) =>
      client.from('products').delete().eq('id', productId);
}

/// Null di mode lokal: toko tersimpan di perangkat saja.
final shopBackendProvider = Provider<ShopBackend?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : SupabaseShopBackend(client);
});
