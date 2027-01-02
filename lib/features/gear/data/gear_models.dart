import '../../shop/data/shop_offer.dart' show ShopPlan;
import 'opening_hours.dart';

export 'opening_hours.dart';

enum GearCategory {
  raket('Raket'),
  sepatu('Sepatu'),
  senar('Senar'),
  grip('Grip'),
  shuttlecock('Shuttlecock'),

  /// Baju, celana, kaus kaki, dan tas.
  pakaian('Pakaian & tas'),

  /// Barang yang jarang dicari, misalnya grommet atau pelindung lutut.
  /// Jenisnya ditulis di nama produk.
  lainnya('Lainnya'),

  /// Layanan toko, misalnya pasang senar atau ganti grip. Tidak punya
  /// spesifikasi dan tidak ikut saran perlengkapan.
  jasa('Jasa');

  const GearCategory(this.label);
  final String label;

  bool get isService => this == jasa;

  /// Hanya raket, sepatu, dan senar yang punya spesifikasi untuk saran.
  bool get hasSpec => this == raket || this == sepatu || this == senar;
}

/// Berat raket. Makin besar angkanya, makin ringan raketnya.
enum RacketWeight {
  u3('3U', '85–89 gram'),
  u4('4U', '80–84 gram'),
  u5('5U', '75–79 gram');

  const RacketWeight(this.label, this.grams);
  final String label;
  final String grams;

  /// Semua pilihan sejajar, untuk kotak spesifikasi.
  static List<String> get scale => [for (final w in values) w.label];
}

/// Letak titik berat raket.
enum RacketBalance {
  headLight('Ringan di kepala'),
  even('Seimbang'),
  headHeavy('Berat di kepala');

  const RacketBalance(this.label);
  final String label;

  static List<String> get scale => [for (final b in values) b.label];
}

/// Kelenturan batang raket.
enum RacketFlex {
  flexible('Lentur'),
  medium('Sedang'),
  stiff('Kaku');

  const RacketFlex(this.label);
  final String label;

  static List<String> get scale => [for (final f in values) f.label];
}

/// Jenis senar, untuk mencocokkan senar dengan gaya main.
enum StringType {
  tipis('Tipis, pantulan tinggi'),
  tebal('Tebal, tahan lama');

  const StringType(this.label);
  final String label;

  static List<String> get scale => [for (final t in values) t.label];
}

/// Spesifikasi khusus raket. Diisi toko saat menambah produk raket.
class RacketSpec {
  const RacketSpec({
    required this.weight,
    required this.balance,
    required this.flex,
  });

  final RacketWeight weight;
  final RacketBalance balance;
  final RacketFlex flex;
}

class Product {
  const Product({
    required this.id,
    required this.shopId,
    required this.name,
    required this.category,
    required this.price,
    required this.inStock,
    required this.description,
    this.racket,
    this.shoeSizes = const [],
    this.stringType,
    this.photoPaths = const [],
  });

  /// Batas foto per produk.
  static const maxPhotos = 5;

  final String id;
  final String shopId;
  final String name;
  final GearCategory category;
  final int price;
  final bool inStock;
  final String description;

  /// Hanya untuk raket.
  final RacketSpec? racket;

  /// Ukuran EU yang tersedia, hanya untuk sepatu.
  final List<int> shoeSizes;

  /// Hanya untuk senar.
  final StringType? stringType;

  /// Foto produk, yang pertama foto utama. Berupa alamat web (Supabase
  /// Storage) atau berkas di perangkat yang belum terunggah. Tanpa foto,
  /// ilustrasi bawaan dipakai.
  final List<String> photoPaths;

  String? get photoPath => photoPaths.firstOrNull;

  /// Produk yang sama di toko lain (misalnya setelah toko mendapat id dari
  /// server).
  Product withShop(String shopId) => Product(
    id: id,
    shopId: shopId,
    name: name,
    category: category,
    price: price,
    inStock: inStock,
    description: description,
    racket: racket,
    shoeSizes: shoeSizes,
    stringType: stringType,
    photoPaths: photoPaths,
  );

  String get sizeRange => shoeSizes.isEmpty
      ? ''
      : shoeSizes.length == 1
      ? '${shoeSizes.first}'
      : '${shoeSizes.first}–${shoeSizes.last}';

  Product copyWith({
    String? name,
    GearCategory? category,
    int? price,
    bool? inStock,
    String? description,
    RacketSpec? racket,
    bool clearRacket = false,
    List<int>? shoeSizes,
    StringType? stringType,
    bool clearStringType = false,
    List<String>? photoPaths,
    String? id,
  }) => Product(
    id: id ?? this.id,
    shopId: shopId,
    name: name ?? this.name,
    category: category ?? this.category,
    price: price ?? this.price,
    inStock: inStock ?? this.inStock,
    description: description ?? this.description,
    racket: clearRacket ? null : (racket ?? this.racket),
    shoeSizes: shoeSizes ?? this.shoeSizes,
    stringType: clearStringType ? null : (stringType ?? this.stringType),
    photoPaths: photoPaths ?? this.photoPaths,
  );
}

/// Status kerja sama toko partner.
enum ShopStatus {
  menungguTinjauan('Menunggu tinjauan', 'menunggu_tinjauan'),
  ditolak('Ditolak', 'ditolak'),
  ditawari('Ada penawaran', 'ditawari'),
  aktif('Aktif', 'aktif');

  const ShopStatus(this.label, this.db);
  final String label;

  /// Nilai di kolom `shops.status`.
  final String db;

  static ShopStatus fromDb(String? value) =>
      values.where((s) => s.db == value).firstOrNull ?? aktif;
}

