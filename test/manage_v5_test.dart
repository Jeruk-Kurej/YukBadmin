import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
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
      expect(
        find.descendant(of: hero, matching: find.text('Iuran lunas')),
        findsOneWidget,
      );
      expect(find.byTooltip('Mulai tur pengurus'), findsOneWidget);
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
      expect(find.byType(YbNightHeader), findsNothing);
      expect(find.text('Tambah member'), findsOneWidget);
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
}
