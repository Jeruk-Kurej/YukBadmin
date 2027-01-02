import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/auth/intro_page.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/data/club_repository.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/location/data/player_location.dart';
import 'package:yukbadmin/features/location/state/location_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manager_invite.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/manage/state/manager_invites.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/shop/data/shop_offer.dart';
import 'package:yukbadmin/features/shop/data/stats_models.dart';
import 'package:yukbadmin/features/shop/data/stats_repository.dart';
import 'package:yukbadmin/features/shop/state/customer_providers.dart';
import 'package:yukbadmin/features/shop/state/stats_providers.dart';
import 'package:yukbadmin/main.dart';

/// Memuat huruf asli app. Huruf bawaan tes jauh lebih lebar, jadi tesnya
/// melihat baris patah dan ukuran yang tidak terjadi di HP.
Future<void> loadAppFonts() async {
  const fonts = {
    YbFonts.isi: 'PlusJakartaSans',
    YbFonts.judul: 'BricolageGrotesque',
    YbFonts.skor: 'BarlowCondensed',
  };
  final files = Directory('assets/fonts').listSync().whereType<File>();
  for (final MapEntry(key: family, value: name) in fonts.entries) {
    final loader = FontLoader(family);
    for (final f in files) {
      if (f.path.contains(name) && f.path.endsWith('.ttf')) {
        loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      }
    }
    await loader.load();
  }
}

enum PageRole {
  guest,
  player,
  manager,
  shop,
  admin;

  /// Peran yang punya keadaan akun baru: belum punya PB, member, atau produk.
  static const canBeFresh = {player, manager, shop};
}

PageRole roleOf(String path) {
  if (path.startsWith('/kenalan') || path.startsWith('/masuk')) {
    return PageRole.guest;
  }
  if (path.startsWith('/admin')) return PageRole.admin;
  if (path.startsWith('/toko-saya')) return PageRole.shop;
  for (final p in ['/kelola', '/member', '/sesi', '/impor']) {
    if (path.startsWith(p)) return PageRole.manager;
  }
  return PageRole.player;
}

Iterable<String> routePaths(List<RouteBase> routes, [String base = '']) sync* {
  for (final route in routes) {
    var here = base;
    if (route is GoRoute) {
      here = route.path.startsWith('/') ? route.path : '$base/${route.path}';
      yield here;
    }
    yield* routePaths(route.routes, here);
  }
}

class _Memberships implements MembershipRepository {
  const _Memberships(this.list);

  final List<Membership> list;

  @override
  List<Membership> forUser(String email, DateTime now) => list;
}

/// Kabar pengurus yang isinya tetap.
class _FixedNews implements ManagerInvites {
  const _FixedNews(this.news);

  final ManagerNews news;

  @override
  Future<ManagerNews> fetch() async => news;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// PB contoh dengan nama yang sangat panjang.
class _LongNames implements PbRepository {
  const _LongNames();

  static String of(String name) => '$name Keluarga Besar Rungkut';

  @override
  Future<List<Pb>> fetchAll() async => [
    for (final pb in await const SeedPbRepository().fetchAll())
      copyPb(pb, name: of(pb.name)),
  ];
}

/// Penjelajah semua halaman, untuk tes yang memeriksa setiap layar.
///
/// Daftar halamannya dibaca dari router, jadi halaman baru otomatis ikut
/// diperiksa.
/// Statistik toko yang lengkap, angkanya besar.
class _FullStats extends Fake implements StatsRepository {
  @override
  Future<void> visit(String shopId) async {}

  @override
  Future<void> impressions(
    List<({String productId, StatSource source})> rows,
  ) async {}

  @override
  Future<List<Interested>> interested(String shopId) async => const [
    Interested(name: 'Raden Hendrawan Kusumaningrat', taps: 12),
  ];