class Shop {
  const Shop({
    required this.id,
    required this.name,
    required this.address,
    required this.district,
    required this.whatsapp,
    required this.hours,
    required this.description,
    this.openingHours,
    this.mapsUrl,
    this.latitude,
    this.longitude,
    this.logoPath,
    this.coverPath,
    this.subscribedUntil,
    this.hidden = false,
    this.status = ShopStatus.aktif,
    this.reviewNote,
    this.reviewedAt,
    this.maxProducts = 25,
    this.planRequest,
    this.planRequestNote,
    this.planRequestedAt,
    this.deleteAt,
    this.createdAt,
  });

  /// Kapan tokonya didaftarkan. Null di mode lokal.
  final DateTime? createdAt;

  /// Dihapus pemiliknya: kapan terhapus permanen. Sebelum itu masih bisa
  /// dibatalkan.
  final DateTime? deleteAt;

  /// Paket yang diminta pemilik toko lewat "Minta ganti paket". Null kalau
  /// tidak ada permintaan. Dikosongkan saat admin mengirim penawaran.
  final ShopPlan? planRequest;
  final String? planRequestNote;
  final DateTime? planRequestedAt;

  final String id;
  final String name;

  /// Status kerja sama. Toko contoh dan toko lama: aktif.
  final ShopStatus status;

  /// Alasan admin menolak pengajuan.
  final String? reviewNote;

  /// Kapan pengajuannya ditolak. Null untuk yang ditolak sebelum dicatat.
  final DateTime? reviewedAt;

  /// Jumlah produk yang tampil ke pemain, sesuai paket.
  final int maxProducts;

  /// Langganan bulanan aktif sampai kapan. Null berarti belum pernah
  /// berlangganan. Tidak ditampilkan sebagai tanggal ke toko; toko hanya
  /// melihat aktif atau berakhir.
  final DateTime? subscribedUntil;

  /// Diturunkan admin: produknya tidak tampil walau langganan aktif.
  final bool hidden;

  /// Produk toko tampil ke pemain hanya kalau langganan aktif dan tidak
  /// diturunkan.
  bool isListed(DateTime now) =>
      status == ShopStatus.aktif &&
      !hidden &&
      deleteAt == null &&
      isSubscribed(now);

  bool isSubscribed(DateTime now) =>
      subscribedUntil != null && subscribedUntil!.isAfter(now);

  /// Alamat lengkap: jalan, nomor, kota. Hasil UAT minta alamat diperjelas.
  final String address;

  /// "Sukolilo, Surabaya". Toko lama hanya mencatat kecamatannya.
  final String district;

  /// Kotanya saja, untuk tempat yang sempit: "Surabaya".
  String get city => district.split(', ').last;

  /// Nomor ternormalisasi (62...).
  final String whatsapp;

  /// Ringkasan jam buka (teks). Toko lama hanya punya ini.
  final String hours;

  /// Jam buka per hari. Null untuk toko lama yang belum mengisinya.
  final OpeningHours? openingHours;
  final String description;
  final String? mapsUrl;

  /// Titik toko di peta. Null untuk toko lama yang belum memilihnya.
  final double? latitude;
  final double? longitude;

  /// Path logo dan foto sampul toko di perangkat.
  final String? logoPath;
  final String? coverPath;

  String get initials {
    final words = name
        .replaceFirst(RegExp(r'^Toko\s+', caseSensitive: false), '')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) {
      return words.first
          .substring(0, words.first.length < 2 ? words.first.length : 2)
          .toUpperCase();
    }
    return (words[0][0] + words[1][0]).toUpperCase();
  }

  Shop copyWith({
    String? id,
    String? name,
    String? address,
    String? district,
    String? whatsapp,
    String? hours,
    OpeningHours? openingHours,
    String? description,
    String? mapsUrl,
    double? latitude,
    double? longitude,
    String? logoPath,
    bool clearLogo = false,
    String? coverPath,
    bool clearCover = false,
    DateTime? subscribedUntil,
    bool? hidden,
    ShopStatus? status,
    String? reviewNote,
    DateTime? reviewedAt,
    bool clearReviewNote = false,
    int? maxProducts,
    ShopPlan? planRequest,
    String? planRequestNote,
    DateTime? planRequestedAt,
    bool clearPlanRequest = false,
    DateTime? deleteAt,
    bool clearDeleteAt = false,
  }) => Shop(
    id: id ?? this.id,
    name: name ?? this.name,
    address: address ?? this.address,
    district: district ?? this.district,
    whatsapp: whatsapp ?? this.whatsapp,
    hours: hours ?? this.hours,
    openingHours: openingHours ?? this.openingHours,
    description: description ?? this.description,
    mapsUrl: mapsUrl ?? this.mapsUrl,
    latitude: latitude ?? this.latitude,
    longitude: longitude ?? this.longitude,
    logoPath: clearLogo ? null : (logoPath ?? this.logoPath),
    coverPath: clearCover ? null : (coverPath ?? this.coverPath),
    subscribedUntil: subscribedUntil ?? this.subscribedUntil,
    hidden: hidden ?? this.hidden,
    status: status ?? this.status,
    reviewNote: clearReviewNote ? null : (reviewNote ?? this.reviewNote),
    reviewedAt: clearReviewNote ? null : reviewedAt ?? this.reviewedAt,
    maxProducts: maxProducts ?? this.maxProducts,
    planRequest: clearPlanRequest ? null : (planRequest ?? this.planRequest),
    planRequestNote: clearPlanRequest
        ? null
        : (planRequestNote ?? this.planRequestNote),
    planRequestedAt: clearPlanRequest
        ? null
        : (planRequestedAt ?? this.planRequestedAt),
    deleteAt: clearDeleteAt ? null : (deleteAt ?? this.deleteAt),
    createdAt: createdAt,
  );
}
