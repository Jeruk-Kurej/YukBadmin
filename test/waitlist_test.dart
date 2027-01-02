import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/pages/sessions_page.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart'
    show eventFromRow;

const _sys = DuesSystem();
const _fee = 30000;
final _now = DateTime(2026, 12, 7, 10);

SessionEvent _event({int? quota}) => SessionEvent(
  id: 's1',
  title: 'Main bareng',
  start: DateTime(2026, 12, 8, 19),
  durationMinutes: 120,
  venue: 'GOR',
  quota: quota,
);

SessionEvent _join(SessionEvent e, List<String> ids) {
  for (final id in ids) {
    e = e.confirm(id, _sys, _fee);
  }
  return e;
}

void main() {
  group('Daftar tunggu sesi', () {
    test('tanpa kuota semua yang menjawab ikut langsung ikut', () {
      final e = _join(_event(), ['a', 'b', 'c']);
      expect(e.goingCount, 3);
      expect(e.waitlist, isEmpty);
      expect(e.isFull, isFalse);
    });

    test('kuota penuh: yang menjawab ikut masuk daftar tunggu tanpa '
        'tagihan, berurutan', () {
      final e = _join(_event(quota: 2), ['a', 'b', 'c', 'd']);
      expect(e.goingCount, 2);
      expect(e.isFull, isTrue);
      expect(e.rsvps['c'], Rsvp.tunggu);
      expect(e.waitlist, ['c', 'd']);
      expect(e.waitPosition('d'), 2);
      expect(e.waitPosition('a'), isNull);
      expect(e.dues.containsKey('c'), isFalse);
      expect(e.waitingCount, 2);
    });

    test('menjawab ikut dua kali tidak menggandakan antrean', () {
      var e = _join(_event(quota: 1), ['a', 'b']);
      e = e.confirm('b', _sys, _fee);
      expect(e.waitlist, ['b']);
      // Yang sudah ikut tetap ikut walaupun kuota penuh.
      e = e.confirm('a', _sys, _fee);
      expect(e.rsvps['a'], Rsvp.ikut);
    });

    test('yang ikut batal: antrean pertama otomatis masuk, ditagih, dan '
        'ditandai untuk pemberitahuan', () {
      var e = _join(_event(quota: 2), ['a', 'b', 'c', 'd']);
      e = e.cancel('a', _now, _sys, _fee);
      expect(e.rsvps['a'], Rsvp.tidak);
      expect(e.rsvps['c'], Rsvp.ikut);
      expect(e.dues['c']?.amount, _fee);
      expect(e.promoted, {'c'});
      expect(e.waitlist, ['d']);
      expect(e.goingCount, 2);
    });

    test('yang menunggu batal: keluar dari antrean, yang ikut tetap', () {
      var e = _join(_event(quota: 1), ['a', 'b', 'c']);
      e = e.cancel('b', _now, _sys, _fee);
      expect(e.rsvps['b'], Rsvp.tidak);
      expect(e.waitlist, ['c']);
      expect(e.rsvps['a'], Rsvp.ikut);
      expect(e.promoted, isEmpty);
    });

    test('menghapus jawaban yang ikut juga memindahkan antrean', () {
      var e = _join(_event(quota: 1), ['a', 'b']);
      e = e.clearRsvp('a', _sys, _fee);
      expect(e.rsvps.containsKey('a'), isFalse);
      expect(e.rsvps['b'], Rsvp.ikut);
      expect(e.waitlist, isEmpty);
    });

    test('kuota dinaikkan memindahkan antrean, diturunkan tidak '
        'mengeluarkan yang ikut', () {
      var e = _join(_event(quota: 1), ['a', 'b', 'c']);
      e = e.withQuota(2, _sys, _fee);
      expect(e.goingCount, 2);
      expect(e.waitlist, ['c']);
      expect(e.promoted, {'b'});
      e = e.withQuota(1, _sys, _fee);
      expect(e.goingCount, 2);
      expect(e.waitlist, ['c']);
      e = e.withQuota(null, _sys, _fee);
      expect(e.goingCount, 3);
      expect(e.waitlist, isEmpty);
    });

    test('kuota, antrean, dan tanda pemberitahuan tersimpan di JSON', () {
      var e = _join(_event(quota: 1), ['a', 'b', 'c']);
      e = e.cancel('a', _now, _sys, _fee);
      final back = eventFromJson(eventToJson(e));
      expect(back.quota, 1);
      expect(back.waitlist, ['c']);
      expect(back.promoted, {'b'});
      expect(back.rsvps['c'], Rsvp.tunggu);
    });

    test('JSON lama tanpa kuota dan antrean tetap terbaca', () {
      final json = eventToJson(_event())
        ..remove('quota')
        ..remove('waitlist')
        ..remove('promoted');
      final back = eventFromJson(json);
      expect(back.quota, isNull);
      expect(back.waitlist, isEmpty);
      expect(back.promoted, isEmpty);
    });

    test('baris Supabase: antrean urut waktu masuk, tanda pindah dari '
        'promoted_at, kuota terbaca', () {
      final e = eventFromRow({
        'id': 's1',
        'title': 'Main bareng',
        'start_at': '2026-12-08T12:00:00Z',
        'duration_minutes': 120,
        'venue': 'GOR',
        'attendance_saved': false,
        'quota': 2,
        'rsvps': [
          {
            'member_id': 'd',
            'status': 'tunggu',
            'queued_at': '2026-12-07T03:00:00Z',
          },
          {
            'member_id': 'c',
            'status': 'tunggu',
            'queued_at': '2026-12-07T02:00:00Z',
          },
          {'member_id': 'a', 'status': 'ikut', 'promoted_at': null},
          {
            'member_id': 'b',
            'status': 'ikut',
            'promoted_at': '2026-12-07T04:00:00Z',
          },
        ],
      });
      expect(e.quota, 2);
      expect(e.waitlist, ['c', 'd']);
      expect(e.promoted, {'b'});
      expect(e.isFull, isTrue);
    });
  });

  group('Daftar tunggu di layar', () {
    // Senin, 16 November 2026. Sesi PB Uji berikutnya Rabu 18 November.
    final now = DateTime(2026, 11, 16, 10);

    Future<ProviderContainer> start(
      WidgetTester tester, {
      Size size = const Size(390, 844),
      List<Membership>? memberships,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nowProvider.overrideWithValue(() => now),
            if (memberships != null)
              membershipProvider.overrideWith(() => _Fixed(memberships)),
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

    Future<void> tap(WidgetTester tester, Finder finder) async {
      if (finder.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          finder,
          150,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('pratinjau member: kuota penuh, daftar tunggu, lalu '
        'keluar', (tester) async {
      final c = await start(tester);
      final n = c.read(manageProvider.notifier)..registerPb(_pb);
      final andi = n.addMember(name: 'Andi', type: MemberType.tetap);
      final budi = n.addMember(name: 'Budi', type: MemberType.tetap);
      final event = c.read(manageProvider).events.single;
      n.setQuota(event.id, 1);
      n.setRsvp(event.id, budi.id, Rsvp.ikut);

      c.read(routerProvider).push('/kelola/lihat-member/${andi.id}');
      await tester.pumpAndSettle();
      expect(find.text('1 dari 1 pemain'), findsOneWidget);
      // Hanya melihat: menjawabnya dari HP member sendiri.
      expect(find.text('Masuk daftar tunggu'), findsNothing);
      n.setRsvp(event.id, andi.id, Rsvp.ikut);
      await tester.pumpAndSettle();
      expect(c.read(manageProvider).events.single.rsvps[andi.id], Rsvp.tunggu);
      expect(find.text('Antrean ke-1'), findsOneWidget);
      // Belum ditagih selama menunggu.
      expect(find.text('Kirim bukti transfer'), findsNothing);

      n.setRsvp(event.id, andi.id, Rsvp.tidak);
      await tester.pumpAndSettle();
      final after = c.read(manageProvider).events.single;
      expect(after.rsvps[andi.id], Rsvp.tidak);
      expect(after.waitlist, isEmpty);
    });

    testWidgets('pengurus mengisi kuota saat membuat sesi dan mengubahnya; '
        'antrean otomatis masuk', (tester) async {
      final c = await start(tester);
      final n = c.read(manageProvider.notifier)..registerPb(_pb);
      final andi = n.addMember(name: 'Andi', type: MemberType.tetap);
      final budi = n.addMember(name: 'Budi', type: MemberType.tetap);
      final first = c.read(manageProvider).events.single;
      n.setQuota(first.id, 1);
      n.setRsvp(first.id, andi.id, Rsvp.ikut);
      n.setRsvp(first.id, budi.id, Rsvp.ikut);

      c.read(routerProvider).go('/kelola/jadwal');
      await tester.pumpAndSettle();
      expect(find.textContaining('1 dari 1 pemain'), findsOneWidget);

      // Antreannya disebut di halaman sesi.
      await tap(tester, find.text('Buka sesi'));
      expect(find.text('1 ikut'), findsOneWidget);
      expect(find.text('1 menunggu'), findsOneWidget);

      await tap(tester, find.byTooltip('Ubah sesi'));
      await tester.enterText(find.byKey(const Key('kuota')), '0');
      await tap(tester, find.text('Simpan perubahan'));
      expect(find.text('Isi angka minimal 1, atau kosongkan.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('kuota')), '2');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Simpan perubahan'));
      final e = c.read(manageProvider).events.single;
      expect(e.quota, 2);
      expect(e.rsvps[budi.id], Rsvp.ikut);
      expect(e.promoted, {budi.id});
      expect(find.text('2 ikut'), findsOneWidget);
      expect(find.textContaining('menunggu'), findsNothing);
      await tester.tap(find.byTooltip('Kembali').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('2 dari 2 pemain'), findsOneWidget);

      // Kuota di formulir Buat sesi.
      // Tombol di kepala halaman tersembunyi setelah halaman digulir, jadi
      // lembarnya dibuka langsung.
      unawaited(
        showCreateSessionSheet(tester.element(find.byType(SchedulePage))),
      );
      await tester.pumpAndSettle();
      final field = find.byKey(const Key('kuota'));
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.enterText(field, '16');
      await tap(tester, find.widgetWithText(FilledButton, 'Buat sesi').last);
      final created = c.read(manageProvider).events.last;
      expect(created.quota, 16);
    });

    testWidgets('member yang masuk dari daftar tunggu mendapat pemberitahuan '
        'di Beranda, bisa ditutup', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(
        tester,
        size: const Size(320, 640),
        memberships: [_promotedMembership(now)],
      );
      c.read(routerProvider).go('/beranda');
      await tester.pumpAndSettle();
      final text = find.text('Kamu masuk dari daftar tunggu');
      expect(text, findsOneWidget);
      expect(find.text('Main bareng · Selasa, 17 Nov'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, find.byTooltip('Tutup pemberitahuan'));
      expect(text, findsNothing);
      expect(c.read(seenPromotionsProvider), {'pb-smash-surabaya|e-mabar'});
    });
  });
}

class _Fixed extends MembershipNotifier {
  _Fixed(this.items);
  final List<Membership> items;

  @override
  List<Membership> build() => items;

  @override
  Future<void> reload({Set<String>? events}) async {}
}

Membership _promotedMembership(DateTime now) => Membership(
  pbId: 'pb-smash-surabaya',
  memberId: 'aku',
  type: MemberType.tetap,
  fee: _fee,
  events: [
    SessionEvent(
      id: 'e-mabar',
      title: 'Main bareng',
      start: DateTime(2026, 11, 17, 19),
      durationMinutes: 120,
      venue: 'GOR',
      quota: 2,
      rsvps: const {'aku': Rsvp.ikut, 'lain-1': Rsvp.ikut},
      promoted: const {'aku'},
      dues: const {'aku': Due(amount: _fee)},
    ),
  ],
);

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
  paymentInfo: 'Transfer BCA 1234567890 a.n. Bryan',
);
