import '../../manage/data/manage_models.dart' show monthNames;

/// Dari layar mana pemain sampai ke produk. Nama enum sama dengan nilai di
/// kolom `source` di server.
enum StatSource {
  beranda('Beranda'),
  perlengkapan('Perlengkapan'),
  saran('Saran perlengkapan'),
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

/// Senin di minggu [d].
DateTime weekStartOf(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// "14–20 Desember 2026", atau dengan kedua bulannya kalau berganti.
String weekRange(DateTime start) {
  final end = DateTime(start.year, start.month, start.day + 6);
  String month(DateTime d) => monthNames[d.month - 1];
  final from = start.year != end.year
      ? '${start.day} ${month(start)} ${start.year}'
      : start.month != end.month
      ? '${start.day} ${month(start)}'
      : '${start.day}';
  return '$from–${end.day} ${month(end)} ${end.year}';
}

/// Minggu-minggu untuk grafik, dari yang lama sampai minggu ini. Minggu tanpa
/// kunjungan ikut supaya jaraknya benar. Paling banyak [most] minggu.
List<WeekStat> weekTimeline(
  List<WeekStat> weekly,
  DateTime now, {
  int most = 7,
}) {
  final byWeek = {for (final w in weekly) weekStartOf(w.weekStart): w};
  final current = weekStartOf(now);
  final weeks = <WeekStat>[];
  for (var i = 0; i < most; i++) {
    final start = DateTime(current.year, current.month, current.day - 7 * i);
    if (i > 0 && !byWeek.keys.any((w) => !w.isAfter(start))) break;
    weeks.add(
      byWeek[start] ??
          WeekStat(weekStart: start, impressions: 0, taps: 0, contacts: 0),
    );
  }
  return weeks.reversed.toList();
}

/// Perkiraan kunjungan: rata-rata minggu penuh terakhir.
class WeekForecast {
  const WeekForecast({
    required this.sample,
    required this.rest,
    required this.next,
  });

  /// Jumlah minggu yang dirata-rata.
  final int sample;

  /// Tambahan sampai akhir minggu ini.
  final WeekStat rest;
  final WeekStat next;
}

/// Minggu penuh paling sedikit supaya ada perkiraan.
const minForecastWeeks = 2;

/// Perkiraan dari paling banyak empat minggu penuh terakhir. Null kalau belum
/// cukup.
WeekForecast? weekForecast(List<WeekStat> weekly, DateTime now) {
  final full = weekTimeline(weekly, now, most: 5)..removeLast();
  if (full.length < minForecastWeeks) return null;
  final start = weekStartOf(now);
  final end = DateTime(start.year, start.month, start.day + 7);
  final left = end.difference(now).inMinutes / (7 * 24 * 60);
  WeekStat average(DateTime weekStart, double part) {
    int of(int Function(WeekStat) value) =>
        (full.fold(0, (sum, w) => sum + value(w)) / full.length * part).round();
    return WeekStat(
      weekStart: weekStart,
      impressions: of((w) => w.impressions),
      taps: of((w) => w.taps),
      contacts: of((w) => w.contacts),
    );
  }

  return WeekForecast(
    sample: full.length,
    rest: average(start, left),
    next: average(end, 1),
  );
}

/// Seberapa lengkap statistiknya, mengikuti paket toko (`shop_stats_level`).
enum StatsLevel {
  /// Dilihat, dibuka, dan tekan WhatsApp.
  basic,

  /// Ditambah produk teratas, per minggu, asal pengunjung, dan nama peminat
  /// yang mengizinkan.
  plus,

  /// Statistiknya sama dengan Plus; Pro menambah data pelanggan.
  pro,
}

/// Ringkasan 30 hari terakhir untuk satu toko, hasil `shop_stats`.
class ShopStats {
  const ShopStats({
    required this.impressions,
    required this.taps,
    required this.contacts,
    this.visits,
    this.topProducts = const [],
    this.weekly = const [],
    this.sources = const {},
    this.level = StatsLevel.pro,
  });

  final StatsLevel level;
  final int impressions;
  final int taps;
  final int contacts;

  /// Berapa kali halaman toko dibuka. Null kalau server belum mencatatnya.
  final int? visits;
  final List<TopProduct> topProducts;
  final List<WeekStat> weekly;

  /// Jumlah tekan produk per sumber, urut dari yang terbanyak.
  final Map<StatSource, int> sources;

  bool get isEmpty =>
      impressions == 0 && taps == 0 && contacts == 0 && (visits ?? 0) == 0;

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
      visits: (json['visits'] as num?)?.toInt(),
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
