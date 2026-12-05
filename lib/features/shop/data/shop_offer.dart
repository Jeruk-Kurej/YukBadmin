/// Paket kerja sama toko partner. Harga yang ditagih ditentukan server
/// (`admin_send_offer`); nilai di sini untuk tampilan dan mode lokal, jadi
/// samakan kalau harga berubah.
enum ShopPlan {
  basic('Basic', 49000, 5),
  plus('Plus', 99000, 10),
  pro('Pro', 149000, 25),
  khusus('Kesepakatan khusus', 0, 0);

  const ShopPlan(this.label, this.monthlyPrice, this.maxProducts);
  final String label;
  final int monthlyPrice;
  final int maxProducts;
}

/// Lama langganan yang bisa ditawarkan.
const offerMonths = [1, 3, 6];

/// Status penawaran.
enum OfferStatus {
  dikirim('Menunggu pembayaran'),
  lunas('Lunas'),
  ditolak('Ditolak toko'),
  kedaluwarsa('Kedaluwarsa'),
  diganti('Diganti penawaran baru');

  const OfferStatus(this.label);
  final String label;
}

/// Penawaran admin untuk satu toko, hasil negosiasi lewat WhatsApp.
class ShopOffer {
  const ShopOffer({
    required this.id,
    required this.shopId,
    required this.plan,
    required this.monthlyPrice,
    required this.maxProducts,
    required this.months,
    required this.discount,
    required this.total,
    required this.createdAt,
    this.note,
    this.status = OfferStatus.dikirim,
    this.paidAt,
  });

  /// Lama penawaran boleh dibayar.
  static const payWindow = Duration(days: 7);

  final String id;
  final String shopId;
  final ShopPlan plan;
  final int monthlyPrice;
  final int maxProducts;
  final int months;
  final int discount;
  final int total;
  final String? note;
  final OfferStatus status;
  final DateTime createdAt;
  final DateTime? paidAt;

  bool isExpired(DateTime now) =>
      status == OfferStatus.dikirim && now.difference(createdAt) > payWindow;

  bool isPayable(DateTime now) =>
      status == OfferStatus.dikirim && !isExpired(now) && total > 0;

  ShopOffer copyWith({OfferStatus? status, DateTime? paidAt}) => ShopOffer(
    id: id,
    shopId: shopId,
    plan: plan,
    monthlyPrice: monthlyPrice,
    maxProducts: maxProducts,
    months: months,
    discount: discount,
    total: total,
    createdAt: createdAt,
    note: note,
    status: status ?? this.status,
    paidAt: paidAt ?? this.paidAt,
  );
}

/// Total tagihan: harga per bulan × lama − potongan, tidak kurang dari 0.
int offerTotal(int monthlyPrice, int months, int discount) {
  final total = monthlyPrice * months - discount;
  return total < 0 ? 0 : total;
}

Map<String, Object?> shopOfferToJson(ShopOffer o) => {
  'id': o.id,
  'shopId': o.shopId,
  'plan': o.plan.name,
  'monthlyPrice': o.monthlyPrice,
  'maxProducts': o.maxProducts,
  'months': o.months,
  'discount': o.discount,
  'total': o.total,
  'note': o.note,
  'status': o.status.name,
  'createdAt': o.createdAt.toIso8601String(),
  'paidAt': o.paidAt?.toIso8601String(),
};

ShopOffer shopOfferFromJson(Object? json) {
  final m = json! as Map<String, Object?>;
  return ShopOffer(
    id: m['id']! as String,
    shopId: m['shopId']! as String,
    plan: ShopPlan.values.byName(m['plan']! as String),
    monthlyPrice: m['monthlyPrice']! as int,
    maxProducts: m['maxProducts']! as int,
    months: m['months']! as int,
    discount: m['discount']! as int,
    total: m['total']! as int,
    note: m['note'] as String?,
    status: OfferStatus.values.byName(m['status']! as String),
    createdAt: DateTime.parse(m['createdAt']! as String),
    paidAt: m['paidAt'] == null ? null : DateTime.parse(m['paidAt']! as String),
  );
}

/// Baris `shop_offers` di Supabase.
ShopOffer shopOfferFromRow(Map<String, dynamic> r) => ShopOffer(
  id: r['id'] as String,
  shopId: r['shop_id'] as String,
  plan: ShopPlan.values.byName(r['plan'] as String),
  monthlyPrice: r['monthly_price'] as int,
  maxProducts: r['max_products'] as int,
  months: r['months'] as int,
  discount: r['discount'] as int,
  total: r['total'] as int,
  note: r['note'] as String?,
  status: OfferStatus.values.byName(r['status'] as String),
  createdAt: DateTime.parse(r['created_at'] as String).toLocal(),
  paidAt: r['paid_at'] == null
      ? null
      : DateTime.parse(r['paid_at'] as String).toLocal(),
);
