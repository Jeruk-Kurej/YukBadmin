import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/money.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart'
    show YbFormHeader;
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Nama sengaja panjang untuk menguji hero di layar kecil.
const _pb = Pb(
  id: 'pb-milikku',
  name: 'PB Persatuan Bulutangkis Kertajaya Raya',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: {MemberType.tetap},
  feePerSession: 150000,
  sessions: [
    PbSession(
      weekday: 3,
      startHour: 19,
      startMinute: 0,
      endHour: 22,
      endMinute: 0,
      venue: 'GOR Uji',
    ),
  ],
  about: '',
  rules: [],
  manager: PbManager(name: 'Bryan Carlie', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

/// Tampilan V5 di layar pengurus: kepala biru malam dan hero berbusur.
void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          nowProvider.overrideWithValue(() => DateTime(2026, 11, 16, 10)),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(manageProvider.notifier)
      ..registerPb(_pb)
      ..addMember(name: 'Andi Pratama', type: MemberType.tetap);
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> go(WidgetTester tester, ProviderContainer c, String path) async {
    c.read(routerProvider).go(path);
    await tester.pumpAndSettle();
  }

  group('beranda pengurus', () {
    testWidgets('memakai hero berbusur dengan angka ringkas', (tester) async {
      final c = await start(tester);
      await go(tester, c, '/kelola/beranda');
      final hero = find.byType(YbArcHero);
      expect(hero, findsOneWidget);
      expect(
        find.descendant(of: hero, matching: find.text(_pb.name)),
        findsOneWidget,
      );
      expect(find.byTooltip('Notifikasi'), findsOneWidget);
      expect(
        find.descendant(
          of: hero,
          matching: find.textContaining('Latihan berikutnya'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('tidak meluber di layar kecil dan teks besar', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      await go(tester, c, '/kelola/beranda');
      expect(find.byType(YbArcHero), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('ringkasan dan daftar iuran', () {
    Future<void> withSessions(
      WidgetTester tester, {
      required Size size,
      required int count,
    }) async {
      final c = await start(tester, size: size);
      final n = c.read(manageProvider.notifier);
      final members = [
        for (var i = 0; i < 8; i++)
          n.addMember(name: 'Member $i', type: MemberType.tetap).id,
      ];
      for (var i = 1; i <= count; i++) {
        final e = n.addEvent(
          title: 'Sesi $i',
          start: DateTime(2026, 11, 15, 8).subtract(Duration(days: i)),
          durationMinutes: 120,
          venue: 'GOR Uji',
        );
        n
          ..saveAttendance(e.id, members.toSet())
          ..billAttendees(e.id);
        for (final id in members.skip(1)) {
          n.setPaid(e.id, id, true);
        }
      }
      await tester.pumpAndSettle();
      await go(tester, c, '/kelola/iuran');
    }

    testWidgets('sesi dibagi sepuluh per halaman, yang terbaru dulu', (
      tester,
    ) async {
      await withSessions(tester, size: const Size(390, 6000), count: 23);
      // Barisnya menyebut tanggal, jadi dikenali lewat kunci sesinya.
      final events = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      ).read(manageProvider).events;
      Finder row(String title) => find.byKey(
        ValueKey('iuran-${events.firstWhere((e) => e.title == title).id}'),
      );
      final rows = find.byWidgetPredicate((w) {
        final key = w.key;
        return key is ValueKey<String> && key.value.startsWith('iuran-');
      });
      expect(rows, findsNWidgets(10));
      expect(row('Sesi 1'), findsOneWidget);
      expect(row('Sesi 11'), findsNothing);
      await tester.tap(find.byTooltip('Halaman berikutnya'));
      await tester.pumpAndSettle();
      expect(row('Sesi 1'), findsNothing);
      expect(row('Sesi 11'), findsOneWidget);
    });

    testWidgets('angka belasan juta: tidak terpotong dan tidak bertumpuk', (
      tester,
    ) async {
      await withSessions(tester, size: const Size(320, 640), count: 15);
      // Yang belum masuk jadi angka besar, yang terkumpul di bawah batangnya.
      final big = find.byWidgetPredicate(
        (w) => w is YbBigMoney && w.amount == 2250000,
      );
      final outstanding = tester.getRect(big);
      final collected = tester.getRect(
        find.text('Rp15.750.000 sudah terkumpul'),
      );
      final total = tester.getRect(find.text('dari Rp18.000.000'));
      expect(outstanding.bottom, lessThan(collected.top));
      expect(collected.overlaps(total), isFalse);
      for (final rect in [outstanding, collected, total]) {
        expect(rect.right, lessThanOrEqualTo(320 - 16));
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('tab Member, Jadwal, Iuran', () {
    const tabs = {
      '/kelola/member': 'Member',
      '/kelola/jadwal': 'Jadwal',
      '/kelola/iuran': 'Iuran',
    };

    testWidgets('memakai kepala biru malam dengan judul tab', (tester) async {
      final c = await start(tester);
      for (final MapEntry(key: path, value: title) in tabs.entries) {
        await go(tester, c, path);
        final header = find.byType(YbNightHeader);
        expect(header, findsOneWidget, reason: path);
        expect(
          find.descendant(of: header, matching: find.text(title)),
          findsOneWidget,
          reason: path,
        );
      }
      await go(tester, c, '/kelola/member');
      expect(
        find.descendant(
          of: find.byType(YbNightHeader),
          matching: find.text('Tambah'),
        ),
        findsOneWidget,
      );
      await go(tester, c, '/kelola/jadwal');
      expect(
        find.descendant(
          of: find.byType(YbNightHeader),
          matching: find.text('Buat sesi'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('tidak meluber di layar kecil dan teks besar', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      for (final path in tabs.keys) {
        await go(tester, c, path);
        expect(find.byType(YbNightHeader), findsOneWidget, reason: path);
        expect(tester.takeException(), isNull, reason: path);
      }
    });
  });

  group('layar tujuan pengurus', () {
    Map<String, String> paths(ProviderContainer c) {
      final state = c.read(manageProvider);
      final member = state.members.single.id;
      final event = state.events.first.id;
      return {
        '/member/$member': 'Detail member',
        '/sesi/$event/iuran': 'Iuran sesi',
        '/sesi/$event/pengeluaran': 'Pengeluaran sesi',
        // Sesinya belum mulai, jadi yang diatur siapa yang ikut.
        '/sesi/$event/ikut': 'Atur yang ikut',
        '/sesi/$event/kehadiran': 'Kehadiran',
        '/sesi/$event/pengingat': 'Kirim pengingat',
        '/kelola/profil': 'Profil PB',
        '/kelola/pengurus': 'Pengurus PB',
        '/kelola/lihat-member': 'Lihat sebagai member',
        '/kelola/sistem-iuran': 'Sistem iuran',
        '/kelola/pembatalan': 'Pembatalan',
        '/impor': 'Impor catatan',
      };
    }

    testWidgets('memakai kepala biru malam, form tetap terang', (tester) async {
      final c = await start(tester);
      await go(tester, c, '/kelola/beranda');
      for (final MapEntry(key: path, value: title) in paths(c).entries) {
        c.read(routerProvider).push(path);
        await tester.pumpAndSettle();
        // Profil PB berkepala sampul foto, bukan biru malam.
        if (path == '/kelola/profil') {
          expect(find.byType(YbNightHeader), findsNothing);
          expect(find.text('Sampul'), findsOneWidget);
          c.read(routerProvider).pop();
          await tester.pumpAndSettle();
          continue;
        }
        final header = find.byType(YbNightHeader);
        expect(header, findsOneWidget, reason: path);
        expect(
          find.descendant(of: header, matching: find.text(title)),
          findsOneWidget,
          reason: path,
        );
        c.read(routerProvider).pop();
        await tester.pumpAndSettle();
      }
      c.read(routerProvider).push('/member/baru');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(YbNightHeader),
          matching: find.text('Tambah member'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('tidak meluber di layar kecil dan teks besar', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      // Layar tujuan dibuka dari dashboard pengurus, seperti di app.
      await go(tester, c, '/kelola/beranda');
      for (final path in paths(c).keys) {
        c.read(routerProvider).push(path);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: path);
        c.read(routerProvider).pop();
        await tester.pumpAndSettle();
      }
    });
  });

  // DESIGN.md §5a: formulir dibuka dengan ikon sorotan dan judul hero.
  group('kepala formulir', () {
    Widget wrap(Widget child) => MaterialApp(
      theme: buildYbTheme(),
      home: Scaffold(body: ListView(children: [child])),
    );

    testWidgets('kepala formulir: ikon limau, judul hero', (tester) async {
      await tester.pumpWidget(
        wrap(
          const YbFormHeader(
            title: 'Tambah member',
            subtitle: 'Isi nama dan level',
          ),
        ),
      );
      expect(find.text('Tambah member'), findsOneWidget);
      expect(find.text('Isi nama dan level'), findsOneWidget);
      expect(find.byTooltip('Kembali'), findsOneWidget);
      final semantics = tester.getSemantics(find.text('Tambah member'));
      expect(semantics.flagsCollection.isHeader, isTrue);
    });

    testWidgets('kepala formulir tanpa tombol kembali, tanpa ikon', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(const YbFormHeader(title: 'Preferensi', back: false)),
      );
      expect(find.byTooltip('Kembali'), findsNothing);
      expect(find.byType(Icon), findsNothing);
      expect(find.text('Preferensi'), findsOneWidget);
    });

    testWidgets('onBack dan trailing', (tester) async {
      var back = 0;
      await tester.pumpWidget(
        wrap(
          YbFormHeader(
            title: 'Daftarkan PB',
            onBack: () => back++,
            trailing: const Text('Lewati'),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Kembali'));
      expect(back, 1);
      expect(find.text('Lewati'), findsOneWidget);
    });

    testWidgets('layar kecil dan teks besar: judul panjang tidak meluber', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        wrap(
          const YbFormHeader(
            title: 'Promosikan lomba badminton kamu',
            subtitle: 'Lombamu tampil di Info lomba dan Beranda pemain.',
            trailing: Text('Lewati'),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('layar kecil dan teks besar: formulir memakai kepala '
        'formulir tanpa luberan', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mapTilesEnabledProvider.overrideWithValue(false),
            // Formulir Tulis artikel dan Tambah lomba hanya untuk admin.
            adminEmailsProvider.overrideWithValue({'bryan@contoh.id'}),
          ],
          child: const YukBadminApp(),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      for (final route in [
        '/preferensi/ubah',
        '/daftar-pb',
        '/member/baru',
        '/admin/konten/baru',
        '/info-lomba/promosi',
        '/admin/lomba/baru',
        '/daftar-toko',
        '/saran',
      ]) {
        // Daftarkan PB hanya untuk yang belum punya PB; Tambah member butuh PB.
        if (route == '/member/baru') {
          c.read(manageProvider.notifier).registerPb(_pb);
          await tester.pumpAndSettle();
        }
        c.read(routerProvider).push(route);
        await tester.pumpAndSettle();
        // Tambah member kini berkepala biru malam.
        expect(
          find.byType(route == '/member/baru' ? YbNightHeader : YbFormHeader),
          findsOneWidget,
          reason: route,
        );
        expect(tester.takeException(), isNull, reason: route);
        c.read(routerProvider).pop();
        await tester.pumpAndSettle();
      }
    });
  });
}
