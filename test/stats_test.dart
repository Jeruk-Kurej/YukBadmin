import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/bar_chart.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart' show YbSwitch;
import 'package:yukbadmin/features/account/state/phone_alerts.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/pages/gear_feed_page.dart';
import 'package:yukbadmin/features/location/data/player_location.dart';
import 'package:yukbadmin/features/location/state/location_providers.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart'
    show nowProvider;
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/shop/pages/shop_stats_page.dart';
import 'package:yukbadmin/features/shop/data/stats_models.dart';
import 'package:yukbadmin/features/shop/data/stats_repository.dart';
import 'package:yukbadmin/features/shop/state/stats_providers.dart';
import 'package:yukbadmin/main.dart';

class _FakeStats implements StatsRepository {
  final records = <(String, StatKind, StatSource)>[];
  final batches = <List<({String productId, StatSource source})>>[];
  final visits = <String>[];
  bool failing = false;
  Object? statsError;
  ShopStats stats0 = const ShopStats(impressions: 0, taps: 0, contacts: 0);
  List<Interested> interested0 = const [];

  @override
  Future<void> record(
    String productId,
    StatKind kind,
    StatSource source,
  ) async {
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
  Future<void> visit(String shopId) async {
    if (failing) throw Exception('server galat');
    visits.add(shopId);
  }

  @override
  Future<ShopStats> stats(String shopId) async {
    if (statsError != null) throw statsError!;
    return stats0;
  }

  @override
  Future<List<Interested>> interested(String shopId) async => interested0;
}

void main() {
  group('ShopStats.fromJson', () {
    test('membaca berapa kali halaman toko dibuka', () {
      final s = ShopStats.fromJson({'visits': 48});
      expect(s.visits, 48);
      expect(s.isEmpty, isFalse);
    });

    test('server lama belum mengirim kunjungan toko', () {
      final s = ShopStats.fromJson({'impressions': 0});
      expect(s.visits, isNull);
      expect(s.isEmpty, isTrue);
    });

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

  group('pemicu di layar pemain', () {
    Future<ProviderContainer> start(
      WidgetTester tester,
      _FakeStats? repo,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [statsRepositoryProvider.overrideWithValue(repo)],
          child: const YukBadminApp(),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      return c;
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 6));
    }

    testWidgets('membuka produk dari Saran mencatat tekan dengan sumbernya', (
      tester,
    ) async {
      final repo = _FakeStats();
      final c = await start(tester, repo);
      c.read(routerProvider).go('/produk/p-falcon-80?dari=saran');
      await tester.pumpAndSettle();
      expect(repo.records, [('p-falcon-80', StatKind.tekan, StatSource.saran)]);
      await close(tester);
    });

    testWidgets('tanpa parameter dari, sumbernya Perlengkapan', (tester) async {
      final repo = _FakeStats();
      final c = await start(tester, repo);
      c.read(routerProvider).go('/produk/p-falcon-80');
      await tester.pumpAndSettle();
      expect(repo.records.single.$3, StatSource.perlengkapan);
      await close(tester);
    });

    testWidgets('menekan tombol WhatsApp produk mencatat kontak', (
      tester,
    ) async {
      final repo = _FakeStats();
      final c = await start(tester, repo);
      c.read(routerProvider).go('/produk/p-falcon-80?dari=toko');
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chat_bubble_outline_rounded));
      await tester.pumpAndSettle();
      expect(repo.records.where((r) => r.$2 == StatKind.kontak).single, (
        'p-falcon-80',
        StatKind.kontak,
        StatSource.toko,
      ));
      await close(tester);
    });

    testWidgets('membuka halaman toko dicatat sekali', (tester) async {
      final repo = _FakeStats();
      final c = await start(tester, repo);
      c.read(routerProvider).go('/toko/toko-gesit');
      await tester.pumpAndSettle();
      expect(repo.visits, ['toko-gesit']);
      // Lokasi yang berganti menggambar ulang halaman, bukan kunjungan baru.
      c
          .read(playerLocationProvider.notifier)
          .set(
            const PlayerLocation(
              latitude: -7.2775,
              longitude: 112.7924,
              name: 'Mulyorejo',
              area: 'Mulyorejo, Surabaya',
            ),
          );
      await tester.pumpAndSettle();
      expect(repo.visits, ['toko-gesit']);
      await close(tester);
    });

    testWidgets('server galat tidak mengubah halaman toko', (tester) async {
      final repo = _FakeStats()..failing = true;
      final c = await start(tester, repo);
      c.read(routerProvider).go('/toko/toko-gesit');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Tanya stok via WhatsApp'), findsOneWidget);
      await close(tester);
    });

    testWidgets('server galat tidak mengubah layar produk', (tester) async {
      final repo = _FakeStats()..failing = true;
      final c = await start(tester, repo);
      c.read(routerProvider).go('/produk/p-falcon-80');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byIcon(Icons.chat_bubble_outline_rounded), findsOneWidget);
      await close(tester);
    });

