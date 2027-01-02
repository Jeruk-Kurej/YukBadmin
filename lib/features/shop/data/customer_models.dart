import '../../gear/data/gear_models.dart';
import '../../manage/data/manage_models.dart'
    show formatFullDate, formatLongDate;

/// Catatan servis per bulan di luar paket Pro. Sama dengan
/// `shop_service_limit` di server.
const freeServicesPerMonth = 10;

/// Yang perlu diganti berkala. Nama enum sama dengan kolom `kind` di server.
enum CareKind {
  senar('Senar', 'ganti senar', 3),
  grip('Grip', 'ganti grip', 3),
  shuttlecock('Shuttlecock', 'beli shuttlecock', 1);

  const CareKind(this.label, this.action, this.months);
  final String label;

  /// Kelanjutan "Ingatkan" dan "Waktunya".
  final String action;

  /// Pengingat awal, dalam bulan.
  final int months;

  GearCategory get category => switch (this) {
    senar => GearCategory.senar,
    grip => GearCategory.grip,
    shuttlecock => GearCategory.shuttlecock,
  };
}

/// Empat tahap raket yang diservis.
enum ServiceStage {
  dikerjakan('Dikerjakan'),
  jadi('Jadi'),
  dikabari('Dikabari'),
  diambil('Diambil');

  const ServiceStage(this.label);
  final String label;
}

class ShopCustomer {
  const ShopCustomer({
    required this.id,
    required this.name,
    required this.phone,
    this.promoOk = false,
  });

  final String id;
  final String name;

  /// Nomor ternormalisasi (62...).
  final String phone;

  /// Mengizinkan tawaran. Kabar raket jadi dan stok tidak memerlukannya.
  final bool promoOk;

  /// "Andi" dari "Andi Pratama"; sapaan dan nama PB tetap utuh.
  String get shortName {
    final parts = name.trim().split(RegExp(r'\s+'));
    const titles = {'pak', 'bu', 'bapak', 'ibu', 'kak', 'mas', 'mbak', 'pb'};
    return parts.length > 1 && titles.contains(parts.first.toLowerCase())
        ? '${parts[0]} ${parts[1]}'
        : parts.first;
  }

  ShopCustomer copyWith({String? name, String? phone, bool? promoOk}) =>
      ShopCustomer(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        promoOk: promoOk ?? this.promoOk,
      );

  Map<String, Object?> toRow() => {
    'id': id,
    'name': name,
    'phone': phone,
    'promo_ok': promoOk,
  };

  factory ShopCustomer.fromRow(Map<String, dynamic> r) => ShopCustomer(
    id: r['id'] as String,
    name: r['name'] as String,
    phone: r['phone'] as String,
    promoOk: r['promo_ok'] as bool? ?? false,
  );
}

/// Satu raket yang masuk, atau satu barang yang dibeli (langsung diambil).
class ShopService {
  const ShopService({
    required this.id,
    required this.customerId,
    required this.item,
    required this.receivedAt,
    this.kind = CareKind.senar,
    this.racket = '',
    this.tension,
    this.price,
    this.note = '',
    this.promisedAt,
    this.doneAt,
    this.notifiedAt,
    this.takenAt,
    this.remindMonths = 3,
    this.remindAfter,
  });

  final String id;
  final String customerId;
  final CareKind kind;

  /// Nama senarnya, atau barang yang dibeli.
  final String item;
  final String racket;
  final double? tension;
  final int? price;
  final String note;
  final DateTime receivedAt;
  final DateTime? promisedAt;
  final DateTime? doneAt;
  final DateTime? notifiedAt;
  final DateTime? takenAt;

  /// 0 berarti jangan diingatkan.
  final int remindMonths;

  /// Ditunda sampai kapan ("Nanti dulu", atau baru saja ditawari).
  final DateTime? remindAfter;

