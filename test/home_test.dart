import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/gear/pages/gear_feed_page.dart';
import 'package:yukbadmin/features/home/empty_day_card.dart';
import 'package:yukbadmin/features/club/data/club_repository.dart';
import 'package:yukbadmin/features/club/pages/session_ticket.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

final _now = DateTime(2026, 11, 16, 10);

class _NoMemberships implements MembershipRepository {
  @override
  List<Membership> forUser(String email, DateTime now) => const [];
}

/// Member PB contoh tanpa satu pun tagihan, untuk keadaan "semua lunas".
class _PaidMemberships implements MembershipRepository {
  @override
  List<Membership> forUser(String email, DateTime now) => const [
    Membership(
      pbId: SeedMembershipRepository.pbId,
      memberId: SeedMembershipRepository.memberId,
      type: MemberType.tetap,
    ),
  ];
}

/// PB contoh dengan nama lain.
class _Renamed implements PbRepository {
  const _Renamed(this.name);

  final String name;

  @override
  Future<List<Pb>> fetchAll() async => [
    for (final pb in await const SeedPbRepository().fetchAll())
      copyPb(pb, name: name),
  ];
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    bool member = true,
    MembershipRepository? memberships,
    bool noSessions = false,
    String? pbName,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nowProvider.overrideWithValue(() => _now),
          if (noSessions) upcomingTicketsProvider.overrideWithValue(const []),
          if (pbName != null)
            pbRepositoryProvider.overrideWithValue(_Renamed(pbName)),
          if (!member)
            membershipRepositoryProvider.overrideWithValue(_NoMemberships())
          else if (memberships != null)
            membershipRepositoryProvider.overrideWithValue(memberships),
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

  String location(ProviderContainer c) =>
      c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('Beranda member', () {
    testWidgets('jadwal, kalender mini, dan iuran; tanpa salinan Cari PB '
        'atau daftar PB-ku', (tester) async {
      final c = await start(tester);
      expect(find.text('Halo, Bryan'), findsOneWidget);
      expect(find.text('Jadwalmu'), findsOneWidget);
      // PB-ku cukup tautan di judul Jadwalmu, bukan seksi sendiri.
      expect(find.text('PB-ku'), findsOneWidget);
      expect(find.text('Cari PB lain'), findsNothing);
      expect(find.text('Iuranku'), findsOneWidget);
      // Beranda tidak lagi meniru Cari PB.
      expect(find.text('PB dekat kamu'), findsNothing);
      expect(find.text('Main malam'), findsNothing);
      // Kartu kas hanya untuk pengurus.
      expect(find.text('Kas PB-mu'), findsNothing);

      // Hari tanpa sesi di kalender mini menampilkan keterangan kosong.
      final tickets = c.read(upcomingTicketsProvider);
      final today = DateTime(_now.year, _now.month, _now.day);
      final free = [for (var i = 0; i < 7; i++) today.add(Duration(days: i))]
          .where((d) => !tickets.any((t) => _sameDay(t.event.start, d)))
          .first;
      final label = _sameDay(free, today)
          ? 'Hari ini ${free.day}, tidak ada sesi'
          : '${dayNames[free.weekday]} ${free.day}, tidak ada sesi';
      await tapVisible(tester, find.bySemanticsLabel(label));
      expect(find.byType(SessionTicket), findsNothing);
      expect(find.byType(EmptyDayCard), findsOneWidget);
      expect(
        find.text('${dayNames[free.weekday]} masih kosong'),
        findsOneWidget,
      );

      // Hari yang ada sesinya menampilkan tiket hari itu saja.
      final busy = tickets.first.event.start;
      final count = tickets.where((t) => _sameDay(t.event.start, busy)).length;
      await tapVisible(
        tester,
        find.bySemanticsLabel(RegExp('${busy.day}, $count sesi\$')),
      );
      expect(find.byType(SessionTicket), findsNWidgets(count));

      // Deretan hari ringkas di atas; tiket hari terpilih di bawahnya.
      final dayCell = find.bySemanticsLabel(
        RegExp('${busy.day}, $count sesi\$'),
      );
      expect(
        tester.getTopLeft(find.byType(SessionTicket).first).dy,
        greaterThan(tester.getTopLeft(dayCell).dy),
      );
      expect(tester.getSize(dayCell).height, lessThan(72));
    });

    testWidgets('tiket menulis nama PB utuh, tidak dipendekkan', (
      tester,
    ) async {
      const name = 'PB Surabaya Timur Raya';
      await start(tester, pbName: name);
      expect(
        find.descendant(
          of: find.byType(SessionTicket).first,
          matching: find.text(name),
        ),
        findsOneWidget,
      );
    });

    testWidgets('tautan PB-ku di judul Jadwalmu membuka daftar PB-ku', (
      tester,
    ) async {
      await start(tester);
      await tapVisible(tester, find.text('PB-ku'));
      // Halaman PB-ku ditumpuk di atas Beranda.
      expect(find.text('Jadwalmu'), findsNothing);
      expect(find.text('PB-ku'), findsWidgets);
      expect(find.byTooltip('Kembali'), findsOneWidget);
    });

    testWidgets('papan skor hero menghitung dari data PB-ku dan bisa '
        'ditekan', (tester) async {
      final c = await start(tester);
      final memberships = c.read(membershipProvider);
      final unanswered = memberships.fold(
        0,
        (s, m) => s + m.unansweredCount(_now),
      );
      final unpaid = memberships.fold(
        0,
        (s, m) => s + m.unpaidDues().fold(0, (t, d) => t + d.$2.amount),
      );
      final weekEnd = DateTime(_now.year, _now.month, _now.day + 7);
      final week = c
          .read(upcomingTicketsProvider)
          .where((t) => t.event.start.isBefore(weekEnd))
          .length;

      expect(find.bySemanticsLabel('$week sesi 7 hari'), findsOneWidget);
      expect(
        find.bySemanticsLabel('$unanswered belum dijawab'),
        findsOneWidget,
      );
      final dues = unpaid == 0
          ? 'Lunas iuran'
          : '${formatRupiahShort(unpaid)} belum lunas';
      expect(find.bySemanticsLabel(dues), findsOneWidget);

      // Iuranku menampilkan total sebagai angka besar.
      if (unpaid > 0) {
        expect(find.text(formatRupiah(unpaid)), findsOneWidget);
      }

      await tapVisible(tester, find.bySemanticsLabel(dues));
      // Riwayat ditumpuk di atas Beranda.
      expect(find.text('Riwayat transaksi'), findsWidgets);
      expect(find.text('Jadwalmu'), findsNothing);
    });

    testWidgets('Iuranku tidak tampil kalau semua iuran lunas', (tester) async {
      await start(tester, memberships: _PaidMemberships());
      expect(find.text('Jadwalmu'), findsOneWidget);
      expect(find.bySemanticsLabel('Lunas iuran'), findsOneWidget);
      expect(find.text('Iuranku'), findsNothing);
      expect(find.text('Semua iuran lunas'), findsNothing);
    });

    testWidgets('pengurus tidak melihat kas di Beranda; ringkasannya ada di '
        'dasbor Kelola', (tester) async {
      final c = await start(tester);
      final pb = (await const SeedPbRepository().fetchAll()).first;
      c.read(manageProvider.notifier).registerPb(pb);
      await tester.pumpAndSettle();
      expect(find.text('Kas PB-mu'), findsNothing);
      c.read(routerProvider).go('/kelola/beranda');
      await tester.pumpAndSettle();
      expect(find.text('Iuran lunas'), findsOneWidget);
    });
  });

