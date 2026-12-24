import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/account/state/phone_alerts.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/payment/payment.dart';
import 'package:yukbadmin/features/pb/data/pb_codec.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/pb_plus/pb_plus_models.dart';
import 'package:yukbadmin/features/pb_plus/pb_plus_providers.dart';
import 'package:yukbadmin/features/pb_plus/pb_plus_reports.dart';
import 'package:yukbadmin/main.dart';

/// Senin, 16 November 2026 pukul 10.00.
final _now = DateTime(2026, 11, 16, 10);

const _pb = Pb(
  id: 'pb-plus-uji',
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
);

Member _member(String id) =>
    Member(id: id, name: 'Member $id', type: MemberType.tetap);

SessionEvent _event(String id, DateTime start, Set<String> who) => SessionEvent(
  id: id,
  title: 'Sesi $id',
  start: start,
  durationMinutes: 120,
  venue: 'GOR Uji',
  attendees: who,
  attendanceSaved: who.isNotEmpty,
);

void main() {
  group('harga dan batas', () {
    test('angka awal sementara sama dengan rencana', () {
      const c = PbPlusConfig.fallback;
      expect(c.priceMonth, 49000);
      expect(c.priceYear, 490000);
      expect(c.memberLimit, 35);
      expect(c.graceDays, 30);
      expect(c.managersFree, 1);
      expect(c.managersPlus, 5);
      expect(c.yearFreeMonths, 2);
    });

    test('dibaca dari baris tabel pb_plus_config, sisanya angka awal', () {
      final c = PbPlusConfig.fromRows([
        {'key': 'price_month', 'value': 59000},
        {'key': 'member_limit', 'value': 40},
      ]);
      expect(c.priceMonth, 59000);
      expect(c.memberLimit, 40);
      expect(c.priceYear, 490000);
    });
  });

  group('member aktif dan status', () {
    final members = [
      for (final i in ['a', 'b', 'c', 'd']) _member(i),
    ];
    final events = [
      _event('baru', _now.subtract(const Duration(days: 3)), {'a', 'b'}),
      _event('lama', _now.subtract(const Duration(days: 45)), {'c'}),
      _event('depan', _now.add(const Duration(days: 3)), {'d'}),
    ];

    test('hanya yang hadir di sesi 30 hari terakhir yang aktif', () {
      expect(activeMembersOf(members: members, events: events, now: _now), 2);
    });

    PbPlusStatus status({
      DateTime? since,
      DateTime? plusUntil,
      int limit = 2,
    }) => computePlusStatus(
      plusUntil: plusUntil,
      members: members,
      events: events,
      config: PbPlusConfig(memberLimit: limit),
      now: _now,
      limitSince: since,
    );

    test('di bawah batas: tidak ditahan, tanpa masa tenggang', () {
      final s = status(limit: 3);
      expect(s.atLimit, isFalse);
      expect(s.blocked, isFalse);
      expect(s.graceUntil, isNull);
    });

    test('mencapai batas: masa tenggang 30 hari, belum ditahan', () {
      final since = _now.subtract(const Duration(days: 10));
      final s = status(since: since);
      expect(s.atLimit, isTrue);
      expect(s.graceUntil, since.add(const Duration(days: 30)));
      expect(s.blocked, isFalse);
    });

    test('masa tenggang lewat: member baru ditahan', () {
      final s = status(since: _now.subtract(const Duration(days: 31)));
      expect(s.blocked, isTrue);
    });

    test('PB Plus tidak pernah ditahan walau batas terlewati', () {
      final s = status(
        since: _now.subtract(const Duration(days: 90)),
        plusUntil: _now.add(const Duration(days: 20)),
      );
      expect(s.plus, isTrue);
      expect(s.atLimit, isFalse);
      expect(s.blocked, isFalse);
      expect(s.maxManagers, 5);
    });

    test('Plus yang sudah lewat tanggalnya kembali Gratis', () {
      final s = status(plusUntil: _now.subtract(const Duration(days: 1)));
      expect(s.plus, isFalse);
      expect(s.maxManagers, 1);
    });

    test('dekat batas: 5 member sebelum batas', () {
      const c = PbPlusConfig();
      PbPlusStatus at(int n) =>
          PbPlusStatus(plus: false, activeMembers: n, config: c);
      expect(at(29).nearLimit, isFalse);
      expect(at(30).nearLimit, isTrue);
      expect(at(35).nearLimit, isFalse);
      expect(at(35).atLimit, isTrue);
    });

    test('jawaban server dibaca, sisa hari dan akan berakhir dihitung', () {
      final s = PbPlusStatus.fromJson({
        'plus': true,
        'plan_until': _now.add(const Duration(days: 10)).toIso8601String(),
        'active_members': 12,
        'member_limit': 35,
        'grace_until': null,
        'blocked': false,
        'price_month': 49000,
        'price_year': 490000,
        'managers_free': 1,
        'managers_plus': 5,
      });
      expect(s.plus, isTrue);
      expect(s.activeMembers, 12);
      expect(s.daysLeft(_now), 10);
      expect(s.endingSoon(_now), isTrue);
      expect(s.endingSoon(_now, days: 5), isFalse);
    });
  });

  group('Pb.plusUntil', () {
    test('isPlus mengikuti tanggal berakhir dan bertahan di cache', () {
      final plus = copyPb(_pb, plusUntil: _now.add(const Duration(days: 5)));
      expect(_pb.isPlus(_now), isFalse);
      expect(plus.isPlus(_now), isTrue);
      expect(plus.isPlus(_now.add(const Duration(days: 6))), isFalse);
      final again = pbFromJson(pbToJson(plus));
      expect(again.plusUntil, plus.plusUntil);
      expect(pbFromJson(pbToJson(_pb)).plusUntil, isNull);
    });

    test(
      'extendPlusLocal menyambung dari tanggal berakhir yang lebih akhir',
      () {
        final c = ProviderContainer();
        addTearDown(c.dispose);
        final n = c.read(manageProvider.notifier)..registerPb(_pb);
        n.extendPlusLocal(1, _now);
        expect(
          c.read(manageProvider).pb!.plusUntil,
          DateTime(2026, 12, 16, 10),
        );
        n.extendPlusLocal(12, _now);
        expect(
          c.read(manageProvider).pb!.plusUntil,
          DateTime(2027, 12, 16, 10),
        );
      },
    );
  });

  group('laporan', () {
    Due due(int amount, {bool paid = false}) => Due(amount: amount, paid: paid);

    test('laporan kas per bulan, dari yang terbaru', () {
      final events = [
        SessionEvent(
          id: 'nov-1',
          title: 'A',
          start: DateTime(2026, 11, 4, 19),
          durationMinutes: 120,
          venue: 'GOR',
          dues: {'a': due(50000, paid: true), 'b': due(50000)},
        ),
        SessionEvent(
          id: 'nov-2',
          title: 'B',
          start: DateTime(2026, 11, 11, 19),
          durationMinutes: 120,
          venue: 'GOR',
          dues: {'a': due(50000, paid: true)},
        ),
        SessionEvent(
          id: 'okt-1',
          title: 'C',
          start: DateTime(2026, 10, 28, 19),
          durationMinutes: 120,
          venue: 'GOR',
          dues: {'a': due(40000)},
        ),
        // Tanpa iuran: tidak masuk laporan.
        _event('kosong', DateTime(2026, 9, 2, 19), {}),
      ];
      final months = cashReport(events);
      expect(months.map((m) => m.label), ['November 2026', 'Oktober 2026']);
      expect(months.first.sessions, 2);
      expect(months.first.billed, 150000);
      expect(months.first.collected, 100000);
      expect(months.first.outstanding, 50000);
      expect(months.last.outstanding, 40000);
    });

    test('rekap kehadiran hanya sesi tercatat 90 hari terakhir', () {
      final members = [_member('a'), _member('b')];
      final events = [
        _event('1', _now.subtract(const Duration(days: 7)), {'a', 'b'}),
        _event('2', _now.subtract(const Duration(days: 14)), {'a'}),
        _event('lama', _now.subtract(const Duration(days: 200)), {'b'}),
        _event('tak-tercatat', _now.subtract(const Duration(days: 3)), {}),
      ];
      final rows = attendanceRecap(members: members, events: events, now: _now);
      expect(rows.first.member.id, 'a');
      expect(rows.first.attended, 2);
      expect(rows.first.sessions, 2);
      expect(rows.first.percent, 100);
      expect(rows.last.percent, 50);
    });

    test('CSV memberi tanda kutip pada koma dan kutip', () {
      expect(csvCell('Andi, B'), '"Andi, B"');
      expect(csvCell('Dia "Bos"'), '"Dia ""Bos"""');
      expect(csvCell(12), '12');
      final rows = attendanceRecap(
        members: [Member(id: 'a', name: 'Andi, B', type: MemberType.tetap)],
        events: [
          _event('1', _now.subtract(const Duration(days: 1)), {'a'}),
        ],
        now: _now,
      );
      expect(
        attendanceCsv(rows),
        'Member,Hadir,Sesi,Persen\n"Andi, B",1,1,100',
      );
    });

    test('sesi dengan iuran belum lunas dalam 14 hari terakhir', () {
      final events = [
        SessionEvent(
          id: 'baru',
          title: 'Baru',
          start: _now.subtract(const Duration(days: 2)),
          durationMinutes: 120,
          venue: 'GOR',
          dues: {'a': due(50000)},
        ),
        SessionEvent(
          id: 'lama',
          title: 'Lama',
          start: _now.subtract(const Duration(days: 30)),
          durationMinutes: 120,
          venue: 'GOR',
          dues: {'a': due(50000)},
        ),
        SessionEvent(
          id: 'lunas',
          title: 'Lunas',
          start: _now.subtract(const Duration(days: 3)),
          durationMinutes: 120,
          venue: 'GOR',
          dues: {'a': due(50000, paid: true)},
        ),
      ];
      expect(eventsWithUnpaid(events, _now).map((e) => e.id), ['baru']);
    });
  });

  group('di layar', () {
    Future<ProviderContainer> start(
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
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      c.read(manageProvider.notifier).registerPb(_pb);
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

    /// Mengisi PB dengan [n] member yang semuanya hadir di sesi 3 hari lalu.
    void fillActive(ProviderContainer c, int n) {
      final notifier = c.read(manageProvider.notifier);
      final ids = [
        for (var i = 0; i < n; i++)
          notifier.addMember(name: 'Member $i', type: MemberType.tetap).id,
      ];
      final event = notifier.addEvent(
        title: 'Sesi lalu',
        start: _now.subtract(const Duration(days: 3)),
        durationMinutes: 120,
        venue: 'GOR Uji',
      );
      notifier.saveAttendance(event.id, ids.toSet());
    }

    testWidgets('Paket PB: Gratis, bayar bulanan (demo), lalu jadi Plus', (
      tester,
    ) async {
      final c = await start(tester);
      c.read(routerProvider).push('/kelola/paket');
      await tester.pumpAndSettle();
      expect(find.text('PB Gratis'), findsOneWidget);
      expect(find.text('Member aktif 0 dari 35'), findsOneWidget);
      // Beda kedua paket dalam satu tabel, dan paket sendiri ditandai.
      expect(find.text('Gratis'), findsOneWidget);
      expect(find.text('Tanpa batas'), findsOneWidget);
      expect(find.text('Paketmu'), findsOneWidget);
      // Satu tombol bayar yang harganya mengikuti pilihan.
      expect(find.text('Bayar Rp49.000'), findsOneWidget);

      await tap(tester, find.text('Bayar Rp49.000'));
      expect(find.text('PB Plus'), findsWidgets);
      expect(find.textContaining('Berlaku sampai'), findsOneWidget);
      expect(c.read(manageProvider).pb!.isPlus(_now), isTrue);
      expect(find.text('Perpanjang Rp49.000'), findsOneWidget);
      // Fitur Plus bisa langsung dibuka dari sini.
      await tap(tester, find.text('Rekap kehadiran').first);
      expect(c.read(routerProvider).state.uri.path, '/kelola/rekap-kehadiran');
    });

    testWidgets('Paket PB: pilih 1 tahun, tombol dan masa berlaku mengikuti', (
      tester,
    ) async {
      final c = await start(tester);
      c.read(routerProvider).push('/kelola/paket');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('1 tahun'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Gratis 2 bulan'), findsOneWidget);
      await tap(tester, find.text('1 tahun'));
      expect(find.text('Bayar Rp49.000'), findsNothing);
      await tap(tester, find.text('Bayar Rp490.000'));
      expect(
        c.read(manageProvider).pb!.plusUntil,
        DateTime(_now.year + 1, _now.month, _now.day, _now.hour, _now.minute),
      );
    });

    testWidgets(
      'batas tercapai: masa tenggang dulu, lalu member baru ditahan',
      (tester) async {
        final c = await start(tester);
        fillActive(c, 35);
        await tester.pumpAndSettle();
        c.read(routerProvider).push('/kelola/paket');
        await tester.pumpAndSettle();
        expect(find.text('Member aktif 35 dari 35'), findsOneWidget);
        expect(find.textContaining('Batas tercapai'), findsOneWidget);
        expect(c.read(limitSinceProvider), _now);

        // Masa tenggang berjalan: member baru masih diterima.
        c.read(routerProvider).go('/kelola/member');
        await tester.pumpAndSettle();
        await tap(tester, find.text('Tambah'));
        await tester.enterText(find.byType(TextFormField).first, 'Orang Baru');
        await tester.pumpAndSettle();
        await tap(tester, find.text('Simpan'));
        expect(
          c.read(manageProvider).members.any((m) => m.name == 'Orang Baru'),
          isTrue,
        );

        // Masa tenggang habis: ditahan dan dijelaskan.
        c
            .read(limitSinceProvider.notifier)
            .set(_now.subtract(const Duration(days: 31)));
        await tester.pumpAndSettle();
        await tap(tester, find.text('Tambah'));
        await tester.enterText(find.byType(TextFormField).first, 'Orang Lagi');
        await tester.pumpAndSettle();
        await tap(tester, find.text('Simpan'));
        expect(find.text('Member baru ditahan'), findsOneWidget);
        expect(
          c.read(manageProvider).members.any((m) => m.name == 'Orang Lagi'),
          isFalse,
        );
      },
    );

    testWidgets('beranda pengurus mengingatkan saat 30 dari 35 member aktif', (
      tester,
    ) async {
      final c = await start(tester);
      fillActive(c, 30);
      c.read(routerProvider).go('/kelola/beranda');
      await tester.pumpAndSettle();
      expect(find.text('30 dari 35 member aktif'), findsOneWidget);
      await tap(tester, find.byTooltip('Tutup pengingat'));
      expect(find.text('30 dari 35 member aktif'), findsNothing);
    });

    testWidgets('PB Gratis melihat pratinjau, PB Plus melihat laporan kas', (
      tester,
    ) async {
      final c = await start(tester);
      c.read(routerProvider).push('/kelola/laporan-kas');
      await tester.pumpAndSettle();
      // PB Gratis langsung melihat paywall dengan contoh yang bergerak.
      expect(find.text('Iuran beres tanpa hitung manual'), findsOneWidget);
      expect(find.textContaining('Contoh · '), findsOneWidget);
      expect(find.text('Coba PB Plus'), findsOneWidget);
      expect(find.text('Salin sebagai tabel'), findsNothing);

      c.read(manageProvider.notifier).extendPlusLocal(1, _now);
      await tester.pumpAndSettle();
      expect(find.text('Coba PB Plus'), findsNothing);
      expect(find.text('Belum ada iuran tercatat'), findsOneWidget);
    });

    testWidgets('rekap kehadiran PB Plus menampilkan persentase', (
      tester,
    ) async {
      final c = await start(tester);
      fillActive(c, 2);
      c.read(manageProvider.notifier).extendPlusLocal(1, _now);
      c.read(routerProvider).push('/kelola/rekap-kehadiran');
      await tester.pumpAndSettle();
      expect(find.text('Hadir 1 dari 1 sesi'), findsNWidgets(2));
      expect(find.text('100%'), findsNWidgets(2));
    });

    testWidgets('layar baru di layar kecil dan teks besar tidak meluber', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      fillActive(c, 35);
      final router = c.read(routerProvider);
      for (final plus in [false, true]) {
        if (plus) c.read(manageProvider.notifier).extendPlusLocal(1, _now);
        for (final path in [
          '/kelola/beranda',
          '/kelola/paket',
          '/kelola/laporan-kas',
          '/kelola/rekap-kehadiran',
        ]) {
          router.go(path);
          await tester.pumpAndSettle();
        }
      }
      expect(tester.takeException(), isNull);
    });
  });

  test('pengingat iuran otomatis hanya untuk PB Plus', () async {
    final c = ProviderContainer(
      overrides: [nowProvider.overrideWithValue(() => _now)],
    );
    addTearDown(c.dispose);
    c.listen(pbPlusStatusProvider, (_, _) {});
    final n = c.read(manageProvider.notifier)..registerPb(_pb);
    final andi = n.addMember(name: 'Andi', type: MemberType.tetap);
    final e = n.addEvent(
      title: 'Sesi lalu',
      start: _now.subtract(const Duration(days: 3)),
      durationMinutes: 120,
      venue: 'GOR Uji',
    );
    n.setDue(e.id, andi.id, const Due(amount: 50000));
    await c.read(pbPlusStatusProvider.future);
    expect(c.read(pbPlusAlertsProvider), isEmpty);

    n.extendPlusLocal(1, _now);
    await c.read(pbPlusStatusProvider.future);
    final alerts = c.read(pbPlusAlertsProvider);
    expect(alerts, hasLength(1));
    expect(alerts.single.title, 'Iuran belum dibayar');
    expect(
      alerts.single.body,
      '1 member belum membayar iuran Sesi lalu. Buka Iuran untuk mengingatkan.',
    );

    // Plus yang tinggal 10 hari menambah pengingat perpanjangan.
    n.setPaid(e.id, andi.id, true);
    n.extendPlusLocal(0, _now);
    await c.read(pbPlusStatusProvider.future);
    expect(
      c.read(pbPlusAlertsProvider).map((a) => a.title),
      isNot(contains('Iuran belum dibayar')),
    );
  });

  test('jenis pembayaran PB Plus dikenal app dan server', () {
    expect(PaymentKind.pbPlusBulan.db, 'pb_plus_bulan');
    expect(PaymentKind.pbPlusTahun.db, 'pb_plus_tahun');
    expect(PbPlusPeriod.bulan.kind, PaymentKind.pbPlusBulan);
    expect(PbPlusPeriod.tahun.price(const PbPlusConfig()), 490000);
  });
}
