import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/ticket.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/data/club_repository.dart';
import 'package:yukbadmin/features/club/pages/bill_slip.dart';
import 'package:yukbadmin/features/club/pages/club_pages.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Halaman PB milik member: nota iuran di atas, jadwal di bawahnya.
final _now = DateTime(2026, 12, 23, 20);

SessionEvent _event(
  String id,
  DateTime start, {
  Due? due,
  Rsvp? rsvp,
  String title = 'Latihan rutin',
}) => SessionEvent(
  id: id,
  title: title,
  start: start,
  durationMinutes: 180,
  venue: 'GOR Kertajaya',
  dues: {'saya': ?due},
  rsvps: {'saya': ?rsvp},
);

Membership _member(
  List<SessionEvent> events, {
  String pbId = 'pb-smash-surabaya',
  DuesSystem system = const DuesSystem(),
}) => Membership(
  pbId: pbId,
  memberId: 'saya',
  type: MemberType.tetap,
  fee: 150000,
  events: events,
  duesSystem: system,
);

class _Memberships implements MembershipRepository {
  const _Memberships(this.list);

  final List<Membership> list;

  @override
  List<Membership> forUser(String email, DateTime now) => list;
}

class _Gallery implements PhotoPicker {
  @override
  Future<String?> pick(PhotoSource source) async => '/foto/bukti.jpg';
}

/// PB tanpa keterangan rekening.
class _NoAccount implements PbRepository {
  const _NoAccount();

  @override
  Future<List<Pb>> fetchAll() async => [
    for (final pb in await const SeedPbRepository().fetchAll())
      copyPb(pb, paymentInfo: ''),
  ];
}

