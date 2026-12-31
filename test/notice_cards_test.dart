import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/account/data/activity_feed.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/data/club_repository.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_codec.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart'
    show nowProvider;
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Rabu, 23 Desember 2026 pukul 15.00.
final _now = DateTime(2026, 12, 23, 15);

PlayerNotice _notice(String pbId, Duration ago, {String title = 'Kabar'}) =>
    PlayerNotice(
      pbId: pbId,
      title: title,
      message: 'Isi',
      time: _now.subtract(ago),
      kind: NoticeKind.reminder,
    );

SessionEvent _session(
  DateTime start, {
  String title = 'Latihan rutin',
  DateTime? createdAt,
  Due? due,
  Map<String, Rsvp> rsvps = const {},
  int? quota,
}) => SessionEvent(
  id: 's-${start.toIso8601String()}',
  title: title,
  start: start,
  durationMinutes: 120,
  venue: 'GOR Sudirman',
  createdAt: createdAt,
  dues: {'m1': ?due},
  rsvps: rsvps,
  quota: quota,
);

List<PlayerNotice> _of(
  List<SessionEvent> events, {
  List<(String, DateTime)> followUps = const [],
  List<({String pbId, bool accepted, DateTime at})> joins = const [],
}) => playerNotices(
  [
    if (events.isNotEmpty)
      Membership(
        pbId: 'freak',
        memberId: 'm1',
        type: MemberType.tetap,
        events: events,
        fee: 30000,
        // "Pengurus mengingatkan" hanya dari PB Plus.
        plusUntil: DateTime(2028),
      ),
  ],
  _now,
  const {'freak': 'PB Freak'},
  followUps: followUps,
  joins: joins,
);

