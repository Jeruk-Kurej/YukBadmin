import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/data/gear_repository.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/manage/data/import_parser.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/pages/join_requests_section.dart';
import 'package:yukbadmin/features/manage/pages/members_page.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/join_request.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/join_request_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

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
  memberTypes: {MemberType.tetap, MemberType.insidental},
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

const _shop = Shop(
  id: 'toko-uji',
  name: 'Toko Uji',
  address: 'Jl. Uji No. 1, Surabaya',
  district: 'Gubeng',
  whatsapp: '6282199990000',
  hours: 'Setiap hari 09.00–21.00',
  description: '',
);

/// Nama berurutan menurut abjad: "P01 Uji", "P02 Uji", dan seterusnya.
String _name(int i) => 'P${'$i'.padLeft(2, '0')} Uji';

class _Rows implements NoteParser {
  const _Rows(this.rows);

  final List<ImportRow> rows;

  @override
  Future<List<ImportRow>> parse(String text) async => [...rows];
}

class _Gear extends SeedGearRepository {
  const _Gear();

  @override
  Future<List<Shop>> fetchShops() async => const [_shop];

  @override
  Future<List<Product>> fetchProducts() async => [
    for (var i = 1; i <= 23; i++)
      Product(
        id: 'produk-$i',
        shopId: _shop.id,
        name: _name(i),
        category: GearCategory.grip,
        price: 20000,
        inStock: true,
        description: '',
      ),
  ];
}

