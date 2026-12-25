/// Dari layar mana pemain sampai ke produk. Nama enum sama dengan nilai di
/// kolom `source` di server.
enum StatSource {
  beranda('Beranda'),
  perlengkapan('Perlengkapan'),
  saran('Saran'),
  artikel('Artikel'),
  toko('Halaman toko');

  const StatSource(this.label);
  final String label;

  /// Sumber dari parameter rute `dari`; yang tidak dikenal jadi Perlengkapan.
  static StatSource fromQuery(String? value) => StatSource.values.firstWhere(
    (s) => s.name == value,
    orElse: () => StatSource.perlengkapan,
  );
}

/// Jenis kejadian yang dicatat satu per satu.
enum StatKind { tekan, kontak }

class TopProduct {
  const TopProduct({
    required this.productId,
    required this.name,
    required this.taps,
    required this.contacts,
  });

  final String productId;
  final String name;
  final int taps;
  final int contacts;
}

class WeekStat {
  const WeekStat({
    required this.weekStart,
    required this.impressions,
    required this.taps,
    required this.contacts,
  });

  final DateTime weekStart;
  final int impressions;
  final int taps;
  final int contacts;
}

/// Seberapa lengkap statistiknya, mengikuti paket toko (`shop_stats_level`).
enum StatsLevel {
  /// Dilihat, dibuka, dan tekan WhatsApp.
  basic,

  /// Ditambah produk teratas, per minggu, dan asal pengunjung.
  plus,

  /// Ditambah nama peminat yang mengizinkan.
  pro,
}

/// Ringkasan 30 hari terakhir untuk satu toko, hasil `shop_stats`.
class ShopStats {
  const ShopStats({
    required this.impressions,
    required this.taps,
    required this.contacts,
    this.topProducts = const [],
    this.weekly = const [],
    this.sources = const {},
    this.level = StatsLevel.pro,
  });

  final StatsLevel level;
  final int impressions;
  final int taps;
  final int contacts;
  final List<TopProduct> topProducts;
  final List<WeekStat> weekly;

  /// Jumlah tekan produk per sumber, urut dari yang terbanyak.
  final Map<StatSource, int> sources;

  bool get isEmpty => impressions == 0 && taps == 0 && contacts == 0;

  factory ShopStats.fromJson(Map<String, dynamic> json) {
    int n(Object? v) => (v as num?)?.toInt() ?? 0;
    List<Map<String, dynamic>> rows(Object? v) => [
      for (final r in (v as List? ?? const [])) r as Map<String, dynamic>,
    ];
    final sources = <StatSource, int>{};
    for (final r in rows(json['sources'])) {
      final source = StatSource.values
          .where((s) => s.name == r['source'])
          .firstOrNull;
      if (source != null) sources[source] = n(r['taps']);
    }
    return ShopStats(
      level: StatsLevel.values.firstWhere(
        (l) => l.name == json['level'],
        orElse: () => StatsLevel.pro,
      ),
      impressions: n(json['impressions']),
      taps: n(json['taps']),
      contacts: n(json['contacts']),
      topProducts: [
        for (final r in rows(json['top_products']))
          TopProduct(
            productId: r['product_id'] as String,
            name: r['name'] as String,
            taps: n(r['taps']),
            contacts: n(r['contacts']),
          ),
      ],
      weekly: [
        for (final r in rows(json['weekly']))
          WeekStat(
            weekStart: DateTime.parse(r['week_start'] as String),
            impressions: n(r['impressions']),
            taps: n(r['taps']),
            contacts: n(r['contacts']),
          ),
      ],
      sources: sources,
    );
  }
}

/// Pengguna yang mengizinkan toko melihat minatnya, dan berapa kali ia
/// menekan produk toko ini.
class Interested {
  const Interested({required this.name, required this.taps});

  final String name;
  final int taps;
}