void main() {
  final oldest = _event(
    'lama',
    DateTime(2026, 12, 2, 19),
    due: const Due(amount: 150000),
    rsvp: Rsvp.ikut,
  );
  final newer = _event(
    'baru',
    DateTime(2026, 12, 16, 19),
    due: const Due(amount: 90000),
    rsvp: Rsvp.ikut,
    title: 'Sparing',
  );
  final next = _event('besok', DateTime(2026, 12, 25, 19));

  group('memberDues', () {
    test('memilah yang harus dibayar, yang diurus, dan yang selesai', () {
      final checking = _event(
        'cek',
        DateTime(2026, 12, 9, 19),
        due: Due(
          amount: 150000,
          proof: PaymentProof(path: '/a.jpg', sentAt: _now),
        ),
      );
      final returning = _event(
        'balik',
        DateTime(2026, 12, 10, 19),
        due: Due(
          amount: 150000,
          paid: true,
          refund: Refund(status: RefundStatus.perlu, cancelledAt: _now),
        ),
      );
      final paid = _event(
        'lunas',
        DateTime(2026, 11, 25, 19),
        due: const Due(amount: 150000, paid: true),
      );
      final returned = _event(
        'kembali',
        DateTime(2026, 11, 30, 19),
        due: Due(
          amount: 150000,
          paid: true,
          refund: Refund(status: RefundStatus.selesai, cancelledAt: _now),
        ),
      );
      final free = _event(
        'gratis',
        DateTime(2026, 12, 1, 19),
        due: const Due(amount: 0),
      );

      final dues = memberDues([
        newer,
        checking,
        paid,
        oldest,
        returning,
        returned,
        free,
        next,
      ], 'saya');
      List<String> ids(List<SessionDue> list) => [
        for (final d in list) d.$1.id,
      ];
      expect(ids(dues.unpaid), ['lama', 'baru']);
      expect(ids(dues.open), ['cek', 'balik']);
      expect(ids(dues.done), ['kembali', 'lunas']);
    });

    test('bukti yang ditolak kembali menjadi iuran yang harus dibayar', () {
      final rejected = _event(
        'tolak',
        DateTime(2026, 12, 9, 19),
        due: Due(
          amount: 150000,
          proof: PaymentProof(
            path: '/a.jpg',
            sentAt: _now,
            status: ProofStatus.ditolak,
            reason: 'Foto tidak terbaca',
          ),
        ),
      );
      expect(memberDues([rejected], 'saya').unpaid, hasLength(1));
      expect(memberDues([rejected], 'orang-lain').unpaid, isEmpty);
    });
  });

  test('PB-ku: bayar disebut dulu, lalu jumlah sesi yang belum dijawab', () {
    expect(
      [
        for (final a in clubActions(_member([oldest, newer, next]), _now))
          a.label,
      ],
      ['Bayar Rp240rb', 'Jawab 1 sesi'],
    );
  });

  Future<ProviderContainer> start(
    WidgetTester tester,
    List<Membership> memberships, {
    PbRepository pbs = const SeedPbRepository(),
  }) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nowProvider.overrideWithValue(() => _now),
          mapTilesEnabledProvider.overrideWithValue(false),
          photoPickerProvider.overrideWithValue(_Gallery()),
          pbRepositoryProvider.overrideWithValue(pbs),
          membershipRepositoryProvider.overrideWithValue(
            _Memberships(memberships),
          ),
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

  Future<void> open(WidgetTester tester, ProviderContainer c) async {
    c.read(routerProvider).push('/pb-ku/pb-smash-surabaya');
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

  testWidgets('iuran belum dibayar ada di atas jadwal, satu nota untuk semua', (
    tester,
  ) async {
    final c = await start(tester, [
      _member([oldest, newer, next]),
    ]);
    await open(tester, c);
    expect(find.byType(BillSlip), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('240.000')), findsOneWidget);
    expect(
      top(tester, find.byType(BillSlip)),
      lessThan(top(tester, find.text('Sesi berikutnya'))),
    );
    // Lama belum bayar dihitung dari selesainya sesi, tanpa tenggat yang
    // sudah lewat.
    expect(find.textContaining('sudah\u00A020\u00A0hari'), findsOneWidget);
    expect(find.textContaining('sebelum jam'), findsNothing);
    expect(find.textContaining('bayar sebelum main'), findsNothing);
  });

  testWidgets('tanpa tagihan, sesi berikutnya yang paling atas', (
    tester,
  ) async {
    final c = await start(tester, [
      _member([
        _event(
          'lunas',
          DateTime(2026, 12, 2, 19),
          due: const Due(amount: 150000, paid: true),
        ),
        next,
      ]),
    ]);
    await open(tester, c);
    expect(find.byType(BillSlip), findsNothing);
    expect(
      top(tester, find.text('Sesi berikutnya')),
      lessThan(top(tester, find.text('Iuran').first)),
    );
    expect(find.text('LUNAS'), findsOneWidget);
  });

  testWidgets('menjawab ikut menambah tagihan tanpa memindahkan jadwal', (
    tester,
  ) async {
    final c = await start(tester, [
      _member([next]),
    ]);
    await open(tester, c);
    final before = top(tester, find.text('Ikut sesi ini'));
    await tester.tap(find.text('Ikut sesi ini'));
    await tester.pumpAndSettle();
    expect(find.byType(BillSlip), findsOneWidget);
    expect(top(tester, find.text('Ikut sesi ini')), before);
    expect(find.text('Iuran Rp150.000 belum dibayar'), findsOneWidget);
    // Dibuka lagi, notanya naik ke atas.
    c.read(routerProvider).pop();
    await tester.pumpAndSettle();
    await open(tester, c);
    expect(
      top(tester, find.byType(BillSlip)),
      lessThan(top(tester, find.text('Sesi berikutnya'))),
    );
  });

  testWidgets('belum menjawab berbeda dari tidak ikut', (tester) async {
    final c = await start(tester, [
      _member([next]),
    ]);
    await open(tester, c);
    expect(find.text('Belum dijawab'), findsOneWidget);
    await tester.tap(find.text('Tidak bisa ikut'));
    await tester.pumpAndSettle();
    expect(
      c.read(membershipProvider).single.events.single.rsvps['saya'],
      Rsvp.tidak,
    );
    expect(find.text('Kamu tidak ikut'), findsOneWidget);
    expect(find.text('Tidak bisa ikut'), findsNothing);
    expect(find.byType(BillSlip), findsNothing);
  });

  testWidgets('satu bukti untuk semua iuran yang dipilih', (tester) async {
    final c = await start(tester, [
      _member([oldest, newer, next]),
    ]);
    await open(tester, c);
    await tester.tap(find.text('Kirim bukti transfer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih dari galeri'));
    await tester.pumpAndSettle();
    expect(find.text('Bukti terkirim'), findsOneWidget);
    await tester.tap(find.text('Oke'));
    await tester.pumpAndSettle();
    expect(find.text('Menunggu dicek'), findsNWidgets(2));
    expect(find.byType(BillSlip), findsNothing);
  });

  testWidgets('tidak ada yang dipilih: tombol kirim mati', (tester) async {
    final c = await start(tester, [
      _member([oldest, newer]),
    ]);
    await open(tester, c);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byType(Checkbox).at(i));
      await tester.pumpAndSettle();
    }
    expect(find.text('Pilih sesi yang mau dibayar'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Kirim bukti transfer'),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('PB belum menulis rekening: bertanya dulu, sekali saja', (
    tester,
  ) async {
    final c = await start(tester, [
      _member([oldest]),
    ], pbs: const _NoAccount());
    await open(tester, c);
    expect(
      find.text('Cara transfernya belum ditulis pengurus.'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(FilledButton, 'Tanya Pak Hendra'),
      findsOneWidget,
    );
    expect(find.text('Tanya Pak Hendra'), findsOneWidget);
    expect(
      find.widgetWithText(OutlinedButton, 'Kirim bukti transfer'),
      findsOneWidget,
    );
  });

  testWidgets('kurang bayar: nota hanya menagih sisanya', (tester) async {
    Due short(int amount, int received) => Due(
      amount: amount,
      received: received,
      receivedAt: _now,
      partProofs: const ['/a.jpg'],
    );
    final c = await start(tester, [
      _member([
        _event('lama', DateTime(2026, 12, 2, 19), due: short(30000, 20000)),
        _event('baru', DateTime(2026, 12, 16, 19), due: short(30000, 20000)),
      ]),
    ]);
    await open(tester, c);
    expect(find.text('Kurang bayar'), findsOneWidget);
    expect(find.text('Sudah masuk Rp20.000'), findsNWidgets(2));
    for (final text in ['Rp60.000', 'Rp40.000', 'Rp20.000']) {
      expect(find.text(text), findsOneWidget);
    }
    await tester.ensureVisible(find.text('Kirim bukti sisanya'));
    await tester.tap(find.text('Kirim bukti sisanya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilih dari galeri'));
    await tester.pumpAndSettle();
    final events = c.read(membershipProvider).single.events;
    for (final e in events) {
      expect(e.dues['saya']!.awaitingCheck, isTrue);
      expect(e.dues['saya']!.received, 20000);
      expect(e.dues['saya']!.proofPaths, ['/a.jpg', '/foto/bukti.jpg']);
    }
  });

  testWidgets('banyak sesi: tiga pertama tampil, sisanya dilipat', (
    tester,
  ) async {
    final c = await start(tester, [
      _member([
        for (var i = 0; i < 7; i++)
          _event('s$i', DateTime(2026, 12, 25 + i, 19), title: 'Sesi $i'),
      ]),
    ]);
    await open(tester, c);
    expect(find.byType(YbTicket), findsOneWidget);
    expect(find.text('Sesi 3'), findsOneWidget);
    expect(find.text('Sesi 4'), findsNothing);
    await tester.tap(find.text('Lihat 3 sesi lagi'));
    await tester.pumpAndSettle();
    expect(find.text('Sesi 6'), findsOneWidget);
  });

  group('pengurus mengecek satu transfer untuk beberapa sesi', () {
    late ProviderContainer c;
    late String member;
    late List<String> ids;

    Future<void> seed(WidgetTester tester) async {
      c = await start(tester, const []);
      final pb = (await const SeedPbRepository().fetchAll()).first;
      final n = c.read(manageProvider.notifier)..registerPb(pb);
      member = n.addMember(name: 'Andi', type: MemberType.tetap).id;
      ids = [
        for (final day in [2, 9])
          n
              .addEvent(
                title: 'Latihan rutin',
                start: DateTime(2026, 12, day, 19),
                durationMinutes: 180,
                venue: 'GOR Kertajaya',
              )
              .id,
      ];
      for (final id in ids) {
        n.saveAttendance(id, {member});
        n.billAttendees(id);
        n.submitProof(id, member, '/pb/$id/andi/170-bukti.jpg');
      }
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/kelola/iuran');
      c.read(routerProvider).push('/sesi/${ids.last}/iuran');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cek bukti'));
      await tester.pumpAndSettle();
    }

    Due due(String id) => c.read(manageProvider).eventById(id)!.dues[member]!;

    testWidgets('disetujui sekaligus, dan bisa dibatalkan', (tester) async {
      await seed(tester);
      expect(find.text('Andi · satu transfer untuk 2 sesi'), findsOneWidget);
      await tester.tap(find.text('Setujui, lunas'));
      await tester.pumpAndSettle();
      expect(ids.map((id) => due(id).paid), [true, true]);
      expect(find.text('Bukti Andi disetujui, 2 iuran lunas'), findsOneWidget);
      await tester.tap(find.text('Batalkan'));
      await tester.pumpAndSettle();
      expect(ids.map((id) => due(id).paid), [false, false]);
      expect(ids.map((id) => due(id).awaitingCheck), [true, true]);
    });

    testWidgets('ditolak sekaligus', (tester) async {
      await seed(tester);
      await tester.tap(find.text('Tolak'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Foto tidak terbaca'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tolak bukti'));
      await tester.pumpAndSettle();
      expect(ids.map((id) => due(id).proof?.status), [
        ProofStatus.ditolak,
        ProofStatus.ditolak,
      ]);
    });

    testWidgets('uangnya kurang: sisanya ditagih, lalu bukti kedua melunasi', (
      tester,
    ) async {
      await seed(tester);
      final total = due(ids.first).amount * 2;
      await tester.tap(find.text('Uangnya kurang'));
      await tester.pumpAndSettle();

      Future<void> fill(String text) async {
        await tester.enterText(find.byType(TextField), text);
        await tester.tap(find.text('Minta sisanya'));
        await tester.pumpAndSettle();
      }

      // Kosong, pas, dan berlebih bukan "kurang".
      await fill('');
      expect(find.textContaining('Isi berapa yang masuk'), findsOneWidget);
      await fill('$total');
      expect(find.textContaining('Itu sudah pas'), findsOneWidget);
      await fill('${total + 1000}');
      expect(find.textContaining('Lebih dari'), findsOneWidget);
      expect(due(ids.first).awaitingCheck, isTrue);

      await fill('${total - 100000}');
      expect(find.textContaining('Andi diminta menambah'), findsOneWidget);
      expect(ids.map((id) => due(id).paid), [false, false]);
      expect(ids.map((id) => due(id).remaining), [50000, 50000]);
      expect(find.textContaining('Kurang Rp50.000'), findsOneWidget);

      // Member menambah satu bukti: kedua fotonya terlihat pengurus.
      for (final id in ids) {
        c
            .read(manageProvider.notifier)
            .submitProof(id, member, '/pb/$id/andi/180-bukti.jpg');
      }
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cek bukti'));
      await tester.pumpAndSettle();
      expect(find.text('Sudah dihitung'), findsOneWidget);
      expect(find.text('Bukti baru'), findsOneWidget);
      expect(find.text('Harus masuk sekarang'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Rp100.000'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Setujui, lunas'));
      await tester.pumpAndSettle();
      expect(ids.map((id) => due(id).paid), [true, true]);
      expect(due(ids.first).proofPaths, hasLength(2));
    });

    testWidgets('uangnya kurang bisa dibatalkan', (tester) async {
      await seed(tester);
      await tester.tap(find.text('Uangnya kurang'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '100000');
      await tester.pump();
      expect(find.text('Masih kurang'), findsOneWidget);
      await tester.tap(find.text('Minta sisanya'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batalkan'));
      await tester.pumpAndSettle();
      for (final id in ids) {
        expect(due(id).received, 0);
        expect(due(id).partProofs, isEmpty);
        expect(due(id).awaitingCheck, isTrue);
      }
    });
  });
}
