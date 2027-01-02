import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/widgets/money.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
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
  // Huruf aslinya dimuat, karena ukuran kartu dan barisnya ikut diperiksa.
  setUpAll(() async {
    final files = Directory('assets/fonts').listSync().whereType<File>();
    for (final (family, name) in [
      (YbFonts.isi, 'PlusJakartaSans'),
      (YbFonts.judul, 'BricolageGrotesque'),
      (YbFonts.skor, 'BarlowCondensed'),
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        if (f.path.contains(name) && f.path.endsWith('.ttf')) {
          loader.addFont(
            Future.value(ByteData.sublistView(f.readAsBytesSync())),
          );
        }
      }
      await loader.load();
    }
  });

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
      ['Rp240.000 belum dibayar', '1 sesi belum dijawab'],
    );
  });

  Future<ProviderContainer> start(
    WidgetTester tester,
    List<Membership> memberships, {
    PbRepository pbs = const SeedPbRepository(),
    DateTime? now,
  }) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nowProvider.overrideWithValue(() => now ?? _now),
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
      lessThan(top(tester, find.text('Latihan berikutnya'))),
    );
    // Kepalanya menyebut yang paling lama, tiap sesi menyebut telatnya
    // sendiri.
    expect(find.text('Paling lama telat\u00A021\u00A0hari'), findsOneWidget);
    expect(find.text('Telat\u00A021\u00A0hari'), findsOneWidget);
    expect(find.text('Telat\u00A07\u00A0hari'), findsOneWidget);
    expect(find.text('Rabu, 2 Desember 2026, 19.00–22.00'), findsOneWidget);
  });

  group('batas bayar', () {
    // Main Selasa, 8 Desember. Batas bayarnya Jumat, 11 Desember.
    const afterPlay = DuesSystem(timing: DuesTiming.setelahTetap);
    final played = _event(
      'main',
      DateTime(2026, 12, 8, 19),
      due: const Due(amount: 30000),
      rsvp: Rsvp.ikut,
    );

    Color head(WidgetTester tester) => tester
        .widget<ColoredBox>(
          find
              .descendant(
                of: find.byType(BillSlip),
                matching: find.byType(ColoredBox),
              )
              .first,
        )
        .color;

    testWidgets(
      'pitanya kuning muda, kuning, lalu merah; makin telat tidak makin besar',
      (tester) async {
        final sizes = <Size>{};
        for (final (day, title, color) in [
          (11, 'Iuran belum dibayar', YbPalette.light.warningSoft),
          (12, 'Iuran telat\u00A01\u00A0hari', YbBrand.dueLate),
          (14, 'Iuran telat\u00A03\u00A0hari', YbBrand.dueLate),
          (17, 'Iuran telat\u00A06\u00A0hari', YbBrand.dueLate),
          (18, 'Iuran telat\u00A07\u00A0hari', YbBrand.dueVeryLate),
          (21, 'Iuran telat\u00A010\u00A0hari', YbBrand.dueVeryLate),
        ]) {
          final c = await start(tester, [
            _member([played], system: afterPlay),
          ], now: DateTime(2026, 12, day, 21));
          await open(tester, c);
          expect(find.text(title), findsOneWidget, reason: 'tanggal $day');
          expect(head(tester), color, reason: 'tanggal $day');
          expect(find.text('Batas Jumat, 11 Desember 2026'), findsOneWidget);
          expect(
            find.text('Latihan rutin, Selasa, 8 Desember 2026'),
            findsOneWidget,
          );
          // Judul tanpa telat lebih panjang, jadi batasnya boleh turun sebaris.
          if (day > 11) sizes.add(tester.getSize(find.byType(BillSlip)));
          await tester.pumpWidget(const SizedBox());
        }
        expect(sizes, hasLength(1));
      },
    );

    testWidgets('bayar sebelum main: batasnya saat sesi mulai', (tester) async {
      for (final (now, title) in [
        (DateTime(2026, 12, 8, 18, 59), 'Iuran belum dibayar'),
        (DateTime(2026, 12, 8, 19), 'Lewat batas bayar'),
        (DateTime(2026, 12, 9, 1), 'Iuran telat\u00A01\u00A0hari'),
      ]) {
        final c = await start(tester, [
          _member([played]),
        ], now: now);
        await open(tester, c);
        expect(find.text(title), findsOneWidget, reason: '$now');
        expect(find.text('Batas Selasa, 8 Desember 2026'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('warnanya mengikuti iuran yang dipilih', (tester) async {
      final c = await start(tester, [
        _member([
          oldest,
          _event(
            'nanti',
            DateTime(2026, 12, 21, 19),
            due: const Due(amount: 30000),
          ),
        ], system: afterPlay),
      ]);
      await open(tester, c);
      expect(head(tester), YbBrand.dueVeryLate);
      expect(find.text('Paling lama telat\u00A018\u00A0hari'), findsOneWidget);
      expect(find.text('Batas Kamis, 24 Desember 2026'), findsOneWidget);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(head(tester), YbPalette.light.warningSoft);
      expect(find.text('Iuran belum dibayar'), findsOneWidget);
      // Tidak ada yang dipilih: tetap mengikuti yang paling lama.
      await tester.tap(find.byType(Checkbox).last);
      await tester.pumpAndSettle();
      expect(head(tester), YbBrand.dueVeryLate);
    });

    testWidgets('bukti yang sudah dikirim tidak pernah ditulis telat', (
      tester,
    ) async {
      final c = await start(tester, [
        _member([
          _event(
            'cek',
            DateTime(2026, 11, 2, 19),
            due: Due(
              amount: 30000,
              proof: PaymentProof(path: '/a.jpg', sentAt: _now),
            ),
          ),
        ]),
      ]);
      expect(find.textContaining('elat\u00A0'), findsNothing);
      await open(tester, c);
      expect(find.byType(BillSlip), findsNothing);
      expect(find.text('Menunggu dicek'), findsOneWidget);
      expect(
        find.text('Latihan rutin, Senin, 2 November 2026'),
        findsOneWidget,
      );
      expect(find.textContaining('elat\u00A0'), findsNothing);
    });

    testWidgets('pita iuran di Beranda ikut berubah warna', (tester) async {
      for (final (day, label, color) in [
        (
          11,
          'Bayar sebelum Jumat, 11 Desember 2026',
          YbPalette.light.warningSoft,
        ),
        (13, 'Iuran telat\u00A02\u00A0hari', YbBrand.dueLate),
        (21, 'Iuran telat\u00A010\u00A0hari', YbBrand.dueVeryLate),
      ]) {
        await start(tester, [
          _member([played], system: afterPlay),
        ], now: DateTime(2026, 12, day, 21));
        expect(find.text(label), findsOneWidget, reason: 'tanggal $day');
        final band = tester.widget<Material>(
          find
              .ancestor(of: find.text(label), matching: find.byType(Material))
              .first,
        );
        expect(band.color, color, reason: 'tanggal $day');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('pita iuran di Beranda sama tinggi di semua keadaan', (
      tester,
    ) async {
      Due checking() => Due(
        amount: 30000,
        proof: PaymentProof(path: '/a.jpg', sentAt: _now),
      );
      final heights = <double>{};
      // Total hanya menghitung yang masih harus dibayar. Bukti yang dikirim
      // baru disebut kalau tidak ada lagi yang harus dibayar.
      for (final (events, total, note) in [
        ([played], 30000, 'elat'),
        ([played, oldest], 180000, 'elat'),
        (
          [played, _event('cek', DateTime(2026, 12, 9, 19), due: checking())],
          30000,
          'elat',
        ),
        (
          [_event('cek', DateTime(2026, 12, 9, 19), due: checking())],
          30000,
          'Menunggu dicek pengurus',
        ),
      ]) {
        await start(tester, [_member(events, system: afterPlay)]);
        final amount = find.text(formatRupiah(total));
        final band = find
            .ancestor(of: amount, matching: find.byType(InkWell))
            .first;
        expect(amount, findsOneWidget);
        expect(
          find.descendant(of: band, matching: find.textContaining(note)),
          findsOneWidget,
        );
        heights.add(tester.getSize(band).height);
        await tester.pumpWidget(const SizedBox());
      }
      expect(heights, hasLength(1));
    });

    testWidgets('kartu di PB-ku sama tinggi, telat atau belum', (tester) async {
      final heights = <double>{};
      for (final (day, note) in [
        (10, 'Batas Jumat, 11 Desember 2026'),
        (13, 'Telat\u00A02\u00A0hari'),
        (21, 'Telat\u00A010\u00A0hari'),
      ]) {
        final c = await start(tester, [
          _member([played, next], system: afterPlay),
          _member(const [], pbId: 'pb-kok-kuning'),
        ], now: DateTime(2026, 12, day, 9));
        c.read(routerProvider).push('/pb-ku');
        await tester.pumpAndSettle();
        expect(find.text('Rp30.000 belum dibayar'), findsOneWidget);
        expect(find.text(note), findsOneWidget);
        heights.add(tester.getSize(find.byType(YbGroup).first).height);
        await tester.pumpWidget(const SizedBox());
      }
      expect(heights, hasLength(1));
    });

    testWidgets('Riwayat transaksi menyebut telatnya', (tester) async {
      final c = await start(tester, [
        _member([played], system: afterPlay),
      ], now: DateTime(2026, 12, 14, 9));
      c.read(routerProvider).push('/riwayat');
      await tester.pumpAndSettle();
      expect(find.text('Telat\u00A03\u00A0hari'), findsOneWidget);
      expect(find.text('Belum dibayar'), findsNothing);
    });

    testWidgets('Aturan iuran menulis batasnya', (tester) async {
      for (final (system, rule) in [
        (const DuesSystem(), 'Sebelum main'),
        (afterPlay, '3 hari setelah main'),
        (afterPlay.copyWith(payDays: 7), '7 hari setelah main'),
      ]) {
        final c = await start(tester, [
          _member([next], system: system),
        ]);
        await open(tester, c);
        expect(find.text('Batas bayar'), findsOneWidget);
        expect(find.text(rule), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });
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
      top(tester, find.text('Latihan berikutnya')),
      lessThan(top(tester, find.text('Riwayat'))),
    );
    expect(find.text('Lunas'), findsOneWidget);
  });

  testWidgets('menjawab ikut menambah tagihan tanpa memindahkan jadwal', (
    tester,
  ) async {
    final c = await start(tester, [
      _member([next]),
    ]);
    await open(tester, c);
    final before = top(tester, find.text('Latihan berikutnya'));
    await tester.tap(find.text('Ikut main'));
    await tester.pumpAndSettle();
    expect(find.byType(BillSlip), findsOneWidget);
    expect(top(tester, find.text('Latihan berikutnya')), before);
    expect(find.text('Iuran Rp150.000 belum dibayar'), findsOneWidget);
    // Dibuka lagi, notanya naik ke atas.
    c.read(routerProvider).pop();
    await tester.pumpAndSettle();
    await open(tester, c);
    expect(
      top(tester, find.byType(BillSlip)),
      lessThan(top(tester, find.text('Latihan berikutnya'))),
    );
  });

  testWidgets('belum menjawab berbeda dari tidak ikut', (tester) async {
    final c = await start(tester, [
      _member([next]),
    ]);
    await open(tester, c);
    expect(find.text('Ikut main'), findsOneWidget);
    await tester.tap(find.text('Tidak bisa'));
    await tester.pumpAndSettle();
    expect(
      c.read(membershipProvider).single.events.single.rsvps['saya'],
      Rsvp.tidak,
    );
    expect(find.text('Kamu tidak ikut'), findsOneWidget);
    expect(find.text('Tidak bisa'), findsNothing);
    expect(find.byType(BillSlip), findsNothing);
  });

  testWidgets('satu bukti untuk semua iuran yang dipilih', (tester) async {
    final c = await start(tester, [
      _member([oldest, newer, next]),
    ]);
    await open(tester, c);
    await tester.tap(find.text('Kirim bukti transfer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Galeri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kirim bukti'));
    await tester.pumpAndSettle();
    // Satu foto untuk dua sesi: satu pita, bukan dua.
    expect(find.text('Menunggu dicek'), findsOneWidget);
    expect(find.text('2 sesi'), findsOneWidget);
    expect(find.byType(BillSlip), findsNothing);
  });

  testWidgets('bukti yang belum dicek bisa diganti', (tester) async {
    final c = await start(tester, [
      _member([
        _event(
          'cek',
          DateTime(2026, 12, 16, 19),
          due: Due(
            amount: 30000,
            proof: PaymentProof(path: '/lama.jpg', sentAt: _now),
          ),
        ),
      ]),
    ]);
    await open(tester, c);
    expect(find.text('Dikirim hari ini, 20.00'), findsOneWidget);
    await tester.tap(find.text('Ganti bukti'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Galeri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kirim bukti'));
    await tester.pumpAndSettle();
    final due = c.read(membershipProvider).single.events.single.dues['saya']!;
    expect(due.proof?.path, '/foto/bukti.jpg');
    expect(due.awaitingCheck, isTrue);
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

  Due short(int amount, int received) => Due(
    amount: amount,
    received: received,
    receivedAt: _now,
    partProofs: const ['/a.jpg'],
  );

  testWidgets('kurang bayar yang belum telat disebut di kepala nota', (
    tester,
  ) async {
    final c = await start(tester, [
      _member([
        _event('besok', DateTime(2026, 12, 25, 19), due: short(30000, 20000)),
      ]),
    ]);
    await open(tester, c);
    expect(find.text('Kurang bayar'), findsOneWidget);
    expect(find.text('Batas Jumat, 25 Desember 2026'), findsOneWidget);
  });

  testWidgets('kurang bayar: nota hanya menagih sisanya', (tester) async {
    final c = await start(tester, [
      _member([
        _event('lama', DateTime(2026, 12, 2, 19), due: short(30000, 20000)),
        _event('baru', DateTime(2026, 12, 16, 19), due: short(30000, 20000)),
      ]),
    ]);
    await open(tester, c);
    expect(find.text('Paling lama telat\u00A021\u00A0hari'), findsOneWidget);
    expect(find.text('Kurang'), findsOneWidget);
    expect(find.text('Sudah masuk Rp20.000'), findsNWidgets(2));
    for (final text in ['Rp60.000', 'Rp40.000', 'Rp20.000']) {
      expect(find.text(text), findsOneWidget);
    }
    await tester.ensureVisible(find.text('Kirim bukti sisanya'));
    await tester.tap(find.text('Kirim bukti sisanya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Galeri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kirim bukti'));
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
    expect(find.text('Sesi 0 berikutnya'), findsOneWidget);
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
      // Yang harus masuk sekarang jadi angka besar di atas lembar.
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byWidgetPredicate(
            (w) => w is YbBigMoney && w.amount == 100000,
          ),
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
