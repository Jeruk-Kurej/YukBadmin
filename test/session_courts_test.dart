import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/manage/pages/manage_shell.dart'
    show formatSessionDate;
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_codec.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/supabase_pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

/// Jumlah lapangan bawaan di Profil PB, lalu lapangan dan kuota per sesi:
/// kuotanya mengikuti 8 orang per lapangan sampai diganti sendiri.

/// Senin, 16 November 2026.
final _now = DateTime(2026, 11, 16, 10);

Pb _pb({int? courts}) => Pb(
  id: 'pb-milikku',
  name: 'PB Uji',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: const {MemberType.tetap},
  feePerSession: 30000,
  sessions: const [
    PbSession(
      weekday: 3,
      startHour: 19,
      startMinute: 0,
      endHour: 21,
      endMinute: 0,
      venue: 'GOR Uji',
    ),
  ],
  about: '',
  rules: const [],
  manager: const PbManager(name: 'Bryan', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
  courts: courts,
);

void main() {
  group('data', () {
    late ProviderContainer c;
    late ManageNotifier n;
    SessionEvent byId(String id) => c.read(manageProvider).eventById(id)!;

    setUp(() {
      c = ProviderContainer(
        overrides: [nowProvider.overrideWithValue(() => _now)],
      );
      addTearDown(c.dispose);
      n = c.read(manageProvider.notifier);
    });

    test('sesi dari jadwal rutin memakai lapangan PB, 8 orang per '
        'lapangan', () {
      n.registerPb(_pb(courts: 3));
      final e = c.read(manageProvider).events.single;
      expect(e.courts, 3);
      expect(e.quota, 24);
    });

    test('PB yang belum mengisi lapangan: sesinya tetap tanpa batas', () {
      n.registerPb(_pb());
      expect(c.read(manageProvider).events.single.quota, isNull);
    });

    test('lapangan sesi bisa beda dari bawaannya, dan ikut ke sesi '
        'berikutnya di seri yang sama', () {
      n.registerPb(_pb(courts: 2));
      final series = n.addEvents(
        title: 'Sparing',
        starts: [DateTime(2026, 11, 20, 19), DateTime(2026, 11, 27, 19)],
        durationMinutes: 120,
        venue: 'GOR Uji',
        courts: 3,
        quota: 24,
      );
      expect(series.map((e) => e.courts), [3, 3]);
      n.editEvent(
        series[0].id,
        title: 'Sparing',
        start: series[0].start,
        durationMinutes: 120,
        venue: 'GOR Uji',
        courts: 4,
        quota: 32,
        withLater: true,
      );
      expect([for (final e in series) byId(e.id).courts], [4, 4]);
      expect([for (final e in series) byId(e.id).quota], [32, 32]);
      // Kuota diubah tanpa menyebut lapangan: lapangannya tetap.
      n.setQuota(series[0].id, 20);
      expect(byId(series[0].id).courts, 4);
    });

    test('lapangan PB tersimpan di HP dan terbaca dari server', () {
      expect(pbFromJson(pbToJson(_pb(courts: 3))).courts, 3);
      expect(pbFromJson(pbToJson(_pb())..remove('courts')).courts, isNull);
      final row = {
        ...manageRows(ManageState(pb: _pb(courts: 4)))['pbs']!.values.single,
        'member_count': 0,
      };
      expect(pbFromRow(row).courts, 4);
      expect(pbFromRow({...row}..remove('courts')).courts, isNull);
    });

    test('tanggal di daftar menyebut tahunnya kalau bukan tahun ini', () {
      final now = DateTime(2026, 12, 28);
      expect(formatSessionDate(DateTime(2026, 12, 31), now), 'Kamis, 31 Des');
      expect(formatSessionDate(DateTime(2027, 1, 6), now), 'Rabu, 6 Jan 2027');
      expect(
        formatSessionDate(DateTime(2025, 12, 31), now),
        'Rabu, 31 Des 2025',
      );
    });

    test('kolom barunya dikirim terpisah, supaya server lama tetap menerima '
        'yang lain', () {
      final before = ManageState(pb: _pb());
      final after = ManageState(pb: copyPb(_pb(), name: 'PB Baru', courts: 2));
      final ops = diffManage(before, after);
      expect(
        [for (final o in ops) o.values],
        [
          {'name': 'PB Baru'},
          {'courts': 2},
        ],
      );
      // PB baru tanpa lapangan: tidak ada kiriman tambahan.
      expect(
        [
          for (final o in diffManage(const ManageState(), before))
            if (o.table == 'pbs') o.values.containsKey('courts'),
        ],
        [false],
      );
    });
  });

  group('layar', () {
    late ProviderContainer c;

    Future<void> start(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      int? courts,
      bool withPb = true,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nowProvider.overrideWithValue(() => _now),
            geocodingProvider.overrideWithValue(const FakeGeocoding()),
          ],
          child: const YukBadminApp(),
        ),
      );
      c = ProviderScope.containerOf(tester.element(find.byType(YukBadminApp)));
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      if (withPb) {
        c.read(manageProvider.notifier).registerPb(_pb(courts: courts));
      }
    }

    Future<void> go(WidgetTester tester, String route) async {
      c.read(routerProvider).go(route);
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    /// Ubah sesi dibuka dari halaman sesinya.
    Future<void> openEdit(WidgetTester tester) async {
      final buka = find.text('Buka sesi');
      await tap(tester, buka.first);
      await tap(tester, find.byTooltip('Ubah sesi'));
    }

    /// Angka lapangan di pengatur; dibacakan "N lapangan".
    Finder courtsShown(int n) => find.byWidgetPredicate(
      (w) => w is Text && w.semanticsLabel == '$n lapangan',
    );

    /// Isi kolom kuota di formulir sesi.
    TextEditingController quota(WidgetTester tester) => tester
        .widget<TextFormField>(find.byKey(const Key('kuota')))
        .controller!;

    testWidgets('Profil PB: jumlah lapangan diisi dan tersimpan', (
      tester,
    ) async {
      await start(tester);
      await go(tester, '/kelola/profil');
      expect(find.text('Lapangan per sesi'), findsOneWidget);
      expect(courtsShown(2), findsOneWidget);
      await tap(tester, find.byTooltip('Tambah lapangan'));
      expect(courtsShown(3), findsOneWidget);
      await tap(tester, find.text('Simpan perubahan'));
      expect(c.read(manageProvider).pb!.courts, 3);
    });

    testWidgets('Buat sesi: lapangan dari Profil PB, kuota mengikuti sampai '
        'diganti sendiri', (tester) async {
      await start(tester, courts: 2);
      await go(tester, '/kelola/jadwal');
      await tap(tester, find.text('Buat sesi'));
      await tester.ensureVisible(find.text('Jumlah lapangan'));
      await tester.pumpAndSettle();
      expect(courtsShown(2), findsOneWidget);
      expect(quota(tester).text, '16');
      expect(
        find.textContaining('Idealnya maksimal 8 orang per lapangan.'),
        findsOneWidget,
      );

      await tap(tester, find.byTooltip('Tambah lapangan'));
      expect(quota(tester).text, '24');
      expect(find.textContaining('Pakai'), findsNothing);

      // Diganti sendiri: tidak ditimpa, tapi bisa disamakan lagi.
      await tester.enterText(find.byKey(const Key('kuota')), '20');
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Tambah lapangan'));
      expect(quota(tester).text, '20');
      await tap(tester, find.text('Pakai 32 orang untuk 4 lapangan'));
      expect(quota(tester).text, '32');

      await tap(tester, find.byTooltip('Kurangi lapangan'));
      expect(quota(tester).text, '24');
      await tap(tester, find.widgetWithText(FilledButton, 'Buat sesi').last);
      final e = c.read(manageProvider).events.last;
      expect(e.courts, 3);
      expect(e.quota, 24);
      expect(find.textContaining('3\u00A0lapangan'), findsOneWidget);
      expect(find.textContaining('dari 24 pemain'), findsOneWidget);
    });

    testWidgets('Ubah sesi: yang tanpa batas tidak diam-diam diberi kuota', (
      tester,
    ) async {
      await start(tester);
      await go(tester, '/kelola/jadwal');
      await openEdit(tester);
      expect(quota(tester).text, '');
      await tap(tester, find.byTooltip('Tambah lapangan'));
      expect(quota(tester).text, '');
      await tap(tester, find.text('Simpan perubahan'));
      final e = c.read(manageProvider).events.single;
      expect(e.courts, 3);
      expect(e.quota, isNull);
    });

    testWidgets('kotak tanggal di Jadwal menyebut bulan dan tahun', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await start(tester, courts: 2);
      await go(tester, '/kelola/jadwal');
      expect(find.text('Rabu'), findsOneWidget);
      expect(find.text('18'), findsOneWidget);
      expect(find.text('Nov 2026'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Rabu, 18 November 2026')),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('halaman PB menyebut berapa lapangan yang biasa dipesan', (
      tester,
    ) async {
      await start(tester, courts: 3);
      await go(tester, '/pb/pb-milikku');
      await tester.scrollUntilVisible(
        find.text('Biasanya 3\u00A0lapangan per sesi.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Biasanya 3\u00A0lapangan per sesi.'), findsOneWidget);
    });

    testWidgets('Daftarkan PB: lapangan diisi bersama jadwal, sesinya '
        'langsung memakainya', (tester) async {
      await start(tester, withPb: false);
      await go(tester, '/daftar-pb');
      Finder field(String hint) => find.widgetWithText(TextFormField, hint);
      await tester.enterText(field('Misal: PB Garuda Muda'), 'PB Uji Coba');
      await pickLocation(tester);
      await tester.ensureVisible(field('Misal: 0812 3456 7890'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Misal: 0812 3456 7890'), '0812 3456 7890');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Lanjut'));
      await tap(tester, find.text('D'));
      await tester.ensureVisible(field('Misal: 150.000'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Misal: 150.000'), '30000');
      await tester.pumpAndSettle();
      expect(find.text('Lapangan per sesi'), findsOneWidget);
      await tap(tester, find.byTooltip('Tambah lapangan'));
      expect(courtsShown(3), findsOneWidget);
      expect(
        find.textContaining('Cukup untuk 24 orang per sesi.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Lanjut'));
      expect(find.textContaining('3 lapangan, kuota 24'), findsOneWidget);
      await tap(tester, find.text('Daftarkan PB'));
      final state = c.read(manageProvider);
      expect(state.pb!.courts, 3);
      expect(state.events.single.courts, 3);
      expect(state.events.single.quota, 24);
    });

    testWidgets('muat di layar kecil dengan huruf besar', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await start(tester, size: const Size(320, 640), courts: 2);
      await go(tester, '/kelola/jadwal');
      expect(tester.takeException(), isNull);
      await openEdit(tester);
      await tester.enterText(find.byKey(const Key('kuota')), '10');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.textContaining('Pakai 16 orang'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
