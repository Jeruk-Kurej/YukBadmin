import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/competition/data/competition_models.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/manage/pages/sessions_page.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/join_request.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/join_request_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/pb_plus/pb_plus_providers.dart';
import 'package:yukbadmin/features/shop/data/shop_offer.dart';
import 'package:yukbadmin/features/shop/pages/shop_plan_page.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

/// Alur yang aneh saat 19 skenario UAT dicoba di simulator.
/// Jumat, 25 Desember 2026 pukul 10.00.
final _now = DateTime(2026, 12, 25, 10);

const _member = MemberType.tetap;

Pb _pb(
  String id, {
  int fee = 50000,
  Level min = Level.f,
  Level max = Level.s,
}) => Pb(
  id: id,
  name: 'PB $id',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: 0,
  quota: 30,
  minLevel: min,
  maxLevel: max,
  memberTypes: const {MemberType.tetap},
  feePerSession: fee,
  // Rabu malam.
  sessions: const [
    PbSession(
      weekday: 3,
      startHour: 18,
      startMinute: 30,
      endHour: 22,
      endMinute: 0,
      venue: 'GOR Uji',
    ),
  ],
  about: '',
  rules: const [],
  manager: const PbManager(name: 'Pak Uji', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

class _Pbs implements PbRepository {
  const _Pbs(this.list);
  final List<Pb> list;
  @override
  Future<List<Pb>> fetchAll() async => list;
}

/// Server menolak karena permintaannya sudah diputuskan pengurus lain.
class _RejectingJoin extends LocalJoinRequestRepository {
  _RejectingJoin(LocalStore store, DateTime Function() now)
    : super(store, 'uji@contoh.id', now);

  @override
  Future<String> accept(
    String id, {
    String? memberId,
    required MemberType type,
  }) async =>
      throw const PostgrestException(message: 'Permintaan sudah diputuskan.');
}

const _shop = Shop(
  id: 'toko-uji',
  name: 'Toko Uji',
  address: 'Jl. Uji 1',
  district: 'Gubeng',
  whatsapp: '6282199990000',
  hours: 'Setiap hari 09.00–21.00',
  description: '',
);

void main() {
  group('Cari PB', () {
    ProviderContainer open(List<Pb> pbs) {
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(MemoryLocalStore()),
          nowProvider.overrideWithValue(() => _now),
          pbRepositoryProvider.overrideWithValue(_Pbs(pbs)),
        ],
      );
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).signInDemo();
      c.listen(filteredPbProvider, (_, _) {});
      return c;
    }

    test('PB dengan iuran di atas Rp300.000 tetap muncul', () async {
      final c = open([_pb('mahal', fee: 350000)]);
      await c.read(pbListProvider.future);
      expect(c.read(filteredPbProvider).value, hasLength(1));
      // Saringan yang memang membatasi harga tetap berlaku.
      c.read(filterProvider.notifier).set(const PbFilter(maxFee: 200000));
      expect(c.read(filteredPbProvider).value, isEmpty);
    });

    test('yang cocok dengan preferensi tampil lebih dulu', () async {
      final c = open([
        _pb('tinggi', min: Level.b, max: Level.s),
        _pb('cocok', max: Level.d),
        _pb('cocok-juga', max: Level.d),
      ]);
      await c.read(pbListProvider.future);
      c
          .read(preferencesProvider.notifier)
          .save(const PlayerPreferences(level: Level.e));
      expect(c.read(filteredPbProvider).value!.map((p) => p.id), [
        'cocok',
        'cocok-juga',
        'tinggi',
      ]);
    });

    test('saringan tidak terbawa ke akun berikutnya', () async {
      final c = open([_pb('a')]);
      c.read(filterProvider.notifier).set(const PbFilter(levels: {Level.e}));
      c.read(sessionProvider.notifier).signOut();
      expect(c.read(filterProvider).activeCount, 0);
    });
  });

  test('batas bayar lomba tidak lewat hari lombanya', () {
    Competition lomba(DateTime end) => Competition(
      id: 'l-1',
      title: 'Lomba',
      organizer: 'Panitia',
      city: 'Surabaya',
      venue: 'GOR Uji',
      startDate: end,
      endDate: end,
      registrationDeadline: _now,
      categories: 'Ganda putra',
      entryFee: 0,
      contactWhatsapp: '6281234567890',
      status: CompetitionStatus.menungguBayar,
      createdBy: 'a',
      createdAt: _now,
      approvedAt: _now,
    );
    expect(lomba(DateTime(2026, 12, 31)).payDeadline(), DateTime(2026, 12, 31));
    expect(
      lomba(DateTime(2027, 2, 1)).payDeadline(),
      _now.add(const Duration(days: 7)),
    );
  });

  test('harga jutaan tidak ditulis "Rp1.250rb"', () {
    expect(formatRupiahShort(1250000), 'Rp1,25jt');
    expect(formatRupiahShort(2000000), 'Rp2jt');
    expect(formatRupiahShort(1255000), 'Rp1.255.000');
    expect(formatRupiahShort(150000), 'Rp150rb');
  });

  group('di layar', () {
    Future<ProviderContainer> start(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      DateTime? now,
      List<Object> overrides = const [],
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nowProvider.overrideWithValue(() => now ?? _now),
            ...overrides.cast(),
          ],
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

    Future<void> tap(WidgetTester tester, Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    Future<void> go(WidgetTester tester, ProviderContainer c, String to) async {
      c.read(routerProvider).go(to);
      await tester.pumpAndSettle();
    }

    /// Terlihat di layar, bukan sekadar ada di halaman yang bisa digulir.
    void expectOnScreen(WidgetTester tester, Finder f) {
      expect(f, findsOneWidget);
      final rect = tester.getRect(f);
      final screen = Offset.zero & tester.view.physicalSize;
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThan(screen.bottom - 90));
    }

    testWidgets('sesi yang belum harinya: yang ikut diatur, kehadirannya belum '
        'bisa dicatat', (tester) async {
      final c = await start(tester);
      final manage = c.read(manageProvider.notifier)..registerPb(_pb('uji'));
      manage.addMember(name: 'Andi', type: _member);
      SessionEvent at(DateTime start) => manage.addEvent(
        title: 'Latihan',
        start: start,
        durationMinutes: 120,
        venue: 'GOR Uji',
      );
      final later = at(DateTime(2026, 12, 30, 19));
      await go(tester, c, '/kelola/jadwal');
      c.read(routerProvider).push('/sesi/${later.id}/kehadiran');
      await tester.pumpAndSettle();
      expect(
        find.textContaining('dicatat mulai Rabu, 30 Desember 2026.'),
        findsOneWidget,
      );
      expect(find.textContaining('Simpan'), findsNothing);
      // Dari sini diarahkan ke "Atur yang ikut".
      await tap(tester, find.widgetWithText(FilledButton, 'Atur yang ikut'));
      await tap(tester, find.byKey(const ValueKey('ikut-Andi')));
      await tap(tester, find.widgetWithText(FilledButton, 'Simpan'));
      final saved = c.read(manageProvider).eventById(later.id)!;
      expect(saved.goingCount, 1);
      expect(saved.attendanceSaved, isFalse);
      expect(saved.attendees, isEmpty);
      // Sesudah disimpan, layarnya sudah kembali ke Jadwal.
      expect(find.byType(SchedulePage), findsOneWidget);

      // Halaman iurannya juga tidak menjanjikan pencatatan.
      c.read(routerProvider).push('/sesi/${later.id}/iuran');
      await tester.pumpAndSettle();
      expect(find.text('Catat kehadiran'), findsNothing);
      await go(tester, c, '/kelola/jadwal');

      // Hari ini boleh dicatat walau jam mainnya nanti malam.
      final today = at(DateTime(2026, 12, 25, 19));
      c.read(routerProvider).push('/sesi/${today.id}/kehadiran');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('baris-Andi')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan 1 hadir'));
      await tester.pumpAndSettle();
      expect(
        c.read(manageProvider).eventById(today.id)!.attendanceSaved,
        isTrue,
      );
    });

    testWidgets('membuat sesi yang sama dua kali: tanggalnya dilewati', (
      tester,
    ) async {
      // Selasa, 29 Desember: lembar Buat sesi terbuka di hari Rabu.
      final c = await start(tester, now: DateTime(2026, 12, 29, 10));
      // registerPb membuat Latihan rutin Rabu 30 Desember 18.30–22.00.
      c.read(manageProvider.notifier).registerPb(_pb('uji'));
      await go(tester, c, '/kelola/jadwal');
      expect(
        c.read(manageProvider).events.single.start,
        DateTime(2026, 12, 30, 18, 30),
      );

      showCreateSessionSheet(tester.element(find.byType(SchedulePage)));
      await tester.pumpAndSettle();
      // Jam mengikuti jadwal rutin PB di hari itu.
      expect(find.text('18.30'), findsOneWidget);
      expect(find.text('22.00'), findsOneWidget);
      await tap(tester, find.widgetWithText(FilledButton, 'Buat sesi').last);
      expect(
        find.text('Latihan rutin di tanggal dan jam itu sudah ada.'),
        findsOneWidget,
      );
      expect(c.read(manageProvider).events, hasLength(1));

      await tap(tester, find.byKey(const Key('ulangi')));
      expect(find.textContaining('1 tanggal dilewati'), findsOneWidget);
      await tap(tester, find.widgetWithText(FilledButton, 'Buat sesi').last);
      final starts = c.read(manageProvider).events.map((e) => e.start);
      expect(starts.toSet(), hasLength(starts.length));
      expect(starts.length, greaterThan(1));
    });

    testWidgets('produk kurang isian: galatnya langsung terlihat', (
      tester,
    ) async {
      final c = await start(tester, size: const Size(390, 700));
      await c.read(ownShopProvider.notifier).register(_shop);
      await go(tester, c, '/toko-saya/produk');
      c.read(routerProvider).push('/toko-saya/produk/baru');
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Raket Uji 80');
      await tester.enterText(fields.at(1), '450000');
      // Menu tempel dari kolom yang aktif menutupi bar tombol.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan produk'));
      await tester.pumpAndSettle();
      expectOnScreen(tester, find.textContaining('Lengkapi berat'));

      // Nama lebih dari batas server tidak bisa diketik.
      await tester.enterText(fields.at(0), 'a' * 120);
      expect(
        tester.widget<TextFormField>(fields.at(0)).controller!.text,
        hasLength(80),
      );
    });

    testWidgets('lomba kurang isian: digulir ke galat pertama', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).push('/info-lomba/promosi');
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();
      expectOnScreen(tester, find.textContaining('Tambahkan poster'));
    });

    testWidgets('Daftar PB: kolom yang belum disentuh tidak merah', (
      tester,
    ) async {
      final c = await start(tester);
      c.read(routerProvider).push('/daftar-pb');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'PB Baru');
      await tester.pumpAndSettle();
      expect(find.textContaining('Isi nomor ponsel yang benar'), findsNothing);
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Isi nomor ponsel yang benar'),
        findsOneWidget,
      );
    });

    testWidgets('Buat sekarang: ajakan melengkapi iuran hilang sendiri', (
      tester,
    ) async {
      final c = await start(
        tester,
        overrides: [
          geocodingProvider.overrideWithValue(const FakeGeocoding()),
          mapTilesEnabledProvider.overrideWithValue(false),
        ],
      );
      c.read(routerProvider).push('/daftar-pb');
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'PB Baru');
      await pickLocation(tester, 'GOR Uji');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Misal: 0812 3456 7890'),
        '081234567890',
      );
      await tap(tester, find.text('Buat sekarang'));
      expect(find.textContaining('Iurannya masih Rp0'), findsOneWidget);
      expect(find.text('Lengkapi'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Lengkapi'), findsNothing);
    });

    // Formulir, tombol simpan, galat kolom pertama, dan isian yang benar.
    for (final (name, route, save, error, value) in [
      (
        'toko',
        '/daftar-toko',
        'Ajukan kerja sama',
        'Isi nama toko, minimal 3 huruf.',
        'Toko Uji',
      ),
      ('member', '/member/baru', 'Simpan', 'Isi nama member.', 'Andi'),
    ]) {
      testWidgets('formulir $name: galat hilang begitu isiannya dibetulkan', (
        tester,
      ) async {
        final c = await start(tester);
        c.read(manageProvider.notifier).registerPb(_pb('uji'));
        c.read(routerProvider).push(route);
        await tester.pumpAndSettle();
        final field = find.byType(TextFormField).first;
        // Baru mengetik: belum ditegur.
        await tester.enterText(field, 'A');
        await tester.pumpAndSettle();
        expect(find.text(error), findsNothing);

        await tester.tap(find.text(save));
        await tester.pumpAndSettle();
        expect(find.text(error), findsOneWidget);
        await tester.enterText(field, value);
        await tester.pumpAndSettle();
        expect(find.text(error), findsNothing);
      });
    }

    testWidgets('toko yang baru mengajukan tahu pengajuannya ditinjau', (
      tester,
    ) async {
      final c = await start(tester);
      await c.read(ownShopProvider.notifier).register(_shop);
      await go(tester, c, '/toko-saya/produk');
      expect(find.text('Pengajuan sedang ditinjau'), findsOneWidget);
      expect(find.text('Aktifkan'), findsNothing);
      await tap(tester, find.text('Lihat pengajuan'));
      expect(c.read(routerProvider).state.uri.path, '/toko-saya/pengajuan');
      c.read(routerProvider).push('/toko-saya/paket');
      await tester.pumpAndSettle();
      // Belum punya paket, jadi belum ada yang diganti.
      expect(find.text('Minta ganti paket'), findsNothing);
      expect(find.text('Minta paket'), findsOneWidget);
    });

    testWidgets('masa coba bisa meminta paket yang sama', (tester) async {
      final c = await start(tester);
      final own = c.read(ownShopProvider.notifier);
      await own.register(_shop);
      own.localSendOffer(
        ShopOffer(
          id: 'coba',
          shopId: _shop.id,
          plan: ShopPlan.plus,
          monthlyPrice: 49000,
          maxProducts: 10,
          months: 1,
          discount: 49000,
          total: 0,
          createdAt: _now,
        ),
        _now,
      );
      await go(tester, c, '/toko-saya/produk');
      c.read(routerProvider).push('/toko-saya/paket');
      await tester.pumpAndSettle();
      // 25 Des ke 25 Jan: 31 hari, sama dengan hitungan PB Plus.
      expect(find.text('31'), findsOneWidget);
      expect(find.text('hari lagi'), findsOneWidget);
      expect(find.byType(ShopPlanPage), findsOneWidget);
      await reveal(tester, find.textContaining('Minta ganti').last);
      await tester.tap(find.textContaining('Minta ganti').last);
      await tester.pumpAndSettle();
      expect(find.text('Kirim permintaan'), findsOneWidget);
    });

    testWidgets('pengurus membuka Lombaku dan melihat permintaan gabung', (
      tester,
    ) async {
      final c = await start(tester);
      c.read(manageProvider.notifier).registerPb(_pb('uji'));
      final pbId = c.read(manageProvider).pb!.id;
      final repo = c.read(joinRequestRepositoryProvider);
      expect(repo, isA<LocalJoinRequestRepository>());
      await repo.create(pbId: pbId, name: 'Sinta', whatsapp: '081234567891');
      await c.read(joinRequestsProvider.notifier).refresh();
      await go(tester, c, '/kelola/beranda');
      // Di dasbor permintaannya jadi angka di lonceng.
      expect(find.byTooltip('Notifikasi, 1 perlu tindakan'), findsOneWidget);

      await go(tester, c, '/kelola/akun');
      await tap(tester, find.text('Lombaku'));
      expect(c.read(routerProvider).state.uri.path, '/lombaku');
    });

    testWidgets('gagal menerima permintaan gabung: pesannya terlihat', (
      tester,
    ) async {
      final c = await start(
        tester,
        overrides: [
          joinRequestRepositoryProvider.overrideWith(
            (ref) => _RejectingJoin(ref.watch(localStoreProvider), () => _now),
          ),
        ],
      );
      c.read(manageProvider.notifier).registerPb(_pb('uji'));
      await c
          .read(joinRequestRepositoryProvider)
          .create(
            pbId: c.read(manageProvider).pb!.id,
            name: 'Sinta',
            whatsapp: '081234567891',
          );
      await c.read(joinRequestsProvider.notifier).refresh();
      await go(tester, c, '/kelola/member');
      await tap(tester, find.text('Jawab'));
      await tap(tester, find.widgetWithText(FilledButton, 'Terima').last);
      expect(
        find.text('Permintaan sudah diputuskan.').hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('Simpan member ditekan dua kali tetap satu member', (
      tester,
    ) async {
      // Status paket dari server datang terlambat.
      final c = await start(
        tester,
        overrides: [
          pbPlusStatusProvider.overrideWith((ref) async {
            await Future<void>.delayed(const Duration(milliseconds: 300));
            return null;
          }),
        ],
      );
      c.read(manageProvider.notifier).registerPb(_pb('uji'));
      await go(tester, c, '/kelola/member');
      c.read(routerProvider).push('/member/baru');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Andi');
      await tester.pumpAndSettle();
      // Status paketnya masih dimuat saat tombol ditekan.
      c.invalidate(pbPlusStatusProvider);
      await tester.tap(find.text('Simpan'));
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(c.read(manageProvider).members, hasLength(1));
    });
  });
}