  @override
  Future<ShopStats> stats(String shopId) async {
    final monday = weekStartOf(DateTime.now());
    return ShopStats(
      impressions: 128400,
      visits: 31250,
      taps: 16420,
      contacts: 2710,
      topProducts: const [
        TopProduct(
          productId: 'p1',
          name: 'Raket Falcon 80 Edisi Juara Dunia',
          taps: 6100,
          contacts: 1200,
        ),
      ],
      weekly: [
        for (var i = 0; i < 8; i++)
          WeekStat(
            weekStart: DateTime(monday.year, monday.month, monday.day - 7 * i),
            impressions: 14000 + 900 * i,
            taps: 1800 + 120 * i,
            contacts: 240 + 30 * i,
          ),
      ],
      sources: const {StatSource.perlengkapan: 9000, StatSource.saran: 7420},
    );
  }
}

class PageWalk {
  PageWalk(this.tester);

  final WidgetTester tester;
  late ProviderContainer c;

  GoRouter get router => c.read(routerProvider);

  /// Keadaan akunnya, lihat [start].
  bool _fresh = false;
  bool _long = false;
  bool _paid = false;

  /// Halaman yang isinya berbeda untuk yang berlangganan.
  static const paidPaths = {
    PageRole.manager: [
      '/kelola/paket',
      '/kelola/laporan-kas',
      '/kelola/rekap-kehadiran',
      '/kelola/pengingat-otomatis',
      '/kelola/iuran',
      '/kelola/member',
      '/sesi/:id/pengeluaran',
    ],
    PageRole.shop: [
      '/toko-saya/statistik',
      '/toko-saya/saran',
      '/toko-saya/pelanggan',
    ],
  };

  /// Semua halaman untuk peran [who]. Akun baru belum punya data, jadi halaman
  /// yang membuka satu data tertentu dilewati.
  List<String> paths(PageRole who) => [
    for (final p in routePaths(router.configuration.routes))
      if (roleOf(p) == who && !(_fresh && p.contains(':'))) p,
  ];

