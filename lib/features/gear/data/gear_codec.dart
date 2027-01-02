import '../../shop/data/shop_offer.dart' show ShopPlan;
import 'gear_models.dart';

/// Konversi toko dan produk ke dan dari JSON untuk cache lokal.

Map<String, Object?> shopToJson(Shop s) => {
  'id': s.id,
  'name': s.name,
  'address': s.address,
  'district': s.district,
  'whatsapp': s.whatsapp,
  'hours': s.hours,
  'openingHours': s.openingHours?.toJson(),
  'description': s.description,
  'mapsUrl': s.mapsUrl,
  'latitude': s.latitude,
  'longitude': s.longitude,
  'logoPath': s.logoPath,
  'coverPath': s.coverPath,
  'subscribedUntil': s.subscribedUntil?.toIso8601String(),
  'hidden': s.hidden,
  'status': s.status.db,
  'reviewNote': s.reviewNote,
  'reviewedAt': s.reviewedAt?.toIso8601String(),
  'maxProducts': s.maxProducts,
  'planRequest': s.planRequest?.name,
  'planRequestNote': s.planRequestNote,
  'planRequestedAt': s.planRequestedAt?.toIso8601String(),
  'deleteAt': s.deleteAt?.toIso8601String(),
};

Shop shopFromJson(Object? json) {
  final m = json! as Map<String, Object?>;
  return Shop(
    id: m['id']! as String,
    name: m['name']! as String,
    address: m['address']! as String,
    district: m['district']! as String,
    whatsapp: m['whatsapp']! as String,
    hours: m['hours']! as String,
    openingHours: m['openingHours'] == null
        ? null
        : OpeningHours.fromJson(m['openingHours']),
    description: m['description']! as String,
    mapsUrl: m['mapsUrl'] as String?,
    latitude: (m['latitude'] as num?)?.toDouble(),
    longitude: (m['longitude'] as num?)?.toDouble(),
    logoPath: m['logoPath'] as String?,
    coverPath: m['coverPath'] as String?,
    subscribedUntil: m['subscribedUntil'] == null
        ? null
        : DateTime.parse(m['subscribedUntil']! as String),
    hidden: (m['hidden'] as bool?) ?? false,
    status: ShopStatus.fromDb(m['status'] as String?),
    reviewNote: m['reviewNote'] as String?,
    reviewedAt: m['reviewedAt'] == null
        ? null
        : DateTime.parse(m['reviewedAt']! as String),
    maxProducts: (m['maxProducts'] as int?) ?? 25,
    planRequest: shopPlanRequestFrom(m['planRequest']),
    planRequestNote: m['planRequestNote'] as String?,
    planRequestedAt: m['planRequestedAt'] == null
        ? null
        : DateTime.parse(m['planRequestedAt']! as String),
    deleteAt: m['deleteAt'] == null
        ? null
        : DateTime.parse(m['deleteAt']! as String),
  );
}

/// Paket yang boleh diminta toko; nilai lain (termasuk khusus) diabaikan.
ShopPlan? shopPlanRequestFrom(Object? v) => switch (v) {
  'basic' => ShopPlan.basic,
  'plus' => ShopPlan.plus,
  'pro' => ShopPlan.pro,
  _ => null,
};

Map<String, Object?> productToJson(Product p) => {
  'id': p.id,
  'shopId': p.shopId,
  'name': p.name,
  'category': p.category.name,
  'price': p.price,
  'inStock': p.inStock,
  'description': p.description,
  'racket': p.racket == null
      ? null
      : {
          'weight': p.racket!.weight.name,
          'balance': p.racket!.balance.name,
          'flex': p.racket!.flex.name,
        },
  'shoeSizes': p.shoeSizes,
  'stringType': p.stringType?.name,
  'photoPaths': p.photoPaths,
};

Product productFromJson(Object? json) {
  final m = json! as Map<String, Object?>;
  final racket = m['racket'] as Map<String, Object?>?;
  final stringType = m['stringType'] as String?;
  return Product(
    id: m['id']! as String,
    shopId: m['shopId']! as String,
    name: m['name']! as String,
    category: GearCategory.values.byName(m['category']! as String),
    price: m['price']! as int,
    inStock: m['inStock']! as bool,
    description: m['description']! as String,
    racket: racket == null
        ? null
        : RacketSpec(
            weight: RacketWeight.values.byName(racket['weight']! as String),
            balance: RacketBalance.values.byName(racket['balance']! as String),
            flex: RacketFlex.values.byName(racket['flex']! as String),
          ),
    shoeSizes: [for (final s in m['shoeSizes']! as List) s as int],
    stringType: stringType == null
        ? null
        : StringType.values.byName(stringType),
    // Versi lama menyimpan satu foto di 'photoPath'.
    photoPaths: [
      for (final x
          in (m['photoPaths'] as List?) ??
              [if (m['photoPath'] != null) m['photoPath']])
        x as String,
    ],
  );
}