  ServiceStage get stage => takenAt != null
      ? ServiceStage.diambil
      : notifiedAt != null
      ? ServiceStage.dikabari
      : doneAt != null
      ? ServiceStage.jadi
      : ServiceStage.dikerjakan;

  /// "24", "24,5".
  String get tensionText => tension == null ? '' : formatTension(tension!);

  /// "Senar BG-66, 24 lbs" atau "Shuttlecock, 4 slop".
  String get summary =>
      kind == CareKind.senar ? 'Senar $item, $tensionText lbs' : item;

  /// Kapan pemakaiannya dimulai.
  DateTime get since => doneAt ?? receivedAt;

  DateTime? get due =>
      remindMonths == 0 ? null : addMonths(since, remindMonths);

  ShopService copyWith({
    String? customerId,
    String? item,
    String? racket,
    double? tension,
    int? price,
    bool clearPrice = false,
    String? note,
    DateTime? promisedAt,
    bool clearPromised = false,
    DateTime? doneAt,
    bool clearDone = false,
    DateTime? notifiedAt,
    bool clearNotified = false,
    DateTime? takenAt,
    bool clearTaken = false,
    int? remindMonths,
    DateTime? remindAfter,
    bool clearRemindAfter = false,
  }) => ShopService(
    id: id,
    kind: kind,
    receivedAt: receivedAt,
    customerId: customerId ?? this.customerId,
    item: item ?? this.item,
    racket: racket ?? this.racket,
    tension: tension ?? this.tension,
    price: clearPrice ? null : price ?? this.price,
    note: note ?? this.note,
    promisedAt: clearPromised ? null : promisedAt ?? this.promisedAt,
    doneAt: clearDone ? null : doneAt ?? this.doneAt,
    notifiedAt: clearNotified ? null : notifiedAt ?? this.notifiedAt,
    takenAt: clearTaken ? null : takenAt ?? this.takenAt,
    remindMonths: remindMonths ?? this.remindMonths,
    remindAfter: clearRemindAfter ? null : remindAfter ?? this.remindAfter,
  );

  Map<String, Object?> toRow() => {
    'id': id,
    'customer_id': customerId,
    'kind': kind.name,
    'item': item,
    'racket': racket,
    'tension': tension,
    'price': price,
    'note': note,
    'received_at': _db(receivedAt),
    'promised_at': _db(promisedAt),
    'done_at': _db(doneAt),
    'notified_at': _db(notifiedAt),
    'taken_at': _db(takenAt),
    'remind_months': remindMonths,
    'remind_after': _db(remindAfter),
  };

  factory ShopService.fromRow(Map<String, dynamic> r) => ShopService(
    id: r['id'] as String,
    customerId: r['customer_id'] as String,
    kind: CareKind.values.byName(r['kind'] as String),
    item: r['item'] as String,
    racket: r['racket'] as String? ?? '',
    tension: (r['tension'] as num?)?.toDouble(),
    price: (r['price'] as num?)?.toInt(),
    note: r['note'] as String? ?? '',
    receivedAt: _at(r['received_at'])!,
    promisedAt: _at(r['promised_at']),
    doneAt: _at(r['done_at']),
    notifiedAt: _at(r['notified_at']),
    takenAt: _at(r['taken_at']),
    remindMonths: (r['remind_months'] as num?)?.toInt() ?? 3,
    remindAfter: _at(r['remind_after']),
  );
}

/// Orang yang menunggu barang habis.
class StockWait {
  const StockWait({
    required this.id,
    required this.customerId,
    required this.item,
    required this.createdAt,
    this.productId,
    this.variant = '',
    this.availableAt,
    this.notifiedAt,
  });

  final String id;
  final String customerId;

  /// Null untuk barang yang ditulis sendiri.
  final String? productId;
  final String item;

  /// Ukuran atau warna.
  final String variant;
  final DateTime createdAt;

  /// Barang yang ditulis sendiri ditandai ada oleh toko.
  final DateTime? availableAt;
  final DateTime? notifiedAt;