  /// Membuka app sebagai [who]. [fresh]: akun baru, semua daftarnya kosong,
  /// dan belum ada lomba.
  /// [memberships]: PB yang diikuti, pengganti data contoh. [longNames]: nama
  /// PB, member, toko, dan produknya sangat panjang. [managers]: ajakan jadi
  /// pengurus dan jawabannya. [paid]: PB Plus atau langganan toko, dengan
  /// riwayat beberapa bulan.
  Future<void> start(
    PageRole who, {
    required double inset,
    bool fresh = false,
    bool longNames = false,
    bool paid = false,
    List<Membership>? memberships,
    ManagerNews? managers,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    _fresh = fresh;
    _long = longNames;
    _paid = paid;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.padding = FakeViewPadding(top: 32, bottom: inset);
    tester.view.viewPadding = FakeViewPadding(top: 32, bottom: inset);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          if (who == PageRole.guest)
            introEnabledProvider.overrideWithValue(true),
          if (who == PageRole.admin) isAdminProvider.overrideWith((_) => true),
          if (fresh)
            localStoreProvider.overrideWithValue(
              MemoryLocalStore({CacheKeys.competitions: '[]'}),
            ),
          if (longNames)
            pbRepositoryProvider.overrideWithValue(const _LongNames()),
          if (managers != null)
            managerInvitesProvider.overrideWithValue(_FixedNews(managers)),
          if (paid && who == PageRole.shop)
            statsRepositoryProvider.overrideWithValue(_FullStats()),
          if (fresh ? const <Membership>[] : memberships case final list?)
            membershipRepositoryProvider.overrideWithValue(_Memberships(list)),
        ],
        child: const YukBadminApp(),
      ),
    );
    c = ProviderScope.containerOf(tester.element(find.byType(YukBadminApp)));
    if (who != PageRole.guest) c.read(sessionProvider.notifier).signInDemo();
    // Jaraknya ikut tertulis di kartu PB, produk, dan toko.
    if (!fresh) {
      c
          .read(playerLocationProvider.notifier)
          .set(
            PlayerLocation(
              latitude: -6.2088,
              longitude: 106.8456,
              name: longNames ? 'GOR Universitas Negeri Jakarta' : 'GOR Tebet',
              area: 'Setiabudi, Jakarta Selatan',
            ),
          );
    }
    await tester.pumpAndSettle();
    if (who == PageRole.manager) await _seedPb();
    if (who == PageRole.shop) await _seedShop();
  }

  Future<void> _seedPb() async {
    final pbs = await tester.runAsync(
      (_long ? const _LongNames() : const SeedPbRepository()).fetchAll,
    );
    final n = c.read(manageProvider.notifier);
    final pb = pbs!.firstWhere((p) => p.id == 'pb-smash-surabaya');
    n.registerPb(
      _paid
          ? copyPb(pb, plusUntil: DateTime.now().add(const Duration(days: 200)))
          : pb,
    );
    if (_fresh) {
      await tester.pumpAndSettle();
      return;
    }
    final ids = [
      for (final name in ['Andi', 'Budi', 'Citra', 'Dewi', 'Eko', 'Fajar'])
        n
            .addMember(
              name: _long ? '$name Nugroho Wicaksono Kusumawardhana' : name,
              type: MemberType.tetap,
              level: Level.c,
              whatsapp: '6281234567890',
            )
            .id,
    ];
    final now = c.read(nowProvider)();
    if (_paid) {
      for (final (i, weeks) in [18, 14, 10, 6, 5, 3, 2].indexed) {
        final old = n.addEvent(
          title: 'Latihan rutin',
          start: DateTime(now.year, now.month, now.day - 7 * weeks, 19),
          durationMinutes: 120,
          venue: 'GOR Kertajaya',
        );
        n.saveAttendance(old.id, ids.take(3 + i % 4).toSet());
        n.billAttendees(old.id);
        n.setPaid(old.id, ids.first, true);
        n.saveExpense(old.id, kind: ExpenseKind.lapangan, amount: 120000);
        n.saveExpense(old.id, kind: ExpenseKind.shuttlecock, amount: 1250000);
      }
    }
    final past = n.addEvent(
      title: 'Latihan rutin',
      start: DateTime(now.year, now.month, now.day - 4, 8),
      durationMinutes: 180,
      venue: 'GOR Kertajaya',
    );
    n.saveAttendance(past.id, ids.take(4).toSet());
    n.billAttendees(past.id);
    await tester.pumpAndSettle();
  }

  Future<void> _seedShop() async {
    final n = c.read(ownShopProvider.notifier);
    await n.register(
      Shop(
        id: 'toko-uji',
        name: _long
            ? 'Toko Perlengkapan Bulutangkis Kertajaya'
            : 'Toko Raket Kertajaya',
        address: 'Jalan Kertajaya 12, Surabaya',
        district: 'Gubeng, Surabaya',
        latitude: -7.2795,
        longitude: 112.7639,
        whatsapp: '6282199990000',
        hours: 'Setiap hari 09.00–21.00',
        description: 'Raket, sepatu, dan senar untuk pemain komunitas.',
      ),
    );
    if (_fresh) {
      await tester.pumpAndSettle();
      return;
    }
    final now = c.read(nowProvider)();
    // Pro: semua layar pelanggan terisi.
    const plan = ShopPlan.pro;
    n.localSendOffer(
      ShopOffer(
        id: 'tawar-1',
        shopId: 'toko-uji',
        plan: plan,
        monthlyPrice: plan.monthlyPrice,
        maxProducts: plan.maxProducts,
        months: 1,
        discount: plan.monthlyPrice,
        total: 0,
        createdAt: now,
      ),
      now,
    );
    n.saveProduct(
      Product(
        id: '',
        shopId: 'toko-uji',
        name: _long ? 'Raket Falcon 80 Edisi Juara Dunia' : 'Raket Falcon 80',
        category: GearCategory.raket,
        price: 450000,
        inStock: true,
        description: 'Nyaman untuk latihan rutin.',
      ),
    );
    await tester.pumpAndSettle();
    final book = c.read(customerBookProvider.notifier);
    final name = _long ? 'Andi Nugroho Wicaksono Kusumawardhana' : 'Andi';
    final service = await book.addService(
      name: name,
      phone: '6281211112222',
      promoOk: true,
      racket: 'Falcon 80',
      item: 'BG-66',
      tension: 24,
      price: 45000,
      promisedAt: now.add(const Duration(days: 1)),
    );
    await book.markDone(service);
    await book.addWait(
      name: 'Sinta',
      phone: '6281233334444',
      promoOk: true,
      item: c.read(ownShopProvider).products.first.name,
      productId: c.read(ownShopProvider).products.first.id,
    );
    await tester.pumpAndSettle();
  }

  /// Mengganti ':id' dengan data contoh. Rute baru yang punya parameter perlu
  /// ditambahkan di sini, kalau tidak tesnya gagal.
  Future<String> _fill(String path) async {
    if (!path.contains(':')) return path;
    final m = c.read(manageProvider);
    Future<String> product() async =>
        (await tester.runAsync(() => c.read(productsProvider.future)))!
            .first
            .id;
    final id = switch (path) {
      '/pb-ku/:pbId' || '/pb/:id' || '/admin/pb/:id' => 'pb-smash-surabaya',
      '/produk/:id' => await product(),
      '/toko/:id' || '/admin/toko/:id' => (await tester.runAsync(
        () => c.read(shopsProvider.future),
      ))!.first.id,
      '/artikel/:id' || '/admin/konten/:id' => 'a-1',
      '/info-lomba/:id' ||
      '/info-lomba/:id/ubah' ||
      '/admin/lomba/:id' => 'l-1',
      '/toko-saya/produk/:id' => c.read(ownShopProvider).products.first.id,
      _ when path.startsWith('/toko-saya/servis/') =>
        c.read(customerBookProvider).services.first.id,
      _ when path.startsWith('/toko-saya/pelanggan/') =>
        c.read(customerBookProvider).customers.first.id,
      '/member/:id' || '/kelola/lihat-member/:id' => m.members.first.id,
      _ when path.startsWith('/sesi/') => m.lastRecorded!.id,
      _ => fail('$path: tambahkan contoh id untuk rute ini di tes ini'),
    };
    return path.replaceFirst(RegExp(':[a-zA-Z]+'), id);
  }

  Future<void> open(String path) async {
    final target = await _fill(path);
    if (path == '/masuk') c.read(introSeenProvider.notifier).markSeen();
    final tab = switch (roleOf(path)) {
      PageRole.guest => path.startsWith('/masuk') ? '/masuk' : '/kenalan',
      PageRole.player => '/beranda',
      PageRole.manager => '/kelola/beranda',
      PageRole.shop => '/toko-saya/produk',
      PageRole.admin => '/admin/konten',
    };
    router.go(tab);
    await tester.pumpAndSettle();
    if (tab != target) {
      if (tabs.contains(target) || roleOf(path) == PageRole.guest) {
        router.go(target);
      } else {
        router.push(target);
      }
      await tester.pumpAndSettle();
    }
    expect(router.state.uri.path, target, reason: '$path tidak terbuka');
  }

  static const tabs = {
    '/beranda',
    '/cari',
    '/cari/peta',
    '/perlengkapan',
    '/akun',
    '/kelola/beranda',
    '/kelola/member',
    '/kelola/jadwal',
    '/kelola/iuran',
    '/kelola/akun',
    '/toko-saya/produk',
    '/toko-saya/pelanggan',
    '/toko-saya/akun',
    '/admin/konten',
    '/admin/pb',
    '/admin/lomba',
    '/admin/toko',
    '/admin/akun',
  };

  /// Menggulir semua isi ke ujung bawah.
  Future<void> toEnd() async {
    for (var i = 0; i < 8; i++) {
      if (!await down(double.infinity)) return;
    }
  }

  /// Menggulir ke bawah sejauh [by]. False kalau sudah di ujung.
  Future<bool> down(double by) async {
    var moved = false;
    for (final e in find.byType(Scrollable).evaluate().toList()) {
      if (!e.mounted) continue;
      final p = ((e as StatefulElement).state as ScrollableState).position;
      if (p.axis != Axis.vertical || !p.hasContentDimensions) continue;
      if (p.pixels < p.maxScrollExtent - 0.5) {
        p.jumpTo((p.pixels + by).clamp(0, p.maxScrollExtent));
        moved = true;
      }
    }
    if (!moved) return false;
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    return true;
  }
}