void main() {
  group('kartu Notifikasi', () {
    List<List<String>> ids(List<NoticeCard> cards) => [
      for (final c in cards) [c.pbId, for (final n in c.notices) n.title],
    ];

    test('kabar berurutan dari PB yang sama jadi satu kartu', () {
      final cards = noticeCards([
        _notice('east', const Duration(days: 2), title: 'c'),
        _notice('freak', const Duration(days: 1), title: 'b'),
        _notice('freak', const Duration(minutes: 5), title: 'a'),
      ], _now);
      expect(ids(cards.recent), [
        ['freak', 'a', 'b'],
        ['east', 'c'],
      ]);
      expect(cards.older, isEmpty);
    });

    test('PB lain di tengahnya memisahkan kartu', () {
      final cards = noticeCards([
        _notice('freak', const Duration(days: 1), title: 'kehadiran'),
        _notice('freak', const Duration(days: 3), title: 'iuran'),
        _notice('east', const Duration(days: 2), title: 'iuran'),
      ], _now);
      expect(ids(cards.recent), [
        ['freak', 'kehadiran'],
        ['east', 'iuran'],
        ['freak', 'iuran'],
      ]);
    });

    test('lewat seminggu pindah ke bawah garis dan tidak digabung', () {
      final cards = noticeCards([
        _notice('freak', const Duration(days: 1), title: 'baru'),
        _notice('freak', const Duration(days: 7), title: 'pas seminggu'),
        _notice('freak', const Duration(days: 8), title: 'lama'),
      ], _now);
      expect(ids(cards.recent), [
        ['freak', 'baru', 'pas seminggu'],
      ]);
      expect(ids(cards.older), [
        ['freak', 'lama'],
      ]);
    });

    test('kabar lama digabung per minggu, jeda lebih jauh dipisah', () {
      final cards = noticeCards([
        _notice('freak', const Duration(days: 8), title: 'a'),
        _notice('freak', const Duration(days: 15), title: 'b'),
        _notice('freak', const Duration(days: 30), title: 'c'),
      ], _now);
      expect(ids(cards.older), [
        ['freak', 'a', 'b'],
        ['freak', 'c'],
      ]);
    });

    test('waktu yang sama: PB yang sama tetap berdampingan', () {
      const ago = Duration(hours: 1);
      final cards = noticeCards([
        _notice('freak', ago, title: 'a'),
        _notice('east', ago, title: 'b'),
        _notice('freak', ago, title: 'c'),
      ], _now);
      expect(cards.recent, hasLength(2));
      expect(cards.recent.map((c) => c.notices.length), containsAll([1, 2]));
    });

    test('dua pengingat sekaligus: sesi yang lebih baru di atas', () {
      final reminded = _now.subtract(const Duration(minutes: 3));
      final cards = noticeCards(
        _of([
          for (final day in [8, 15])
            _session(
              DateTime(2026, 12, day, 19),
              due: Due(amount: 30000, remindedAt: reminded),
            ),
        ]),
        _now,
      );
      expect(
        [for (final n in cards.recent.single.notices) n.event!.start.day],
        [15, 8],
      );
    });
  });

  group('kapan kabarnya sampai', () {
    test('ajakan muncul dua hari sebelum main, atau saat sesinya dibuat', () {
      final start = DateTime(2026, 12, 24, 19);
      expect(_of([_session(start)]).single.arrived, DateTime(2026, 12, 22, 19));
      expect(
        _of([_session(start, createdAt: DateTime(2026, 11))]).single.arrived,
        DateTime(2026, 12, 22, 19),
      );
      final made = DateTime(2026, 12, 23, 9);
      expect(_of([_session(start, createdAt: made)]).single.arrived, made);
    });

    test('tagihan sesi mendatang tidak tertulis kapan datangnya', () {
      final notice = _of([
        _session(
          DateTime(2026, 12, 26, 8),
          due: const Due(amount: 30000),
          rsvps: {'m1': Rsvp.ikut},
        ),
      ]).single;
      expect(notice.kind, NoticeKind.unpaid);
      expect(notice.arrivalKnown, isFalse);
      expect(notice.arrived.isAfter(_now), isFalse);
      expect(noticeAge(notice, _now), isNull);
    });

    test('bukti ditolak: waktunya tidak diaku-aku', () {
      final notice = _of([
        _session(
          DateTime(2026, 12, 8, 19),
          due: Due(
            amount: 30000,
            proof: PaymentProof(
              path: '/a.jpg',
              sentAt: DateTime(2026, 12, 20, 9),
              status: ProofStatus.ditolak,
            ),
          ),
        ),
      ]).single;
      expect(notice.arrivalKnown, isFalse);
      expect(notice.arrived, DateTime(2026, 12, 20, 9));
    });

    test('tulisan waktunya', () {
      String? age(Duration ago) => noticeAge(_notice('a', ago), _now);
      expect(age(const Duration(minutes: 59)), 'baru saja');
      expect(age(const Duration(hours: 3)), '3\u00A0jam lalu');
      expect(age(const Duration(days: 7)), '7\u00A0hari lalu');
      expect(age(const Duration(days: 15)), '8\u00A0Des');
      expect(age(const Duration(days: 365)), '23\u00A0Des 2025');
    });

    test('waktu sesi dibuat ikut tersimpan', () {
      final made = DateTime(2026, 12, 20, 9);
      final event = _session(DateTime(2026, 12, 24, 19), createdAt: made);
      expect(eventFromJson(eventToJson(event)).createdAt, made);
      expect(event.copyWith(courts: 3).createdAt, made);
      // Data tersimpan dari versi lama belum punya waktunya.
      expect(
        eventFromJson({...eventToJson(event)}..remove('createdAt')).createdAt,
        isNull,
      );
      expect(
        eventFromRow({
          'id': 's1',
          'title': 'Latihan rutin',
          'start_at': '2026-12-24T12:00:00Z',
          'duration_minutes': 120,
          'venue': 'GOR Sudirman',
          'attendance_saved': false,
          'created_at': '2026-12-20T02:00:00Z',
        }).createdAt,
        DateTime.utc(2026, 12, 20, 2).toLocal(),
      );
    });
  });

  group('kalimatnya', () {
    String say(SessionEvent e) {
      final s = noticeSentence(_of([e]).single, _now);
      return s.overdue == null ? s.text : '${s.text} *${s.overdue}*';
    }

    test('iuran menyebut batas bayarnya, atau sudah telat berapa hari', () {
      Due due() => const Due(amount: 30000);
      expect(
        say(_session(DateTime(2026, 12, 8, 19), due: due())),
        'Iuran latihan rutin Selasa, 8\u00A0Desember\u00A02026 belum dibayar, '
        '*telat\u00A015\u00A0hari*',
      );
      // Mulai pagi ini, jadi baru lewat hari ini.
      expect(
        say(_session(DateTime(2026, 12, 23, 8), due: due())),
        'Iuran latihan rutin Rabu, 23\u00A0Desember\u00A02026 belum dibayar, '
        '*sudah lewat batasnya*',
      );
      expect(
        say(
          _session(
            DateTime(2026, 12, 25, 19),
            due: due(),
            rsvps: {'m1': Rsvp.ikut},
          ),
        ),
        'Iuran latihan rutin Jumat, 25\u00A0Desember\u00A02026 belum dibayar. '
        'Batas bayarnya Jumat, 25 Desember 2026, 19.00.',
      );
    });

    test('ajakan main menyebut harinya seperti orang bicara', () {
      expect(
        say(_session(DateTime(2026, 12, 24, 19))),
        'Besok jam\u00A019.00 latihan rutin di GOR Sudirman. Bisa ikut?',
      );
      expect(
        say(_session(DateTime(2026, 12, 23, 19), title: 'Sparing')),
        'Hari ini jam\u00A019.00 sparing di GOR Sudirman. Bisa ikut?',
      );
      expect(
        say(_session(DateTime(2026, 12, 25, 8), title: 'Jaya Cup')),
        'Lusa jam\u00A008.00 Jaya Cup di GOR Sudirman. Bisa ikut?',
      );
      expect(
        say(
          _session(
            DateTime(2026, 12, 24, 19),
            quota: 1,
            rsvps: {'lain': Rsvp.ikut},
          ),
        ),
        'Besok jam\u00A019.00 latihan rutin di GOR Sudirman. '
        'Kuotanya penuh, mau masuk daftar tunggu?',
      );
    });

    // Dekat pergantian tahun, "8 Desember" saja bisa rancu.
    test('kabar di HP menyebut tanggal lengkap dengan tahun', () {
      String body(Due due) =>
          _of([_session(DateTime(2026, 12, 8, 19), due: due)]).single.message;
      expect(
        body(const Due(amount: 30000)),
        'PB Freak · Latihan rutin, Selasa, 8 Desember 2026.',
      );
      expect(
        body(Due(amount: 30000, remindedAt: DateTime(2026, 12, 9))),
        'Rp30.000 untuk Latihan rutin, Selasa, 8 Desember 2026 belum dibayar.',
      );
    });

    test('bukti yang belum diterima menyebut alasannya', () {
      SessionEvent rejected(String? reason) => _session(
        DateTime(2026, 12, 8, 19),
        due: Due(
          amount: 30000,
          proof: PaymentProof(
            path: '/a.jpg',
            sentAt: _now,
            status: ProofStatus.ditolak,
            reason: reason,
          ),
        ),
      );
      expect(
        say(rejected('Nominal tidak terbaca')),
        'Bukti transfer iuran latihan rutin Selasa, '
        '8\u00A0Desember\u00A02026 belum diterima pengurus. '
        'Alasannya: Nominal tidak terbaca.',
      );
      expect(
        say(rejected(null)),
        'Bukti transfer iuran latihan rutin Selasa, '
        '8\u00A0Desember\u00A02026 belum diterima pengurus.',
      );
    });

    test('iuran lunas dan PB yang belum membalas', () {
      expect(
        say(
          _session(
            DateTime(2026, 12, 19, 8),
            title: 'Sparing',
            due: Due(amount: 30000, paid: true, paidAt: _now),
          ),
        ),
        'Iuran Rp30.000 untuk sparing Sabtu, 19\u00A0Desember\u00A02026 '
        'sudah lunas.',
      );
      final notice = _of(
        const [],
        followUps: [('freak', _now.subtract(const Duration(days: 3)))],
      ).single;
      expect(
        noticeSentence(notice, _now).text,
        'Pengurus belum membalas sejak kamu hubungi 3\u00A0hari lalu. Coba '
        'hubungi lagi, atau tandai kalau sudah dibalas.',
      );
      expect(notice.arrived, _now.subtract(const Duration(days: 1)));
    });

    test('permintaan gabung yang sudah dijawab pengurus', () {
      PlayerNotice answered({required bool accepted}) => _of(
        const [],
        joins: [
          (
            pbId: 'freak',
            accepted: accepted,
            at: _now.subtract(const Duration(hours: 2)),
          ),
        ],
      ).single;

      final yes = answered(accepted: true);
      expect(yes.kind, NoticeKind.joinAccepted);
      expect(yes.title, 'Kamu diterima di PB Freak 🎉');
      expect(
        noticeSentence(yes, _now).text,
        'Kamu diterima! Jadwal dan iurannya sudah ada di PB-ku.',
      );
      expect(yes.route, '/pb-ku/freak');
      expect(noticeAge(yes, _now), '2\u00A0jam lalu');

      final no = answered(accepted: false);
      expect(no.kind, NoticeKind.joinDeclined);
      expect(
        noticeSentence(no, _now).text,
        'Permintaan gabungmu belum diterima. Tanya dulu ke pengurusnya, lalu '
        'kirim lagi.',
      );
      expect(no.route, '/pb/freak');
      expect(
        noticeContents([yes, no]),
        '1\u00A0permintaan diterima, 1\u00A0permintaan ditolak',
      );
    });

    test('isi yang dilipat disebut, iuran lebih dulu', () {
      expect(
        noticeContents(
          _of([
            _session(DateTime(2026, 12, 24, 19)),
            _session(DateTime(2026, 12, 8, 19), due: const Due(amount: 30000)),
            _session(
              DateTime(2026, 12, 15, 19),
              due: Due(amount: 30000, remindedAt: _now),
            ),
            _session(
              DateTime(2026, 12, 19, 8),
              due: Due(amount: 30000, paid: true, paidAt: _now),
            ),
          ]),
        ),
        '2\u00A0iuran belum dibayar, 1\u00A0ajakan main, 1\u00A0iuran lunas',
      );
    });
  });

  group('halaman Notifikasi', () {
    Due reminded(int hoursAgo) => Due(
      amount: 30000,
      remindedAt: _now.subtract(Duration(hours: hoursAgo)),
    );

    Future<void> open(
      WidgetTester tester,
      List<SessionEvent> events, {
      double width = 390,
      double textScale = 1,
    }) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nowProvider.overrideWithValue(() => _now),
            membershipRepositoryProvider.overrideWithValue(_Club(events)),
          ],
          child: const YukBadminApp(),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/notifikasi');
      await tester.pumpAndSettle();
    }

    testWidgets('dua kabar dari satu PB langsung terlihat semua', (
      tester,
    ) async {
      await open(tester, [
        _session(DateTime(2026, 12, 8, 19), due: reminded(1)),
        _session(DateTime(2026, 12, 15, 19), due: reminded(2)),
      ]);
      expect(find.text('PB Kok Kuning'), findsOneWidget);
      expect(find.text('Bayar'), findsNWidgets(2));
      expect(find.textContaining('kabar lagi'), findsNothing);
      expect(find.text('Tutup'), findsNothing);
    });

    testWidgets('layar sempit: waktunya di bawah nama PB, bukan di samping', (
      tester,
    ) async {
      final events = [_session(DateTime(2026, 12, 8, 19), due: reminded(23))];
      Rect at(String text) => tester.getRect(find.text(text));

      await open(tester, events);
      expect(
        at('23\u00A0jam lalu').left,
        greaterThan(at('PB Kok Kuning').right),
      );

      await tester.pumpWidget(const SizedBox());
      await open(tester, events, width: 320, textScale: 1.3);
      expect(at('23\u00A0jam lalu').left, at('PB Kok Kuning').left);
      expect(
        at('23\u00A0jam lalu').top,
        greaterThanOrEqualTo(at('PB Kok Kuning').bottom),
      );
    });

    testWidgets('tiga kabar dilipat, bisa dibuka dan ditutup lagi', (
      tester,
    ) async {
      await open(tester, [
        _session(DateTime(2026, 12, 8, 19), due: reminded(1)),
        _session(DateTime(2026, 12, 15, 19), due: reminded(2)),
        _session(DateTime(2026, 12, 24, 19)),
      ]);
      // Terlipat: hanya kabar terbaru, tetapi isinya yang lain disebut.
      expect(find.text('Bayar'), findsOneWidget);
      expect(find.text('Ikut'), findsNothing);
      expect(find.text('Lihat 2 kabar lagi'), findsOneWidget);
      expect(
        find.text('1\u00A0iuran belum dibayar, 1\u00A0ajakan main'),
        findsOneWidget,
      );

      await tester.tap(find.text('Lihat 2 kabar lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Bayar'), findsNWidgets(2));
      expect(find.text('Ikut'), findsOneWidget);
      expect(find.text('Tidak bisa'), findsOneWidget);

      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();
      expect(find.text('Bayar'), findsOneWidget);
      expect(find.text('Lihat 2 kabar lagi'), findsOneWidget);
    });

    testWidgets('menjawab ajakan menutup kabarnya, kartu tetap terbuka', (
      tester,
    ) async {
      await open(tester, [
        _session(DateTime(2026, 12, 8, 19), due: reminded(1)),
        _session(DateTime(2026, 12, 15, 19), due: reminded(2)),
        _session(DateTime(2026, 12, 17, 19), due: reminded(3)),
        _session(DateTime(2026, 12, 24, 19)),
      ]);
      await tester.tap(find.text('Lihat 3 kabar lagi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tidak bisa'));
      await tester.pumpAndSettle();
      expect(find.text('Kamu tidak ikut Latihan rutin.'), findsOneWidget);
      expect(find.text('Ikut'), findsNothing);
      expect(find.text('Bayar'), findsNWidgets(3));
      expect(find.text('Tutup'), findsOneWidget);

      // Pesannya hilang sendiri, tidak terus menutupi tombol di bawahnya.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Kamu tidak ikut Latihan rutin.'), findsNothing);
    });
  });
}

class _Club implements MembershipRepository {
  const _Club(this.events);

  final List<SessionEvent> events;

  @override
  List<Membership> forUser(String email, DateTime now) => [
    Membership(
      pbId: 'pb-kok-kuning',
      memberId: 'm1',
      type: MemberType.tetap,
      events: events,
      fee: 30000,
      plusUntil: DateTime(2028),
    ),
  ];
}