  group('jadwal kosong mengarahkan ke Cari PB', () {
    // _now hari Senin, dan tanpa sesi sama sekali hari itu yang terpilih.
    final day = dayNames[_now.weekday]!;

    testWidgets('tombol di hero hanya muncul kalau belum ada sesi', (
      tester,
    ) async {
      await start(tester);
      expect(find.widgetWithText(FilledButton, 'Cari PB'), findsNothing);
    });

    testWidgets('tombol di hero membuka Cari PB', (tester) async {
      final c = await start(tester, noSessions: true);
      await tapVisible(tester, find.widgetWithText(FilledButton, 'Cari PB'));
      expect(location(c), '/cari');
      expect(c.read(filterProvider).weekday, isNull);
    });

    testWidgets('kartu hari kosong membuka Cari PB tersaring ke hari itu, '
        'dan chip hari bisa dihapus', (tester) async {
      final c = await start(tester, noSessions: true);
      c
          .read(filterProvider.notifier)
          .set(const PbFilter(query: 'zzz', weekendOnly: true));
      await tapVisible(tester, find.text('$day masih kosong'));

      expect(location(c), '/cari');
      final filter = c.read(filterProvider);
      expect(filter.weekday, _now.weekday);
      // Saringan lama dibuang supaya hasilnya tidak kosong tanpa sebab.
      expect(filter.query, isEmpty);
      expect(filter.weekendOnly, isFalse);
      final results = c.read(filteredPbProvider).value!;
      expect(
        results.every(
          (pb) => pb.sessions.any((s) => s.weekday == _now.weekday),
        ),
        isTrue,
      );

      await tapVisible(tester, find.bySemanticsLabel('Hari $day'));
      expect(c.read(filterProvider).weekday, isNull);
      expect(find.bySemanticsLabel('Hari $day'), findsNothing);
    });

    testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await start(tester, noSessions: true, size: const Size(320, 640));
      await tapVisible(tester, find.text('$day masih kosong'));
      expect(tester.takeException(), isNull);
    });
  });

  group('Beranda tanpa PB', () {
    testWidgets('langkah memulai, PB tersimpan, dan satu tombol Cari PB', (
      tester,
    ) async {
      final c = await start(tester, member: false);
      expect(find.text('Langkah memulai (0/3)'), findsOneWidget);
      // Papan skor hero hanya untuk member.
      expect(find.bySemanticsLabel(RegExp('belum dijawab\$')), findsNothing);
      expect(find.text('Jadwalmu'), findsNothing);
      expect(find.text('PB tersimpan'), findsNothing);

      final pb = (await c.read(pbListProvider.future)).first;
      c.read(savedProvider.notifier).toggle(pb.id);
      await tester.pumpAndSettle();
      expect(find.text('Langkah memulai (1/3)'), findsOneWidget);
      expect(find.text('PB tersimpan'), findsOneWidget);

      await tapVisible(tester, find.widgetWithText(FilledButton, 'Cari PB'));
      expect(location(c), '/cari');
    });
  });

  group('beralih ke mode pengurus', () {
    Future<void> tapPengurus(WidgetTester tester, ProviderContainer c) async {
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(RegExp('^Ganti mode')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(MenuItemButton),
          matching: find.text('Pengurus PB'),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('belum punya PB: tanpa tombol mode, daftar lewat kartu', (
      tester,
    ) async {
      await start(tester).then((c) => c.read(routerProvider).go('/akun'));
      await tester.pumpAndSettle();
      // Hanya peran pemain, jadi tidak ada yang bisa diganti.
      expect(find.bySemanticsLabel(RegExp('^Ganti mode')), findsNothing);
      await tester.ensureVisible(find.text('Punya PB sendiri?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Punya PB sendiri?'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Langkah 1 dari 3'), findsOneWidget);
    });

    testWidgets('sudah punya PB: langsung ke Kelola PB tanpa pop up', (
      tester,
    ) async {
      final c = await start(tester);
      c
          .read(manageProvider.notifier)
          .registerPb((await const SeedPbRepository().fetchAll()).first);
      await tapPengurus(tester, c);
      expect(find.text('Belum punya PB'), findsNothing);
      expect(location(c), '/kelola/beranda');
    });

    testWidgets('kartu daftar di layar kecil dan teks besar', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Punya toko perlengkapan?'));
      await tester.pumpAndSettle();
      expect(find.text('Punya PB sendiri?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('kapsul tab bar bergeser ke tab yang ditekan', (tester) async {
    await start(tester);
    double x() => tester
        .widget<AnimatedAlign>(
          find.descendant(
            of: find.byType(YbTabBar),
            matching: find.byType(AnimatedAlign),
          ),
        )
        .alignment
        .resolve(TextDirection.ltr)
        .x;
    expect(x(), -1);
    await tester.tap(
      find.descendant(
        of: find.byType(YbTabBar),
        matching: find.text('Perlengkapan'),
      ),
    );
    await tester.pumpAndSettle();
    expect(x(), closeTo(1 / 3, 0.001));
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Perlengkapan: produk sudah terlihat tanpa menggulir', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).go('/perlengkapan');
    await tester.pumpAndSettle();
    final top = tester.getTopLeft(find.byType(ProductCard).first).dy;
    expect(top, lessThan(844 / 2));
    // Kategori berupa chip satu baris, bukan ubin besar.
    expect(find.text('Semua'), findsOneWidget);
    expect(find.text('Dari toko partner di Surabaya'), findsNothing);
  });

  testWidgets('bilah judul ringkas muncul setelah judul besar tergulir', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).go('/perlengkapan');
    await tester.pumpAndSettle();
    // Judul bilah ringkas berupa RichText, jadi perlu findRichText.
    Finder bar() => find.descendant(
      of: find.byType(YbCollapsingTitle),
      matching: find.text('Perlengkapan', findRichText: true),
    );
    // Hanya judul besar.
    expect(bar(), findsOneWidget);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    // Judul besar dan judul di bilah ringkas.
    expect(bar(), findsNWidgets(2));
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(bar(), findsOneWidget);
  });

  for (final member in [true, false]) {
    testWidgets('layar kecil dan teks besar tidak meluber '
        '(${member ? 'member dan pengurus' : 'tanpa PB'})', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, member: member, size: const Size(320, 640));
      if (member) {
        c
            .read(manageProvider.notifier)
            .registerPb((await const SeedPbRepository().fetchAll()).first);
        await tester.pumpAndSettle();
      }
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -2000),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