  StockWait copyWith({DateTime? availableAt, DateTime? notifiedAt}) =>
      StockWait(
        id: id,
        customerId: customerId,
        item: item,
        createdAt: createdAt,
        productId: productId,
        variant: variant,
        availableAt: availableAt ?? this.availableAt,
        notifiedAt: notifiedAt ?? this.notifiedAt,
      );

  Map<String, Object?> toRow() => {
    'id': id,
    'customer_id': customerId,
    'product_id': productId,
    'item': item,
    'variant': variant,
    'available_at': _db(availableAt),
    'notified_at': _db(notifiedAt),
    'created_at': _db(createdAt),
  };

  factory StockWait.fromRow(Map<String, dynamic> r) => StockWait(
    id: r['id'] as String,
    customerId: r['customer_id'] as String,
    productId: r['product_id'] as String?,
    item: r['item'] as String,
    variant: r['variant'] as String? ?? '',
    createdAt: _at(r['created_at'])!,
    availableAt: _at(r['available_at']),
    notifiedAt: _at(r['notified_at']),
  );
}

String? _db(DateTime? d) => d?.toUtc().toIso8601String();
DateTime? _at(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

/// "24", "24,5".
String formatTension(double value) => value == value.roundToDouble()
    ? '${value.round()}'
    : value.toStringAsFixed(1).replaceFirst('.', ',');

/// "24", "24,5", atau null kalau bukan tarikan yang wajar.
double? parseTension(String text) {
  final value = double.tryParse(text.trim().replaceFirst(',', '.'));
  return value == null || value < 10 || value > 40 ? null : value;
}

/// [months] bulan setelah [d]. Tanggal 31 menjadi akhir bulan yang dituju.
DateTime addMonths(DateTime d, int months) {
  final last = DateTime(d.year, d.month + months + 1, 0).day;
  return DateTime(
    d.year,
    d.month + months,
    d.day > last ? last : d.day,
    d.hour,
    d.minute,
  );
}

int daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// "hari ini, 14.00", "besok, 17.00", atau "Sabtu, 2 Januari 2027, 17.00".
String dayAndTime(DateTime d, DateTime now) {
  final time = formatClock(d.hour * 60 + d.minute);
  final day = switch (daysBetween(now, d)) {
    0 => 'hari ini',
    1 => 'besok',
    -1 => 'kemarin',
    _ => formatFullDate(d),
  };
  return '$day, $time';
}

/// Semua catatan pelanggan satu toko.
class CustomerBook {
  const CustomerBook({
    this.customers = const [],
    this.services = const [],
    this.waits = const [],
    this.usage = const {},
  });

  final List<ShopCustomer> customers;
  final List<ShopService> services;
  final List<StockWait> waits;

  /// Catatan servis yang dibuat per bulan ("2027-01"). Menghapus catatan tidak
  /// menguranginya.
  final Map<String, int> usage;

  static String monthKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  int usedIn(DateTime now) => usage[monthKey(now)] ?? 0;

  CustomerBook copyWith({
    List<ShopCustomer>? customers,
    List<ShopService>? services,
    List<StockWait>? waits,
    Map<String, int>? usage,
  }) => CustomerBook(
    customers: customers ?? this.customers,
    services: services ?? this.services,
    waits: waits ?? this.waits,
    usage: usage ?? this.usage,
  );

  ShopCustomer? customer(String id) =>
      customers.where((c) => c.id == id).firstOrNull;

  ShopCustomer? byPhone(String phone) =>
      customers.where((c) => c.phone == phone).firstOrNull;

  /// Semua catatan satu pelanggan, terbaru dulu.
  List<ShopService> historyOf(String customerId) =>
      services.where((s) => s.customerId == customerId).toList()
        ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));

  /// Senar terakhir: "Yang biasa dipakai" dan "Samakan".
  ShopService? lastString(String customerId) =>
      historyOf(customerId).where((s) => s.kind == CareKind.senar).firstOrNull;

  List<ShopService> at(ServiceStage stage) =>
      services.where((s) => s.stage == stage).toList()..sort(
        (a, b) => switch (stage) {
          // Yang paling lama menunggu dulu.
          ServiceStage.jadi => a.doneAt!.compareTo(b.doneAt!),
          ServiceStage.dikabari => a.notifiedAt!.compareTo(b.notifiedAt!),
          ServiceStage.diambil => b.takenAt!.compareTo(a.takenAt!),
          // Janji terdekat dulu; yang tanpa janji di bawah.
          ServiceStage.dikerjakan => (a.promisedAt ?? _far).compareTo(
            b.promisedAt ?? _far,
          ),
        },
      );
  static final _far = DateTime(9999);

  /// Pelanggan yang nama atau nomornya cocok. Nomor boleh diketik dengan awal
  /// 0 atau 62.
  List<ShopCustomer> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return customers;
    var digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('0')) digits = '62${digits.substring(1)}';
    final asNumber = digits.isNotEmpty && !q.contains(RegExp('[a-z]'));
    return [
      for (final c in customers)
        if (c.name.toLowerCase().contains(q) ||
            (asNumber && c.phone.contains(digits)))
          c,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }
}