/// Daftar orang yang panjang dibagi 10 per halaman di layar pengurus.
void main() {
  // Huruf aslinya dimuat: huruf bawaan tes jauh lebih lebar, jadi layar kecil
  // terlihat meluber padahal di HP muat.
  setUpAll(() async {
    final fonts = {
      YbFonts.isi: 'PlusJakartaSans',
      YbFonts.judul: 'BricolageGrotesque',
      YbFonts.skor: 'BarlowCondensed',
    };
    for (final e in fonts.entries) {
      final loader = FontLoader(e.key);
      for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
        if (f.path.contains(e.value) && f.path.endsWith('.ttf')) {
          loader.addFont(
            Future.value(ByteData.sublistView(f.readAsBytesSync())),
          );
        }
      }
      await loader.load();
    }
  });

  Future<ProviderContainer> start(
    WidgetTester tester, {
    bool small = false,
    int members = 0,
    List<ImportRow> notes = const [],
    int requests = 0,
    bool admin = false,
  }) async {
    tester.view.physicalSize = small
        ? const Size(320, 640)
        : const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = small ? 1.3 : 1;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          nowProvider.overrideWithValue(() => DateTime(2026, 11, 16, 10)),
          noteParserProvider.overrideWithValue(_Rows(notes)),
          if (requests > 0)
            pendingJoinRequestsProvider.overrideWithValue([
              for (var i = 1; i <= requests; i++)
                JoinRequest(
                  id: 'jr-$i',
                  pbId: _pb.id,
                  account: 'pemain$i@contoh.id',
                  name: 'Calon ${'$i'.padLeft(2, '0')}',
                  whatsapp: '62822222222${'$i'.padLeft(2, '0')}',
                  createdAt: DateTime(2026, 11, 15),
                ),
            ]),
          if (admin) ...[
            adminEmailsProvider.overrideWithValue({'bryan@contoh.id'}),
            gearRepositoryProvider.overrideWithValue(const _Gear()),
          ],
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    if (admin) {
      await tester.pumpAndSettle();
      await c.read(isAdminProvider.future);
      return c;
    }
    final manage = c.read(manageProvider.notifier)..registerPb(_pb);
    for (var i = 1; i <= members; i++) {
      manage.addMember(name: _name(i), type: MemberType.tetap);
    }
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> open(WidgetTester tester, ProviderContainer c, String p) async {
    unawaited(c.read(routerProvider).push(p));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder pager([Finder? within]) {
    final f = find.byType(YbPager, skipOffstage: false);
    return within == null ? f : find.descendant(of: within, matching: f);
  }

  Finder name(int i) => find.text(_name(i), skipOffstage: false);

  Future<void> scrollToPager(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.byType(YbPager),
      300,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  /// Pindah halaman lewat pager (nomor mulai dari 1).
  Future<void> goTo(WidgetTester tester, int page, [Finder? within]) async {
    tester.widget<YbPager>(pager(within)).onChanged(page - 1);
    await tester.pumpAndSettle();
  }

  /// Sesi per orang yang dihadiri semua member.
  String session(ProviderContainer c, UsageMode mode) {
    final manage = c.read(manageProvider.notifier)
      ..setDuesSystem(DuesSystem(timing: DuesTiming.perOrang, usageMode: mode));
    final id = c.read(manageProvider).events.first.id;
    manage.saveAttendance(id, {
      for (final m in c.read(manageProvider).members) m.id,
    });
    return id;
  }

  String memberId(ProviderContainer c, int i) =>
      c.read(manageProvider).members.firstWhere((m) => m.name == _name(i)).id;

  for (final small in [false, true]) {
    final size = small ? 'layar kecil teks besar' : 'layar biasa';

    testWidgets(
      'Catat pemakaian: angka tetap ada saat pindah halaman ($size)',
      (tester) async {
        final c = await start(tester, small: small, members: 23);
        final id = session(c, UsageMode.perOrang);
        await open(tester, c, '/sesi/$id/pemakaian');
        expect(find.text('23 hadir', skipOffstage: false), findsOneWidget);
        expect(find.text('Total 23 pemain'), findsOneWidget);

        await tap(tester, find.byTooltip('Tambah Match').first);
        await scrollToPager(tester);
        expect(tester.widget<YbPager>(pager()).pageCount, 3);
        expect(name(10), findsOneWidget);
        expect(name(11), findsNothing);

        await goTo(tester, 2);
        expect(name(11), findsOneWidget);
        expect(name(1), findsNothing);
        await tap(tester, find.byTooltip('Tambah Shuttlecock').first);
        expect(tester.takeException(), isNull);

        final usage = c.read(manageProvider).eventById(id)!.usage;
        expect(usage[memberId(c, 1)]!.matches, 1);
        expect(usage[memberId(c, 11)]!.shuttles, 1);

        await scrollToPager(tester);
        await goTo(tester, 1);
        expect(name(1), findsOneWidget);
        expect(find.text('1'), findsWidgets);
      },
    );

    testWidgets('Tagihan sesi: dibagi per halaman, jumlahnya semua ($size)', (
      tester,
    ) async {
      final c = await start(tester, small: small, members: 12);
      final id = session(c, UsageMode.perOrang);
      for (final m in c.read(manageProvider).members) {
        c
            .read(manageProvider.notifier)
            .setUsage(id, m.id, const Usage(matches: 1));
      }
      await open(tester, c, '/sesi/$id/tagihan');
      expect(find.text('Kirim tagihan ke 12 pemain'), findsOneWidget);
      await scrollToPager(tester);
      expect(name(11), findsNothing);
      await goTo(tester, 2);
      expect(name(11), findsOneWidget);
      expect(name(12), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Kirim tagihan ke 12 pemain'));
      await tester.pumpAndSettle();
      expect(c.read(manageProvider).eventById(id)!.dues, hasLength(12));
    });

    testWidgets('Pilih pemain match: pilihan lintas halaman tetap ($size)', (
      tester,
    ) async {
      final c = await start(tester, small: small, members: 23);
      final id = session(c, UsageMode.perMatch);
      await open(tester, c, '/sesi/$id/pemakaian');
      await tap(tester, find.text('Tambah match'));
      final sheet = find.byType(BottomSheet);
      // Pilihan memakai nama depan.
      Finder chip(int i) => find.descendant(
        of: sheet,
        matching: find.text(_name(i).split(' ').first, skipOffstage: false),
      );
      expect(chip(10), findsOneWidget);
      expect(chip(11), findsNothing);
      await tap(tester, chip(1));
      await tap(tester, chip(2));
      await goTo(tester, 3, sheet);
      expect(chip(1), findsNothing);
      await tap(tester, chip(22));
      await tap(tester, chip(23));
      // Yang dipilih di halaman lain tetap terbaca.
      expect(find.text('4 dari 4 dipilih: P01, P02, P22, P23'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Simpan match'));
      expect(c.read(manageProvider).eventById(id)!.matches.single.players, [
        for (final i in [1, 2, 22, 23]) memberId(c, i),
      ]);
    });

    testWidgets('Lihat sebagai member: 10 nama per halaman ($size)', (
      tester,
    ) async {
      final c = await start(tester, small: small, members: 12);
      await open(tester, c, '/kelola/lihat-member');
      await scrollToPager(tester);
      expect(name(10), findsOneWidget);
      expect(name(11), findsNothing);
      await goTo(tester, 2);
      expect(tester.takeException(), isNull);
      await tap(tester, name(12));
      expect(find.text('Sebagai P12'), findsOneWidget);
    });

    testWidgets('Pembatalan: tiap bagian punya halamannya sendiri ($size)', (
      tester,
    ) async {
      final c = await start(tester, small: small, members: 12);
      final manage = c.read(manageProvider.notifier)
        ..setDuesSystem(const DuesSystem());
      final id = c.read(manageProvider).events.first.id;
      for (final m in c.read(manageProvider).members) {
        manage
          ..setRsvp(id, m.id, Rsvp.ikut)
          ..setPaid(id, m.id, true)
          ..setRsvp(id, m.id, Rsvp.tidak)
          ..setRefundStatus(id, m.id, RefundStatus.perlu);
      }
      await open(tester, c, '/kelola/pembatalan');
      Finder row(int i) =>
          find.textContaining('${_name(i)} · ', skipOffstage: false);
      await scrollToPager(tester);
      expect(row(11), findsNothing);
      await goTo(tester, 2);
      expect(row(1), findsNothing);
      expect(row(12), findsOneWidget);
      expect(tester.takeException(), isNull);
      final done = find.text('Tandai sudah dikembalikan');
      expect(done, findsNWidgets(2));
      await tap(tester, done.last);
      expect(
        c
            .read(manageProvider)
            .refunds
            .where((r) => r.$3.refund!.status == RefundStatus.selesai)
            .single
            .$2,
        memberId(c, 12),
      );
      // Halaman tidak terlempar ke awal.
      expect(row(11), findsOneWidget);
      expect(row(1), findsNothing);
    });

    testWidgets('Hasil impor: halaman dan "Perlu dicek" ($size)', (
      tester,
    ) async {
      final c = await start(
        tester,
        small: small,
        notes: [
          for (var i = 1; i <= 23; i++)
            ImportRow(
              name: _name(i),
              type: MemberType.tetap,
              needsReview: i > 12,
              reason: i > 12 ? 'Jenis tidak tertulis' : null,
            ),
        ],
      );
      await open(tester, c, '/impor');
      await tester.enterText(find.byType(TextField).last, 'catatan');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Baca catatan'));
      await tester.pumpAndSettle();
      expect(find.text('Cek 11 baris dulu'), findsOneWidget);
      await scrollToPager(tester);
      expect(name(11), findsNothing);
      await goTo(tester, 3);
      // Baris yang dibuang harus baris yang tampil, bukan urutan di halaman.
      await tap(tester, find.byTooltip('Buang ${_name(23)}'));
      expect(name(23), findsNothing);
      expect(name(22), findsOneWidget);

      // Ganti saringan mulai lagi dari halaman pertama.
      await tester.drag(find.byType(ListView).last, const Offset(0, 4000));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Perlu dicek 10'));
      expect(name(13), findsOneWidget);
      expect(pager(), findsNothing);
      await tester.drag(find.byType(ListView).last, const Offset(0, 4000));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Semua 22'));
      expect(name(1), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Permintaan gabung: 10 per halaman ($size)', (tester) async {
      final c = await start(tester, small: small, members: 1, requests: 12);
      c.read(routerProvider).go('/kelola/member');
      await tester.pumpAndSettle();
      final section = find.byType(JoinRequestsSection, skipOffstage: false);
      Finder row(int i) =>
          find.text('Calon ${'$i'.padLeft(2, '0')}', skipOffstage: false);
      expect(find.text('Permintaan gabung (12)'), findsOneWidget);
      expect(row(10), findsOneWidget);
      expect(row(11), findsNothing);
      await goTo(tester, 2, section);
      expect(row(12), findsOneWidget);
      expect(row(1), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Terima permintaan: catatan lama dibagi per halaman ($size)', (
      tester,
    ) async {
      final c = await start(tester, small: small, members: 23);
      c.read(routerProvider).go('/kelola/member');
      await tester.pumpAndSettle();
      unawaited(
        showAcceptJoinSheet(
          tester.element(find.byType(MembersPage)),
          JoinRequest(
            id: 'jr-1',
            pbId: _pb.id,
            account: 'rina@contoh.id',
            name: 'Rina Pratiwi',
            whatsapp: '6282222222222',
            createdAt: DateTime(2026, 11, 15),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('Pilih dari member lain (23)'));
      final sheet = find.byType(BottomSheet);
      Finder option(int i) => find.descendant(of: sheet, matching: name(i));
      expect(option(11), findsNothing);
      await goTo(tester, 2, sheet);
      await tap(tester, option(12));
      await goTo(tester, 1, sheet);
      expect(option(12), findsNothing);
      // Yang dipilih di halaman lain tetap terbaca.
      expect(find.text('Dipilih: ${_name(12)}'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Produk toko di admin: 10 per halaman ($size)', (tester) async {
      final c = await start(tester, small: small, admin: true);
      await open(tester, c, '/admin/toko/${_shop.id}');
      await scrollToPager(tester);
      expect(name(10), findsOneWidget);
      expect(name(11), findsNothing);
      await goTo(tester, 3);
      expect(name(23), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('sampai 10 orang tidak ada nomor halaman', (tester) async {
    final c = await start(tester, members: 10);
    final id = session(c, UsageMode.perOrang);
    await open(tester, c, '/sesi/$id/pemakaian');
    await tester.drag(find.byType(ListView).last, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(name(10), findsOneWidget);
    expect(pager(), findsNothing);
    await open(tester, c, '/kelola/lihat-member');
    expect(pager(), findsNothing);
  });
}
