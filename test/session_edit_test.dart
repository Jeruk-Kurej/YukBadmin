import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Senin, 16 November 2026.
final _now = DateTime(2026, 11, 16, 10);

void main() {
  late ProviderContainer c;
  late ManageNotifier n;

  void open(ProviderContainer container) {
    c = container;
    n = c.read(manageProvider.notifier)..registerPb(_pb);
  }

  SessionEvent byId(String id) => c.read(manageProvider).eventById(id)!;

  group('Ubah sesi', () {
    setUp(() {
      final container = ProviderContainer(
        overrides: [nowProvider.overrideWithValue(() => _now)],
      );
      addTearDown(container.dispose);
      open(container);
    });

    test('semua isinya bisa diubah dan yang ikut tetap terdaftar', () {
      final andi = n.addMember(name: 'Andi', type: MemberType.tetap);
      final e = n.addEvent(
        title: 'Latihan rutin',
        start: DateTime(2026, 11, 18, 19),
        durationMinutes: 120,
        venue: 'GOR Lama',
      );
      n.setRsvp(e.id, andi.id, Rsvp.ikut);
      n.editEvent(
        e.id,
        title: ' Sparing ',
        start: DateTime(2026, 11, 19, 20),
        durationMinutes: 90,
        venue: 'GOR Baru',
        quota: 12,
      );
      final after = byId(e.id);
      expect(after.title, 'Sparing');
      expect(after.start, DateTime(2026, 11, 19, 20));
      expect(after.durationMinutes, 90);
      expect(after.venue, 'GOR Baru');
      expect(after.quota, 12);
      expect(after.rsvps[andi.id], Rsvp.ikut);
      expect(after.createdAt, e.createdAt);
    });

    test('kuota yang ditambah memasukkan daftar tunggu', () {
      final andi = n.addMember(name: 'Andi', type: MemberType.tetap);
      final budi = n.addMember(name: 'Budi', type: MemberType.tetap);
      final e = n.addEvent(
        title: 'Latihan rutin',
        start: DateTime(2026, 11, 18, 19),
        durationMinutes: 120,
        venue: 'GOR',
        quota: 1,
      );
      n.setRsvp(e.id, andi.id, Rsvp.ikut);
      n.setRsvp(e.id, budi.id, Rsvp.ikut);
      n.editEvent(
        e.id,
        title: e.title,
        start: e.start,
        durationMinutes: 120,
        venue: e.venue,
        quota: 2,
      );
      expect(byId(e.id).rsvps[budi.id], Rsvp.ikut);
    });

    test('tanggal dan jam terkunci setelah kehadiran dicatat', () {
      final andi = n.addMember(name: 'Andi', type: MemberType.tetap);
      final e = n.addEvent(
        title: 'Latihan rutin',
        start: DateTime(2026, 11, 15, 19),
        durationMinutes: 120,
        venue: 'GOR',
      );
      n.saveAttendance(e.id, {andi.id});
      n.editEvent(
        e.id,
        title: 'Sparing',
        start: DateTime(2026, 11, 20, 8),
        durationMinutes: 60,
        venue: 'GOR Baru',
        quota: null,
      );
      final after = byId(e.id);
      expect(after.title, 'Sparing');
      expect(after.venue, 'GOR Baru');
      expect(after.start, e.start);
      expect(after.durationMinutes, 120);
    });

    test('sesi berikutnya hanya ikut bagian yang diubah', () {
      final series = n.addEvents(
        title: 'Latihan rutin',
        starts: [
          for (final day in [18, 25]) DateTime(2026, 11, day, 19),
          DateTime(2026, 12, 2, 19),
        ],
        durationMinutes: 120,
        venue: 'GOR',
      );
      n.setQuota(series[2].id, 8);
      expect(n.editableLater(series[1]).map((e) => e.id), [series[2].id]);
      n.editEvent(
        series[1].id,
        title: 'Latihan rutin',
        start: DateTime(2026, 11, 26, 20),
        durationMinutes: 120,
        venue: 'GOR',
        quota: null,
        withLater: true,
      );
      expect(byId(series[0].id).start, DateTime(2026, 11, 18, 19));
      expect(byId(series[1].id).start, DateTime(2026, 11, 26, 20));
      // Bergeser sehari dan sejam seperti yang diubah; kuotanya tetap.
      expect(byId(series[2].id).start, DateTime(2026, 12, 3, 20));
      expect(byId(series[2].id).quota, 8);
    });
  });

  group('Lembar ubah sesi', () {
    Future<void> start(
      WidgetTester tester, {
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [nowProvider.overrideWithValue(() => _now)],
          child: const YukBadminApp(),
        ),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      container.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      open(container);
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

    testWidgets('terisi data sesinya, lalu tersimpan', (tester) async {
      await start(tester);
      final e = n.addEvent(
        title: 'Latihan rutin',
        start: DateTime(2026, 11, 18, 19),
        durationMinutes: 120,
        venue: 'GOR Lama',
        quota: 16,
      );
      c.read(routerProvider).go('/kelola/jadwal');
      await tester.pumpAndSettle();
      expect(find.textContaining('dari 16 pemain'), findsOneWidget);
      await openEdit(tester);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Rabu, 18 November 2026'),
        ),
        findsOneWidget,
      );
      expect(find.text('Ulangi'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'GOR Lama'),
        'GOR Baru',
      );
      await tap(tester, find.text('Simpan perubahan'));
      expect(byId(e.id).venue, 'GOR Baru');
      expect(byId(e.id).quota, 16);
      expect(find.text('Simpan perubahan'), findsNothing);
    });

    testWidgets('sesi berulang ditanya mana yang diubah', (tester) async {
      await start(tester);
      final series = n.addEvents(
        title: 'Latihan rutin',
        starts: [DateTime(2026, 11, 18, 19), DateTime(2026, 11, 25, 19)],
        durationMinutes: 120,
        venue: 'GOR Lama',
      );
      c.read(routerProvider).go('/kelola/jadwal');
      await tester.pumpAndSettle();
      await openEdit(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'GOR Lama'),
        'GOR Baru',
      );
      await tap(tester, find.text('Simpan perubahan'));
      await tap(tester, find.text('Ubah ini dan 1 sesi berikutnya'));
      expect(byId(series[0].id).venue, 'GOR Baru');
      expect(byId(series[1].id).venue, 'GOR Baru');
    });

    testWidgets('sudah dicatat: tanggal terkunci dan dijelaskan, muat di '
        'layar kecil', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await start(tester, size: const Size(320, 640));
      final andi = n.addMember(name: 'Andi', type: MemberType.tetap);
      final e = n.addEvent(
        title: 'Latihan rutin',
        start: DateTime(2026, 11, 16, 7),
        durationMinutes: 120,
        venue: 'GOR',
      );
      n.saveAttendance(e.id, {andi.id});
      c.read(routerProvider).go('/kelola/jadwal');
      await tester.pumpAndSettle();
      // Sesi yang sudah dicatat ada di Riwayat.
      await tap(tester, find.text('Riwayat'));
      await tap(tester, find.text('Latihan rutin'));
      await tap(tester, find.byTooltip('Ubah sesi'));
      expect(
        find.text(
          'Tanggal dan jam terkunci karena kehadirannya sudah dicatat.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}

const _pb = Pb(
  id: 'pb-milikku',
  name: 'PB Uji',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: {MemberType.tetap},
  feePerSession: 150000,
  sessions: [],
  about: '',
  rules: [],
  manager: PbManager(name: 'Bryan Carlie', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
  paymentInfo: 'Transfer BCA 1234567890 a.n. Bryan',
);