/// Seseorang yang waktunya ganti.
class CareDue {
  const CareDue({
    required this.customer,
    required this.service,
    required this.due,
    required this.days,
  });

  final ShopCustomer customer;
  final ShopService service;
  final DateTime due;

  /// Lewat berapa hari; negatif kalau belum.
  final int days;

  bool get isDue => days >= 0;

  /// Bagian batang sebelum waktunya, dari 0 sampai 1.
  double get markAt {
    final span = daysBetween(service.since, due);
    return span <= 0 ? 1 : span / (span + (days > 0 ? days : 0));
  }

  /// Bagian batang yang sudah terpakai.
  double get usedTo {
    final span = daysBetween(service.since, due);
    return span <= 0 || days >= 0 ? 1 : (span + days) / span;
  }
}

/// Jarak "Sebentar lagi" di Waktunya ganti.
const soonDays = 14;

/// Siapa yang bisa ditawari sekarang dan sebentar lagi, yang paling lewat
/// dulu. Hanya yang mengizinkan promosi, dan hanya catatan terakhir per
/// jenis: yang sudah ganti lagi tidak diingatkan dari catatan lamanya.
List<CareDue> careDue(CustomerBook book, DateTime now) {
  final out = <CareDue>[];
  for (final c in book.customers) {
    if (!c.promoOk) continue;
    final history = book.historyOf(c.id);
    for (final kind in CareKind.values) {
      final last = history.where((s) => s.kind == kind).firstOrNull;
      // Raketnya masih di toko.
      if (last == null || last.takenAt == null) continue;
      final due = last.due;
      if (due == null || (last.remindAfter?.isAfter(now) ?? false)) continue;
      final days = daysBetween(due, now);
      if (days < -soonDays) continue;
      out.add(CareDue(customer: c, service: last, due: due, days: days));
    }
  }
  return out..sort((a, b) => b.days.compareTo(a.days));
}

/// Orang-orang yang menunggu barang dan ukuran yang sama.
class WaitGroup {
  const WaitGroup({
    required this.item,
    required this.variant,
    required this.product,
    required this.waits,
    required this.available,
  });

  final String item;
  final String variant;
  final Product? product;

  /// Yang paling lama menunggu dulu.
  final List<StockWait> waits;
  final bool available;

  Iterable<StockWait> get unnotified =>
      waits.where((w) => w.notifiedAt == null);

  /// "Ukuran 42" untuk sepatu, selain itu sesuai yang ditulis.
  String get variantText =>
      int.tryParse(variant) != null ? 'Ukuran $variant' : variant;
}

