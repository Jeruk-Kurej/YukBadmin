import 'dart:ui' show CheckedState;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/account/data/activity_feed.dart';
import 'package:yukbadmin/features/account/data/push_target.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

/// Pengurus mengikutkan member sebelum hari sesi, yang punya akun maupun yang
/// tidak, lalu tanda hadir di hari sesinya.

/// Senin, 16 November 2026.
final _now = DateTime(2026, 11, 16, 10);

const _pb = Pb(
  id: 'pb-milikku',
  name: 'PB Uji',
  venue: 'GOR Uji',
  district: 'Gubeng',
  area: 'Surabaya',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: {MemberType.tetap},
  feePerSession: 30000,
  sessions: [],
  about: '',
  rules: [],
  manager: PbManager(name: 'Bryan', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

void main() {
  late ProviderContainer c;
  late ManageNotifier n;
  late SessionEvent e;
  late Member andi, budi, citra;

  SessionEvent event() => c.read(manageProvider).eventById(e.id)!;

  void fill({int? quota, DateTime? start}) {
    n = c.read(manageProvider.notifier)..registerPb(_pb);
    andi = n.addMember(name: 'Andi', type: MemberType.tetap);
    budi = n.addMember(name: 'Budi', type: MemberType.tetap);
    citra = n.addMember(name: 'Citra', type: MemberType.tetap);
    e = n.addEvent(
      title: 'Latihan rutin',
      start: start ?? DateTime(2026, 11, 18, 19),
      durationMinutes: 120,
      venue: 'GOR Uji',
      quota: quota,
    );
  }

  group('data', () {
    setUp(() {
      c = ProviderContainer(
        overrides: [nowProvider.overrideWithValue(() => _now)],
      );
      addTearDown(c.dispose);
    });

    test('mengikutkan beberapa member sekaligus menagih mereka dan mencatat '
        'waktunya', () {
      fill();
      final result = n.setGoing(e.id, add: [andi.id, budi.id]);
      expect(result, (joined: 2, waiting: 0));
      expect(event().rsvps, {andi.id: Rsvp.ikut, budi.id: Rsvp.ikut});
      expect(event().dues.keys, [andi.id, budi.id]);
      expect(event().enrolled, {andi.id: _now, budi.id: _now});
    });

    test('kuota penuh: sisanya masuk daftar tunggu', () {
      fill(quota: 1);
      final result = n.setGoing(e.id, add: [andi.id, budi.id, citra.id]);
      expect(result, (joined: 1, waiting: 2));
      expect(event().waitlist, [budi.id, citra.id]);
      expect(event().dues.keys, [andi.id]);
    });

    test('dibatalkan: tagihannya hilang dan antrean terdepan masuk', () {
      fill(quota: 1);
      n.setGoing(e.id, add: [andi.id, budi.id]);
      n.setGoing(e.id, remove: [andi.id]);
      expect(event().rsvps, {andi.id: Rsvp.tidak, budi.id: Rsvp.ikut});
      expect(event().dues.keys, [budi.id]);
      expect(event().enrolled.keys, [budi.id]);
    });

    test('waktunya tersimpan di HP dan terbaca dari server', () {
      fill();
      n.setGoing(e.id, add: [andi.id]);
      expect(eventFromJson(eventToJson(event())).enrolled, {andi.id: _now});
      // Yang menentukan server: tidak pernah dikirim dari app.
      final rows = manageRows(c.read(manageProvider));
      expect(rows['rsvps']!.values.single.keys, [
        'event_id',
        'member_id',
        'status',
      ]);
      final read = eventFromRow({
        ...rows['session_events']!.values.single,
        'rsvps': [
          {
            'member_id': andi.id,
            'status': 'ikut',
            'added_at': '2026-11-16T03:00:00Z',
          },
          {'member_id': budi.id, 'status': 'ikut'},
        ],
      });
      expect(read.enrolled, {andi.id: DateTime.utc(2026, 11, 16, 3).toLocal()});
    });

    group('kabar untuk member', () {
      List<PlayerNotice> notices(SessionEvent event, {DateTime? now}) =>
          playerNotices(
            [
              Membership(
                pbId: _pb.id,
                memberId: andi.id,
                type: MemberType.tetap,
                events: [event],
                fee: 30000,
              ),
            ],
            now ?? _now,
            const {'pb-milikku': 'PB Uji'},
          ).where((n) => n.kind == NoticeKind.enrolled).toList();

      test('menyebut sesi, hari, jam, dan tempatnya', () {
        fill();
        n.setGoing(e.id, add: [andi.id]);
        final notice = notices(event()).single;
        expect(notice.title, 'Kamu diikutkan main di PB Uji 🏸');
        expect(
          notice.message,
          'Latihan rutin Rabu, 18 November 2026, 19.00 di GOR Uji. '
          'Tidak bisa? Ubah di app.',
        );
        expect(notice.route, '/pb-ku/pb-milikku');
        expect(
          noticeSentence(notice, _now).text.replaceAll('\u00A0', ' '),
          'Pengurus mengikutkanmu ke latihan rutin Rabu, 18 November 2026 '
          'jam 19.00. Tidak bisa? Ubah jawabanmu.',
        );
        expect(notice.kind, NoticeKind.enrolled);
      });

      test('daftar tunggu disebut apa adanya', () {
        fill(quota: 1);
        n.setGoing(e.id, add: [budi.id, andi.id]);
        final notice = notices(event()).single;
        expect(notice.title, 'Kamu masuk daftar tunggu PB Uji');
        expect(
          noticeSentence(notice, _now).text.replaceAll('\u00A0', ' '),
          'Pengurus memasukkanmu ke daftar tunggu latihan rutin Rabu, '
          '18 November 2026 jam 19.00. Tidak bisa? Ubah jawabanmu.',
        );
      });

      test('tidak ada lagi setelah sesinya mulai atau member batal', () {
        fill();
        n.setGoing(e.id, add: [andi.id]);
        expect(notices(event(), now: DateTime(2026, 11, 18, 20)), isEmpty);
        n.setGoing(e.id, remove: [andi.id]);
        expect(notices(event()), isEmpty);
      });

      test('notifikasi HP-nya membuka jadwal PB itu', () {
        expect(pushTarget('ikut|pb-7|s-1'), (route: '/pb-ku/pb-7', pbId: null));
      });
    });
  });

  group('layar', () {
    Future<void> start(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      int? quota,
      DateTime? at,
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
      c = ProviderScope.containerOf(tester.element(find.byType(YukBadminApp)));
      c.read(sessionProvider.notifier).signInDemo();
      fill(quota: quota, start: at);
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/kelola/jadwal');
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await reveal(tester, finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Finder row(String name) => find.byKey(ValueKey('baris-$name'));
    // Keterangan di barisnya, bukan tulisan tombol Ikut atau Tidak.
    Finder mark(String name, String label) => find.descendant(
      of: row(name),
      matching: find.byWidgetPredicate(
        (w) => w is Text && w.data == label && w.semanticsLabel == null,
      ),
    );
    Finder going(String name) => find.byKey(ValueKey('ikut-$name'));
    Finder notGoing(String name) => find.byKey(ValueKey('tidak-$name'));
    final save = find.widgetWithText(FilledButton, 'Simpan');
    bool canSave(WidgetTester tester) =>
        tester.widget<FilledButton>(save).onPressed != null;

    // Dari Jadwal: buka sesinya dulu, lalu tombol di halaman sesi.
    Future<void> openFromSchedule(WidgetTester tester, String action) async {
      await tap(tester, find.text('Buka sesi'));
      await tap(tester, find.widgetWithText(FilledButton, action));
    }

    Future<void> openGoing(WidgetTester tester) =>
        openFromSchedule(tester, 'Atur yang ikut');
    // Sesudah disimpan halamannya kembali ke halaman sesi.
    Future<void> reopenGoing(WidgetTester tester) =>
        tap(tester, find.widgetWithText(FilledButton, 'Atur yang ikut'));

    testWidgets('sebelum harinya: pilih nama, lalu ikutkan sekaligus', (
      tester,
    ) async {
      await start(tester);
      await openGoing(tester);
      expect(find.text('Atur yang ikut'), findsWidgets);
      expect(mark('Andi', 'Belum jawab'), findsOneWidget);
      // Belum ada yang dipilih, jadi belum ada yang bisa disimpan.
      expect(canSave(tester), isFalse);

      await tap(tester, going('Andi'));
      await tap(tester, going('Citra'));
      expect(mark('Andi', 'Ikut'), findsOneWidget);
      expect(mark('Budi', 'Belum jawab'), findsOneWidget);
      await tap(tester, save);
      expect(event().rsvps, {andi.id: Rsvp.ikut, citra.id: Rsvp.ikut});
      expect(find.text('2 member ikut.'), findsOneWidget);

      // Dibuka lagi, dan bisa dibatalkan dengan cara yang sama.
      await reopenGoing(tester);
      await tap(tester, notGoing('Citra'));
      expect(mark('Citra', 'Tidak ikut'), findsOneWidget);
      await tap(tester, save);
      expect(event().rsvps[citra.id], Rsvp.tidak);
    });

    testWidgets('kuota penuh dan daftar tunggu dikabarkan', (tester) async {
      await start(tester, quota: 1);
      await openGoing(tester);
      await tap(tester, going('Andi'));
      await tap(tester, going('Budi'));
      expect(
        find.text('Kuotanya 1 orang. Sisanya masuk daftar tunggu.'),
        findsOneWidget,
      );
      await tap(tester, save);
      expect(
        find.text('1 member ikut, 1 masuk daftar tunggu.'),
        findsOneWidget,
      );
      await reopenGoing(tester);
      expect(mark('Budi', 'Daftar tunggu'), findsOneWidget);
    });

    testWidgets('member yang punya akun disebut langsung dikabari', (
      tester,
    ) async {
      await start(tester);
      n.acceptJoin(
        account: 'dewi@contoh.id',
        name: 'Dewi',
        whatsapp: null,
        level: Level.c,
        type: MemberType.tetap,
      );
      await tester.pumpAndSettle();
      await openGoing(tester);
      await tap(tester, going('Dewi'));
      await tap(tester, save);
      expect(
        find.text('1 member ikut. Yang punya akun langsung dikabari.'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: row('Dewi'),
          matching: find.textContaining('Tanpa akun'),
        ),
        findsNothing,
      );
    });

    testWidgets('jawaban member selagi halamannya terbuka tidak membalik '
        'pilihan pengurus', (tester) async {
      await start(tester);
      await openGoing(tester);
      await tap(tester, going('Andi'));
      n.setRsvp(e.id, andi.id, Rsvp.ikut);
      await tester.pumpAndSettle();
      expect(mark('Andi', 'Ikut'), findsOneWidget);
      expect(canSave(tester), isFalse);
    });

    testWidgets('yang sudah bayar ditanya dulu sebelum dibatalkan', (
      tester,
    ) async {
      await start(tester);
      n.setGoing(e.id, add: [andi.id]);
      n.markCash(e.id, andi.id);
      await tester.pumpAndSettle();
      await openGoing(tester);
      await tap(tester, notGoing('Andi'));
      await tap(tester, save);
      expect(find.text('Batalkan yang sudah bayar?'), findsOneWidget);
      expect(event().rsvps[andi.id], Rsvp.ikut);
      await tap(tester, find.text('Ya, batalkan'));
      expect(event().rsvps[andi.id], Rsvp.tidak);
      expect(event().dues[andi.id]!.refund, isNotNull);
    });

    testWidgets('keluar sebelum disimpan ditanya dulu', (tester) async {
      await start(tester);
      await openGoing(tester);
      await tap(tester, going('Andi'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.textContaining('Buang'), findsWidgets);
    });

    testWidgets('di hari sesi: yang hadir bertanda jelas dan terbaca', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await start(tester, at: DateTime(2026, 11, 16, 19));
      n.setGoing(e.id, add: [andi.id]);
      await tester.pumpAndSettle();
      await openFromSchedule(tester, 'Catat kehadiran');
      expect(mark('Andi', 'Hadir'), findsOneWidget);
      expect(mark('Budi', 'Tidak hadir'), findsOneWidget);
      expect(
        tester
            .getSemantics(row('Andi'))
            .getSemanticsData()
            .flagsCollection
            .isChecked,
        CheckedState.isTrue,
      );
      // Barisnya ikut berwarna, bukan hanya tandanya.
      Color? tint(String name) => tester
          .widget<Material>(
            find
                .descendant(of: row(name), matching: find.byType(Material))
                .first,
          )
          .color;
      expect(tint('Andi'), isNot(tint('Budi')));
      await tap(tester, row('Budi'));
      expect(mark('Budi', 'Hadir'), findsOneWidget);
      await tap(tester, find.text('Simpan 2 hadir'));
      expect(event().attendees, {andi.id, budi.id});

      // Dibuka lagi: yang tidak dicentang memang tidak hadir.
      c.read(routerProvider).go('/sesi/${e.id}/kehadiran');
      await tester.pumpAndSettle();
      expect(mark('Citra', 'Tidak hadir'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('muat di layar kecil dengan huruf besar', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await start(tester, size: const Size(320, 640), quota: 1);
      await openGoing(tester);
      await tap(tester, going('Andi'));
      await tap(tester, going('Budi'));
      expect(tester.takeException(), isNull);
    });
  });
}
