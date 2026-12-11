import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/shop/data/stats_models.dart';
import 'package:yukbadmin/features/shop/data/stats_repository.dart';
import 'package:yukbadmin/features/shop/state/stats_providers.dart';

class _FakeStats implements StatsRepository {
  final records = <(String, StatKind, StatSource)>[];
  final batches = <List<({String productId, StatSource source})>>[];
  bool failing = false;
  ShopStats stats0 = const ShopStats(impressions: 0, taps: 0, contacts: 0);
  List<Interested> interested0 = const [];

  @override
  Future<void> record(String productId, StatKind kind, StatSource source) async {
    if (failing) throw Exception('server galat');
    records.add((productId, kind, source));
  }

  @override
  Future<void> impressions(
    List<({String productId, StatSource source})> rows,
  ) async {
    if (failing) throw Exception('server galat');
    batches.add(rows);
  }

  @override
  Future<ShopStats> stats(String shopId) async => stats0;

  @override
  Future<List<Interested>> interested(String shopId) async => interested0;
}

void main() {
  group('ShopStats.fromJson', () {
    test('membaca angka, produk teratas, tren, dan sumber', () {
      final s = ShopStats.fromJson({
        'impressions': 120,
        'taps': 34,
        'contacts': 6,
        'top_products': [
          {'product_id': 'p1', 'name': 'Raket A', 'taps': 20, 'contacts': 4},
          {'product_id': 'p2', 'name': 'Grip B', 'taps': 14, 'contacts': 2},
        ],
        'weekly': [
          {
            'week_start': '2026-12-07',
            'impressions': 70,
            'taps': 20,
            'contacts': 3,
          },
        ],
        'sources': [
          {'source': 'saran', 'taps': 20},
          {'source': 'beranda', 'taps': 14},
          {'source': 'tidak-dikenal', 'taps': 99},
        ],
      });
      expect(s.impressions, 120);
      expect(s.taps, 34);
      expect(s.contacts, 6);
      expect(s.topProducts.first.name, 'Raket A');
      expect(s.topProducts.first.contacts, 4);
      expect(s.weekly.single.weekStart, DateTime(2026, 12, 7));
      expect(s.sources.keys.toList(), [StatSource.saran, StatSource.beranda]);
      expect(s.isEmpty, isFalse);
    });

    test('toko tanpa kejadian: kosong, bukan galat', () {
      final s = ShopStats.fromJson({
        'impressions': 0,
        'taps': 0,
        'contacts': 0,
        'top_products': [],
        'weekly': [],
        'sources': [],
      });
      expect(s.isEmpty, isTrue);
      expect(s.topProducts, isEmpty);
      expect(ShopStats.fromJson(const {}).isEmpty, isTrue);
    });
  });

  test('sumber dari rute: tidak dikenal jadi Perlengkapan', () {
    expect(StatSource.fromQuery('saran'), StatSource.saran);
    expect(StatSource.fromQuery(null), StatSource.perlengkapan);
    expect(StatSource.fromQuery('ngawur'), StatSource.perlengkapan);
  });

  group('StatsRecorder', () {
    test('tayangan produk dan sumber yang sama dikirim sekali', () async {
      final repo = _FakeStats();
      final r = StatsRecorder(repo);
      r.seen('p1', StatSource.saran);
      r.seen('p1', StatSource.saran);
      r.seen('p1', StatSource.beranda);
      await r.flush();
      expect(repo.batches, hasLength(1));
      expect(repo.batches.single.map((e) => e.source), [
        StatSource.saran,
        StatSource.beranda,
      ]);
      // Sesi yang sama tidak menghitung ulang.
      r.seen('p1', StatSource.saran);
      await r.flush();
      expect(repo.batches, hasLength(1));
    });

    test('tayangan dikirim per 50 baris', () async {
      final repo = _FakeStats();
      final r = StatsRecorder(repo);
      for (var i = 0; i < 120; i++) {
        r.seen('p$i', StatSource.perlengkapan);
      }
      await r.flush();
      expect(repo.batches.map((b) => b.length), [50, 50, 20]);
    });

    test('tekan dan kontak dicatat dengan jenis dan sumbernya', () async {
      final repo = _FakeStats();
      final r = StatsRecorder(repo);
      r.tap('p1', StatSource.artikel);
      r.contact('p1', StatSource.toko);
      await Future<void>.delayed(Duration.zero);
      expect(repo.records, [
        ('p1', StatKind.tekan, StatSource.artikel),
        ('p1', StatKind.kontak, StatSource.toko),
      ]);
    });

    test('galat dari server tidak merambat ke layar', () async {
      final repo = _FakeStats()..failing = true;
      final r = StatsRecorder(repo);
      r.tap('p1', StatSource.saran);
      r.contact('p1', StatSource.saran);
      r.seen('p1', StatSource.saran);
      await r.flush();
      await Future<void>.delayed(Duration.zero);
      expect(repo.records, isEmpty);
    });

    test('tanpa repository (mode lokal) tidak melakukan apa-apa', () async {
      final r = StatsRecorder(null);
      r.tap('p1', StatSource.saran);
      r.contact('p1', StatSource.saran);
      r.seen('p1', StatSource.saran);
      await r.flush();
    });
  });
}