    testWidgets('sakelar izin toko melihat minat: mati, lalu bisa dinyalakan', (
      tester,
    ) async {
      final c = await start(tester, _FakeStats());
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      expect(c.read(shareInterestProvider), isFalse);
      final label = find.text('Toko boleh tahu minatku');
      await tester.ensureVisible(label);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Email, nomor HP, dan PB tidak dibagikan'),
        findsOneWidget,
      );
      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(c.read(shareInterestProvider), isTrue);
      expect(
        tester
            .widgetList<YbSwitch>(find.byType(YbSwitch))
            .where((w) => w.value)
            .length,
        1,
      );
      await close(tester);
    });

    testWidgets('Akun di layar kecil dan teks besar tidak meluber', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, _FakeStats());
      tester.view.physicalSize = const Size(320, 640);
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Toko boleh tahu minatku'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('kartu produk di Perlengkapan dicatat sebagai tayangan', (
      tester,
    ) async {
      final repo = _FakeStats();
      final c = await start(tester, repo);
      c.read(routerProvider).go('/perlengkapan');
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 6));
      expect(repo.batches, isNotEmpty);
      expect(
        repo.batches
            .expand((b) => b)
            .every((e) => e.source == StatSource.perlengkapan),
        isTrue,
      );
      await close(tester);
    });

    testWidgets('produk yang naik karena urutannya berubah ikut dicatat', (
      tester,
    ) async {
      final repo = _FakeStats();
      final c = await start(tester, repo);
      c.read(routerProvider).go('/perlengkapan');
      await tester.pumpAndSettle();
      // Dekat Smash Corner, jadi produknya pindah ke kartu teratas.
      c
          .read(playerLocationProvider.notifier)
          .set(
            const PlayerLocation(
              latitude: -7.2775,
              longitude: 112.7811,
              name: 'Kertajaya Indah',
              area: 'Mulyorejo, Surabaya',
            ),
          );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 6));
      final seen = {
        for (final row in repo.batches.expand((b) => b)) row.productId,
      };
      final cards = tester.widgetList<ProductCard>(find.byType(ProductCard));
      expect([
        for (final card in cards) card.product.id,
      ], everyElement(isIn(seen)));
      await close(tester);
    });
  });

  group('halaman Statistik Pengunjung', () {
    final filled = ShopStats(
      impressions: 120,
      taps: 34,
      contacts: 6,
      topProducts: const [
        TopProduct(productId: 'p1', name: 'Raket Uji A', taps: 20, contacts: 4),
      ],
      weekly: [
        WeekStat(
          weekStart: DateTime(2026, 12, 7),
          impressions: 70,
          taps: 20,
          contacts: 3,
        ),
      ],
      sources: const {StatSource.saran: 20, StatSource.beranda: 14},
    );

    Future<ProviderContainer> open(
      WidgetTester tester,
      _FakeStats? repo, {
      Size size = const Size(390, 844),
      double text = 1,
      DateTime? now,
    }) async {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            statsRepositoryProvider.overrideWithValue(repo),
            if (now != null) nowProvider.overrideWithValue(() => now),
          ],
          child: const YukBadminApp(),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      await c
          .read(ownShopProvider.notifier)
          .register(
            const Shop(
              id: 'toko-uji',
              name: 'Toko Uji Statistik',
              address: 'Jl. Uji No. 1, Surabaya',
              district: 'Gubeng',
              whatsapp: '6282199990000',
              hours: 'Setiap hari 09.00–21.00',
              description: '',
            ),
          );
      c.read(routerProvider).go('/toko-saya/statistik');
      await tester.pumpAndSettle();
      return c;
    }

    testWidgets('Basic melihat angka dasar, sisanya ada di Plus', (
      tester,
    ) async {
      final repo = _FakeStats()
        ..stats0 = const ShopStats(
          level: StatsLevel.basic,
          impressions: 120,
          taps: 34,
          contacts: 6,
        );
      await open(tester, repo, size: const Size(320, 640), text: 1.3);
      expect(find.text('Produk tampil'), findsOneWidget);
      final locked = find.text('Lihat paket Plus');
      for (var i = 0; i < 10 && locked.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -200));
        await tester.pumpAndSettle();
      }
      expect(locked, findsOneWidget);
      expect(find.text('Peminat'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Basic juga melihat berapa kali halaman toko dibuka', (
      tester,
    ) async {
      final repo = _FakeStats()
        ..stats0 = const ShopStats(
          level: StatsLevel.basic,
          impressions: 120,
          visits: 48,
          taps: 34,
          contacts: 6,
        );
      await open(tester, repo, size: const Size(320, 640), text: 1.3);
      expect(
        find.text('Halaman toko dibuka, 30 hari terakhir'),
        findsOneWidget,
      );
      expect(find.text('48'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('server lama: kunjungan toko tidak ditulis nol', (
      tester,
    ) async {
      await open(tester, _FakeStats()..stats0 = filled);
      expect(find.textContaining('Halaman toko dibuka'), findsNothing);
      expect(find.text('Produk dibuka, 30 hari terakhir'), findsOneWidget);
    });

    testWidgets('Plus lengkap dengan nama peminat', (tester) async {
      final repo = _FakeStats()
        ..stats0 = ShopStats(
          level: StatsLevel.plus,
          impressions: filled.impressions,
          taps: filled.taps,
          contacts: filled.contacts,
          topProducts: filled.topProducts,
        )
        ..interested0 = const [Interested(name: 'Fira Peminat', taps: 3)];
      await open(tester, repo, size: const Size(390, 1600));
      expect(find.text('Raket Uji A'), findsOneWidget);
      expect(find.text('Peminat'), findsOneWidget);
      expect(find.text('Fira Peminat'), findsOneWidget);
    });

    testWidgets('menampilkan angka, produk teratas, sumber, dan peminat', (
      tester,
    ) async {
      final repo = _FakeStats()
        ..stats0 = filled
        ..interested0 = const [Interested(name: 'Fira Peminat', taps: 3)];
      await open(tester, repo, size: const Size(390, 1800));
      expect(find.byType(ShopStatsPage), findsOneWidget);
      expect(find.text('120'), findsOneWidget);
      expect(find.text('34'), findsWidgets);
      expect(find.text('Raket Uji A'), findsOneWidget);
      expect(find.text('Saran perlengkapan'), findsOneWidget);
      expect(find.text('Fira Peminat'), findsOneWidget);
      expect(find.text('Yang mengizinkan namanya dilihat'), findsOneWidget);
    });

    /// Kamis, 17 Desember 2026, tengah hari.
    final thursday = DateTime(2026, 12, 17, 12);
    WeekStat week(int month, int day, int seen, int taps, int contacts) =>
        WeekStat(
          weekStart: DateTime(2026, month, day),
          impressions: seen,
          taps: taps,
          contacts: contacts,
        );
    ShopStats weeks(List<WeekStat> weekly) => ShopStats(
      impressions: 1200,
      taps: 34,
      contacts: 6,
      weekly: weekly,
      sources: const {StatSource.saran: 30, StatSource.beranda: 10},
    );

    testWidgets('grafik per minggu: minggu ini terpilih, lalu perkiraannya', (
      tester,
    ) async {
      final repo = _FakeStats()
        ..stats0 = weeks([
          week(11, 30, 300, 30, 4),
          week(12, 7, 500, 50, 6),
          week(12, 14, 120, 12, 1),
        ]);
      await open(tester, repo, size: const Size(390, 2400), now: thursday);
      final chart = tester.widget<YbBarChart>(find.byType(YbBarChart));
      expect(
        [for (final c in chart.columns) c.label],
        ['30 Nov', '7 Des', '14 Des', '21 Des'],
      );
      expect(
        find.text('14–20 Desember 2026: dibuka 12 kali, WhatsApp 1 kali.'),
        findsOneWidget,
      );
      // Setengah minggu lagi dari rata-rata 40: 12 + 20.
      expect(chart.columns[2].values, [12]);
      expect(chart.columns[2].expected, [20]);

      chart.onSelect(3);
      await tester.pumpAndSettle();
      // Rata-rata dua minggu penuh.
      expect(
        find.text(
          'Perkiraan 21–27 Desember 2026: dibuka 40 kali, dari rata-rata 2 '
          'minggu terakhir.',
        ),
        findsOneWidget,
      );

      chart.onSelect(1);
      await tester.pumpAndSettle();
      expect(
        find.text('7–13 Desember 2026: dibuka 50 kali, WhatsApp 6 kali.'),
        findsOneWidget,
      );
      // Asal pengunjung dengan angkanya.
      expect(find.text('Saran perlengkapan'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
    });

    testWidgets('minggu pertama: grafik tanpa perkiraan, ada keterangannya', (
      tester,
    ) async {
      final repo = _FakeStats()..stats0 = weeks([week(12, 14, 120, 12, 1)]);
      await open(
        tester,
        repo,
        size: const Size(320, 2400),
        text: 1.3,
        now: thursday,
      );
      expect(find.byType(YbBarChart), findsOneWidget);
      expect(find.text('Perkiraan'), findsNothing);
      expect(
        find.textContaining('Perkiraan muncul setelah 2 minggu penuh.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('toko tanpa kunjungan melihat keadaan kosong', (tester) async {
      await open(tester, _FakeStats());
      expect(find.text('Belum ada kunjungan'), findsOneWidget);
      expect(find.textContaining('NaN'), findsNothing);
    });

    testWidgets('galat server: Coba lagi memuat ulang', (tester) async {
      final repo = _FakeStats()..statsError = Exception('putus');
      await open(tester, repo);
      expect(find.text('Coba lagi'), findsOneWidget);
      repo
        ..statsError = null
        ..stats0 = filled;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('120'), findsOneWidget);
    });

    testWidgets('mode lokal menjelaskan statistik butuh server', (
      tester,
    ) async {
      await open(tester, null);
      expect(find.textContaining('butuh koneksi ke server'), findsOneWidget);
    });

    testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repo = _FakeStats()
        ..stats0 = filled
        ..interested0 = const [Interested(name: 'Fira Peminat', taps: 3)];
      await open(tester, repo, size: const Size(320, 640));
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('baris Statistik Pengunjung di tab Produk membuka halaman', (
      tester,
    ) async {
      final c = await open(tester, _FakeStats());
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Statistik pengunjung'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Statistik pengunjung'));
      await tester.pumpAndSettle();
      expect(find.byType(ShopStatsPage), findsOneWidget);
    });
  });

  group('laporan bulanan', () {
    const stats = ShopStats(impressions: 120, taps: 34, contacts: 6);

    test('teks memuat tayangan, tekan, dan kontak', () {
      final text = monthlyReportText(stats);
      expect(text, contains('120'));
      expect(text, contains('34'));
      expect(text, contains('6'));
    });

    test('kunci sama dalam satu bulan, beda di bulan berikutnya', () {
      final a = shopReportAlert('toko-1', stats, DateTime(2026, 12, 3))!;
      final b = shopReportAlert('toko-1', stats, DateTime(2026, 12, 28))!;
      final c = shopReportAlert('toko-1', stats, DateTime(2027, 1, 2))!;
      expect(a.key, b.key);
      expect(a.key, isNot(c.key));
      expect(a.title, 'Laporan statistik pengunjung');
    });

    test('toko tanpa kejadian tidak mendapat laporan', () {
      const empty = ShopStats(impressions: 0, taps: 0, contacts: 0);
      expect(shopReportAlert('toko-1', empty, DateTime(2026, 12, 3)), isNull);
    });

    test('masuk ke notifikasi HP pemilik toko lewat provider', () async {
      final repo = _FakeStats()..stats0 = stats;
      final c = ProviderContainer(
        overrides: [
          statsRepositoryProvider.overrideWithValue(repo),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 3)),
        ],
      );
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).signInDemo();
      await c
          .read(ownShopProvider.notifier)
          .register(
            const Shop(
              id: 'toko-uji',
              name: 'Toko Uji Statistik',
              address: 'Jl. Uji No. 1, Surabaya',
              district: 'Gubeng',
              whatsapp: '6282199990000',
              hours: 'Setiap hari 09.00–21.00',
              description: '',
            ),
          );
      c.listen(phoneAlertsProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(
        c
            .read(phoneAlertsProvider)
            .where((a) => a.title == 'Laporan statistik pengunjung'),
        hasLength(1),
      );
    });
  });
}
