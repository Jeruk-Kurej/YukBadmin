import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/account/data/activity_feed.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/data/club_repository.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'page_walk.dart' show loadAppFonts;
import 'test_helpers.dart';

/// Layar untuk uang satu sesi: isi iuran dan biaya pelatih di formulir,
/// pengeluaran sesi, dan bayar dulu sebelum tercatat ikut.

/// Senin, 16 November 2026.
final _now = DateTime(2026, 11, 16, 10);

Pb _pb({
  int? coachFee,
  Set<FeeItem> feeCovers = const {},
  String? paymentInfo = 'BCA 1234567890 a.n. Bryan',
}) => Pb(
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
  coachFee: coachFee,
  feeCovers: feeCovers,
  paymentInfo: paymentInfo,
);

class _Memberships implements MembershipRepository {
  const _Memberships(this.items);
  final List<Membership> items;

  @override
  List<Membership> forUser(String email, DateTime now) => items;
}

class _Pbs implements PbRepository {
  const _Pbs(this.items);
  final List<Pb> items;

  @override
  Future<List<Pb>> fetchAll() async => items;
}

class _Gallery implements PhotoPicker {
  @override
  Future<String?> pick(PhotoSource source) async => '/foto/bukti.jpg';
}

void main() {
  // Lebar tulisannya ikut diperiksa di layar kecil.
  setUpAll(loadAppFonts);
  late ProviderContainer c;

  Future<void> start(
    WidgetTester tester, {
    Pb? managed,
    List<Pb> pbs = const [],
    List<Membership> memberships = const [],
    bool small = false,
  }) async {
    tester.view.physicalSize = small
        ? const Size(320, 640)
        : const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    if (small) {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nowProvider.overrideWithValue(() => _now),
          geocodingProvider.overrideWithValue(const FakeGeocoding()),
          photoPickerProvider.overrideWithValue(_Gallery()),
          if (pbs.isNotEmpty) pbRepositoryProvider.overrideWithValue(_Pbs(pbs)),
          membershipRepositoryProvider.overrideWithValue(
            _Memberships(memberships),
          ),
        ],
        child: const YukBadminApp(),
      ),
    );
    c = ProviderScope.containerOf(tester.element(find.byType(YukBadminApp)));
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    if (managed != null) c.read(manageProvider.notifier).registerPb(managed);
  }

  Future<void> go(WidgetTester tester, String route) async {
    c.read(routerProvider).go(route);
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester, Finder finder) async {
    // Baris di bawah layar daftar belum dibangun.
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        150,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await show(tester, finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, Finder finder, String text) async {
    await show(tester, finder);
    await tester.enterText(finder, text);
    await tester.pumpAndSettle();
  }

  final coachField = find.byKey(const Key('biaya-pelatih'));
  Finder chip(String label) => find.widgetWithText(YbChoiceChip, label);
  bool picked(WidgetTester tester, String label) =>
      tester.widget<YbChoiceChip>(chip(label)).selected;

  group('isi iuran dan pelatih', () {
    testWidgets('Daftarkan PB: isi iuran dipilih, pelatihnya opsional', (
      tester,
    ) async {
      await start(tester);
      await go(tester, '/daftar-pb');
      Finder field(String hint) => find.widgetWithText(TextFormField, hint);
      await type(tester, field('Misal: PB Garuda Muda'), 'PB Uji Coba');
      await pickLocation(tester);
      await type(tester, field('Misal: 0812 3456 7890'), '0812 3456 7890');
      await tap(tester, find.text('Lanjut'));
      await tap(tester, find.text('D'));
      await type(tester, field('Misal: 150.000'), '30000');

      // Keterangan lama yang bertentangan dengan halaman PB sudah tidak ada.
      expect(find.textContaining('Di luar sewa lapangan'), findsNothing);
      await show(tester, chip('Sewa lapangan'));
      expect(picked(tester, 'Sewa lapangan'), isTrue);
      expect(picked(tester, 'Shuttlecock'), isFalse);
      await tap(tester, chip('Shuttlecock'));

      expect(coachField, findsNothing);
      await tap(tester, find.text('Ada pelatih'));
      expect(coachField, findsOneWidget);
      await type(tester, coachField, '15000');
      expect(find.textContaining('Tiap pemain bayar Rp45.000'), findsOneWidget);

      await tap(tester, find.text('Lanjut'));
      expect(
        find.textContaining('Termasuk sewa lapangan dan shuttlecock.'),
        findsWidgets,
      );
      expect(
        find.textContaining('Ada pelatih, tambah Rp15.000 per orang.'),
        findsWidgets,
      );
      await tap(tester, find.text('Daftarkan PB'));
      final state = c.read(manageProvider);
      expect(state.pb!.feeCovers, {FeeItem.lapangan, FeeItem.shuttlecock});
      expect(state.pb!.coachFee, 15000);
      expect(state.events.single.coachFee, 15000);
    });

    testWidgets('Profil PB: diubah dan dimatikan lagi', (tester) async {
      await start(
        tester,
        managed: _pb(coachFee: 15000, feeCovers: {FeeItem.lapangan}),
      );
      await go(tester, '/kelola/profil');
      await show(tester, coachField);
      expect(
        tester.widget<TextFormField>(coachField).controller!.text,
        '15.000',
      );
      await tap(tester, chip('Shuttlecock'));
      // Dikosongkan: pelatihnya sudah termasuk iuran.
      await type(tester, coachField, '');
      await tap(tester, find.text('Simpan perubahan'));
      var pb = c.read(manageProvider).pb!;
      expect(pb.feeCovers, {FeeItem.lapangan, FeeItem.shuttlecock});
      expect(pb.coachFee, 0);

      await tap(tester, find.text('Ada pelatih'));
      await tap(tester, chip('Sewa lapangan'));
      await tap(tester, chip('Shuttlecock'));
      await tap(tester, find.text('Simpan perubahan'));
      pb = c.read(manageProvider).pb!;
      expect(pb.coachFee, isNull);
      expect(pb.feeCovers, isEmpty);
    });

    testWidgets('Buat sesi: pelatihnya dari Profil PB dan bisa '
        'dimatikan', (tester) async {
      await start(tester, managed: _pb(coachFee: 15000));
      await go(tester, '/kelola/jadwal');
      await tap(tester, find.text('Buat sesi'));
      await show(tester, coachField);
      expect(find.textContaining('Tiap pemain bayar Rp45.000'), findsOneWidget);
      await tap(tester, find.text('Ada pelatih'));
      expect(coachField, findsNothing);
      await tap(tester, find.widgetWithText(FilledButton, 'Buat sesi').last);
      expect(c.read(manageProvider).events.last.coachFee, isNull);
    });

    testWidgets('Ubah sesi: biaya pelatih diganti, tagihan yang belum '
        'dibayar ikut berubah', (tester) async {
      await start(tester, managed: _pb());
      final n = c.read(manageProvider.notifier);
      final andi = n.addMember(name: 'Andi', type: MemberType.tetap);
      final e = c.read(manageProvider).events.single;
      n.setGoing(e.id, add: [andi.id]);
      await go(tester, '/kelola/jadwal');
      await tap(tester, find.text('Buka sesi'));
      await tap(tester, find.byTooltip('Ubah sesi'));
      await tap(tester, find.text('Ada pelatih'));
      await type(tester, coachField, '20000');
      await tap(tester, find.text('Simpan perubahan'));
      final now = c.read(manageProvider).events.single;
      expect(now.coachFee, 20000);
      expect(now.dues[andi.id]!.amount, 50000);
    });

    testWidgets('nominal pelatih yang terlalu besar ditolak', (tester) async {
      await start(tester, managed: _pb());
      await go(tester, '/kelola/profil');
      await tap(tester, find.text('Ada pelatih'));
      await type(tester, coachField, '9000000');
      await tap(tester, find.text('Simpan perubahan'));
      expect(find.text('Nominal terlalu besar, cek lagi.'), findsOneWidget);
      expect(c.read(manageProvider).pb!.coachFee, isNull);
    });

    /// Keterangan di bawah kartu iuran di halaman PB.
    Future<String?> feeNote(WidgetTester tester, Pb pb) async {
      await start(tester, managed: pb);
      await go(tester, '/pb/pb-milikku');
      final note = find.textContaining('Bayarnya di luar app.');
      await tester.scrollUntilVisible(
        note,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      return tester.widget<Text>(note).data;
    }

    testWidgets('halaman PB menyebut isi iurannya', (tester) async {
      expect(
        await feeNote(
          tester,
          _pb(feeCovers: {FeeItem.lapangan}, coachFee: 15000),
        ),
        'Termasuk sewa lapangan. '
        'Ada pelatih, tambah Rp15.000 per orang. '
        'Bayarnya di luar app.',
      );
    });

    testWidgets('halaman PB tidak menebak isi iuran yang belum diisi', (
      tester,
    ) async {
      expect(await feeNote(tester, _pb()), 'Bayarnya di luar app.');
    });
  });

  group('pengeluaran', () {
    late SessionEvent e;
    late Member andi;

    Future<void> open(WidgetTester tester, {bool small = false}) async {
      await start(tester, managed: _pb(), small: small);
      final n = c.read(manageProvider.notifier);
      andi = n.addMember(name: 'Andi', type: MemberType.tetap);
      e = c.read(manageProvider).events.single;
      n.setGoing(e.id, add: [andi.id]);
      n.markCash(e.id, andi.id);
      await go(tester, '/sesi/${e.id}/iuran');
    }

    testWidgets('dicatat dari halaman iuran, sisa kasnya langsung '
        'terhitung', (tester) async {
      await open(tester);
      await tap(tester, find.text('Pengeluaran'));
      expect(find.text('Belum ada pengeluaran'), findsOneWidget);
      await tap(tester, find.text('Catat pengeluaran').first);
      // Nominal wajib diisi.
      await tap(tester, find.text('Simpan'));
      expect(find.text('Isi nominalnya.'), findsOneWidget);
      await tap(
        tester,
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Shuttlecock'),
        ),
      );
      await type(tester, find.byKey(const Key('nominal')), '20000');
      await type(tester, find.byKey(const Key('catatan')), 'Setengah slop');
      await tap(tester, find.text('Simpan'));

      final x = c.read(manageProvider).events.single.expenses.single;
      expect(
        (x.kind, x.amount, x.note),
        (ExpenseKind.shuttlecock, 20000, 'Setengah slop'),
      );
      expect(find.text('Setengah slop'), findsOneWidget);
      expect(find.textContaining('Sisa kas,'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Rp10.000')), findsWidgets);

      // Lebih besar daripada yang masuk.
      await tap(tester, find.text('Catat pengeluaran'));
      await type(tester, find.byKey(const Key('nominal')), '50000');
      await tap(tester, find.text('Simpan'));
      expect(find.textContaining('Kas kurang,', skipOffstage: false), findsOneWidget);

      c.read(routerProvider).go('/sesi/${e.id}/iuran');
      await tester.pumpAndSettle();
      expect(find.text('Rp70.000 dari 2 catatan'), findsOneWidget);
    });

    testWidgets('diubah, lalu dihapus dan dibatalkan', (tester) async {
      await open(tester);
      c
          .read(manageProvider.notifier)
          .saveExpense(e.id, kind: ExpenseKind.lapangan, amount: 120000);
      await go(tester, '/sesi/${e.id}/pengeluaran');
      await tap(tester, find.text('Sewa lapangan'));
      await type(tester, find.byKey(const Key('nominal')), '100000');
      await tap(tester, find.text('Simpan'));
      expect(c.read(manageProvider).events.single.spent, 100000);

      await tap(tester, find.text('Sewa lapangan'));
      await tap(tester, find.text('Hapus pengeluaran'));
      expect(c.read(manageProvider).events.single.expenses, isEmpty);
      await tester.tap(find.text('Batalkan'));
      await tester.pumpAndSettle();
      expect(c.read(manageProvider).events.single.spent, 100000);
    });

    testWidgets('muat di layar kecil dengan huruf besar', (tester) async {
      await open(tester, small: true);
      c
          .read(manageProvider.notifier)
          .saveExpense(
            e.id,
            kind: ExpenseKind.lapangan,
            amount: 12500000,
            note: 'Sewa tiga lapangan untuk dua belas jam',
          );
      await tester.pumpAndSettle();
      await go(tester, '/sesi/${e.id}/pengeluaran');
      await tap(tester, find.text('Catat pengeluaran'));
      expect(tester.takeException(), isNull);
    });
  });

  group('bayar dulu', () {
    testWidgets('Sistem iuran: hanya untuk yang dibayar sebelum main', (
      tester,
    ) async {
      await start(tester, managed: _pb());
      c.read(routerProvider).go('/kelola/iuran');
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Sistem iuran'));
      await tap(tester, find.text('Harus bayar dulu'));
      await tap(tester, find.text('Bayar setelah main'));
      expect(find.text('Harus bayar dulu'), findsNothing);
      await tap(tester, find.text('Bayar sebelum main'));
      await tap(tester, find.text('Simpan'));
      expect(c.read(manageProvider).duesSystem.payFirst, isTrue);
    });

    SessionEvent event({
      String id = 's1',
      int day = 18,
      int? quota,
      int? coachFee,
      Map<String, Rsvp> rsvps = const {},
      DateTime? createdAt,
    }) => SessionEvent(
      id: id,
      title: 'Latihan rutin',
      start: DateTime(2026, 11, day, 19),
      durationMinutes: 120,
      venue: 'GOR Uji',
      quota: quota,
      coachFee: coachFee,
      rsvps: rsvps,
      createdAt: createdAt,
    );

    Membership member(List<SessionEvent> events) => Membership(
      pbId: 'pb-1',
      memberId: 'saya',
      type: MemberType.tetap,
      fee: 30000,
      duesSystem: const DuesSystem(payFirst: true),
      paymentInfo: 'BCA 1234567890 a.n. Bryan',
      events: events,
    );

    Future<void> openClub(
      WidgetTester tester,
      List<SessionEvent> events, {
      bool small = false,
    }) async {
      await start(
        tester,
        pbs: [copyPb(_pb(), id: 'pb-1')],
        memberships: [member(events)],
        small: small,
      );
      c.read(routerProvider).push('/pb-ku/pb-1');
      await tester.pumpAndSettle();
    }

    SessionEvent mine([String id = 's1']) =>
        c.read(membershipProvider).single.eventById(id)!;

    testWidgets('menjawab ikut membuka lembar bukti, dan baru tercatat ikut '
        'setelah buktinya terkirim', (tester) async {
      await openClub(tester, [event(coachFee: 15000)]);
      expect(find.text('Bayar Rp45.000 dulu untuk ikut'), findsOneWidget);
      await tap(tester, find.text('Ikut main'));
      expect(find.text('Kirim bukti & ikut'), findsOneWidget);
      expect(find.text('Rp15.000'), findsOneWidget);
      expect(mine().rsvps, isEmpty);

      // Ditutup tanpa membayar: jawabannya tidak berubah.
      await tester.tapAt(const Offset(195, 20));
      await tester.pumpAndSettle();
      expect(find.text('Kirim bukti & ikut'), findsNothing);
      expect(mine().rsvps, isEmpty);

      await tap(tester, find.text('Ikut main'));
      await tap(tester, find.text('Galeri'));
      await tap(tester, find.text('Kirim bukti & ikut'));
      expect(mine().rsvps['saya'], Rsvp.ikut);
      expect(mine().dues['saya']!.awaitingCheck, isTrue);
      expect(mine().dues['saya']!.amount, 45000);
    });

    testWidgets('berlaku juga di sesi lain', (tester) async {
      await openClub(tester, [
        event(rsvps: {'saya': Rsvp.tidak}),
        event(id: 's2', day: 25),
      ]);
      await tap(tester, find.text('Ikut'));
      expect(find.text('Kirim bukti & ikut'), findsOneWidget);
      expect(mine('s2').rsvps, isEmpty);
    });

    testWidgets('batal ikut menyebut tanggal sesinya lengkap', (tester) async {
      await openClub(tester, [
        event(rsvps: {'saya': Rsvp.tidak}),
        event(id: 's2', day: 25, rsvps: {'saya': Rsvp.ikut}),
      ]);
      // Barisnya ditekan, jawabannya diubah dari lembar yang ikut.
      await tap(tester, find.text('Kamu ikut'));
      await tap(tester, find.text('Ubah').last);
      expect(
        find.text('Batal ikut sesi Rabu, 25 November 2026?'),
        findsOneWidget,
      );
    });

    testWidgets('kuota penuh: langsung masuk daftar tunggu', (tester) async {
      await openClub(tester, [
        event(quota: 1, rsvps: {'lain': Rsvp.ikut}),
      ]);
      await tap(tester, find.text('Masuk daftar tunggu'));
      expect(find.text('Kirim bukti & ikut'), findsNothing);
      expect(mine().rsvps['saya'], Rsvp.tunggu);
    });

    testWidgets('dari Notifikasi pun lembarnya dibuka dulu', (tester) async {
      await start(
        tester,
        pbs: [copyPb(_pb(), id: 'pb-1')],
        memberships: [
          member([event(day: 17)]),
        ],
      );
      expect(
        playerNotices(
          c.read(membershipProvider),
          _now,
          const {},
        ).map((n) => n.kind),
        contains(NoticeKind.session),
      );
      c.read(routerProvider).push('/notifikasi');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Ikut main'));
      expect(find.text('Kirim bukti & ikut'), findsOneWidget);
      expect(mine().rsvps, isEmpty);
      await tap(tester, find.text('Galeri'));
      await tap(tester, find.text('Kirim bukti & ikut'));
      expect(mine().rsvps['saya'], Rsvp.ikut);
    });

    testWidgets('aturannya tertulis untuk member', (tester) async {
      await start(
        tester,
        pbs: [
          copyPb(
            _pb(coachFee: 15000, feeCovers: {FeeItem.lapangan}),
            id: 'pb-1',
          ),
        ],
        memberships: [
          member([event()]),
        ],
      );
      c.read(routerProvider).push('/pb-ku/pb-1');
      await tester.pumpAndSettle();
      await show(tester, find.text('Aturan iuran'));
      expect(find.textContaining('termasuk sewa lapangan'), findsOneWidget);
      expect(
        find.text('Kamu tercatat ikut setelah buktinya terkirim'),
        findsOneWidget,
      );
    });

    testWidgets('lembarnya muat di layar kecil dengan huruf besar', (
      tester,
    ) async {
      await openClub(tester, [event(coachFee: 15000)], small: true);
      await tap(tester, find.text('Ikut main'));
      await show(tester, find.text('Kirim bukti & ikut'));
      expect(tester.takeException(), isNull);
    });
  });
}