/// Yang sudah dikabari hilang dari daftar setelah sekian hari.
const _keepNotified = 7;

List<WaitGroup> waitGroups(
  CustomerBook book,
  List<Product> products,
  DateTime now,
) {
  final groups = <(String, String), List<StockWait>>{};
  for (final w in book.waits) {
    final told = w.notifiedAt;
    if (told != null && daysBetween(told, now) > _keepNotified) continue;
    final key = (
      w.productId ?? w.item.trim().toLowerCase(),
      w.variant.trim().toLowerCase(),
    );
    (groups[key] ??= []).add(w);
  }
  return [
    for (final waits in groups.values)
      () {
        waits.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        final first = waits.first;
        final product = products
            .where((p) => p.id == first.productId)
            .firstOrNull;
        return WaitGroup(
          item: product?.name ?? first.item,
          variant: first.variant.trim(),
          product: product,
          waits: waits,
          available: product == null
              ? waits.any((w) => w.availableAt != null)
              : _hasVariant(product, first.variant),
        );
      }(),
  ]..removeWhere((g) => g.unnotified.isEmpty && !g.available);
}

/// Stoknya ada, termasuk ukuran yang ditunggu untuk sepatu.
bool _hasVariant(Product p, String variant) {
  if (!p.inStock) return false;
  final size = int.tryParse(variant.trim());
  return p.category != GearCategory.sepatu || size == null
      ? true
      : p.shoeSizes.contains(size);
}

// ---------------- Pesan WhatsApp ----------------
// Yang diapit ** dicetak tebal di lembar Kabari, dan dikirim sebagai *tebal*.

/// Jam tutup toko pada [day], "20.00". Null kalau tutup atau tidak diisi.
String? closingTime(Shop shop, DateTime day) {
  final hours = shop.openingHours?.days[day.weekday - 1];
  return hours == null ? null : formatClock(hours.close);
}

String readyMessage(ShopService s, ShopCustomer c, Shop shop, DateTime now) {
  final racket = s.racket.isEmpty ? 'raketmu' : 'raket **${s.racket}**';
  final total = s.price == null
      ? ''
      : ', totalnya **Rp${_thousands(s.price!)}**';
  final minute = now.hour * 60 + now.minute;
  final today = shop.openingHours?.days[now.weekday - 1];
  final until = today != null && minute < today.close
      ? ' sampai jam ${formatClock(today.close)}'
      : '';
  return 'Halo **${c.shortName}**, $racket sudah jadi. Senar ${s.item}, '
      'tarikan ${s.tensionText} lbs$total.\n\n'
      'Bisa diambil$until di ${shop.name}, ${shop.address}. Terima kasih.';
}

String offerMessage(CareDue d, Shop shop) {
  final s = d.service;
  final since = formatLongDate(s.since);
  final body = switch (s.kind) {
    CareKind.senar =>
      'senar **${s.item}** di raketmu dipasang $since. Sudah waktunya ganti. '
          'Mau dipasangkan lagi',
    CareKind.grip =>
      '**${s.item}** yang kamu beli $since sudah waktunya diganti. Mau ganti '
          'lagi',
    CareKind.shuttlecock =>
      '**${s.item}** yang dibeli $since mungkin sudah hampir habis. Mau '
          'disiapkan lagi',
  };
  return 'Halo **${d.customer.shortName}**, $body di ${shop.name}?\n\n'
      'Kalau tidak mau dikabari lagi, balas saja pesan ini.';
}

String stockMessage(WaitGroup g, ShopCustomer c, Shop shop) {
  final variant = g.variant.isEmpty ? '' : ' ${g.variantText.toLowerCase()}';
  return 'Halo **${c.shortName}**, **${g.item}**$variant yang kamu tunggu '
      'sudah ada di ${shop.name}. Mau disimpankan?';
}

String _thousands(int n) => n.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (m) => '${m[1]}.',
);
