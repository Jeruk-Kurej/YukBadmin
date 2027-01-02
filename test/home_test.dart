import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/gear/pages/gear_feed_page.dart';
import 'package:yukbadmin/features/home/empty_day_card.dart';
import 'package:yukbadmin/features/club/data/club_repository.dart';
import 'package:yukbadmin/features/club/pages/session_ticket.dart'
    show upcomingTicketsProvider;
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart'
    show formatFullDate, formatLongDate;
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
    testWidgets('sesi berikutnya, iuran, kalender, lalu PB-ku', (tester) async {
      final c = await start(tester);
      final tickets = c.read(upcomingTicketsProvider);
      final next = tickets.first;
      // Sesi terdekat tampil besar: jam, tanggal lengkap, dan tempatnya.
      expect(find.text(next.event.timeRange.split('–').first), findsOneWidget);
      expect(find.text(formatFullDate(next.event.start)), findsOneWidget);
      expect(find.text('${next.pb.name}, ${next.event.venue}'), findsOneWidget);
      expect(find.textContaining('main, Bryan!'), findsOneWidget);
      // Beranda tidak meniru Cari PB, dan kas hanya untuk pengurus.
      expect(find.text('PB di dekatmu'), findsNothing);
      expect(find.text('Cari PB lain'), findsNothing);
      expect(find.text('Kas PB-mu'), findsNothing);

      // Bawaannya sesi sesudah yang besar di atas.
      final week = tickets[1].event;
      final line = '${formatLongDate(week.start)}, ${week.timeRange}';
      expect(find.text(line), findsOneWidget);

      // Urutannya: iuran, kalender, PB-ku.
      double top(Finder f) => tester.getTopLeft(f).dy;
      final today = find.bySemanticsLabel(RegExp('^Hari ini ${_now.day}, '));
      final mine = find.text('Semua jadwal dan iuranku');
      expect(top(find.text('Bayar')), lessThan(top(today)));
      expect(top(today), lessThan(top(mine)));
    });

    testWidgets('mengetuk hari menampilkan sesi hari itu saja', (tester) async {
      final c = await start(tester);
      final tickets = c.read(upcomingTicketsProvider);
      final today = DateTime(_now.year, _now.month, _now.day);
      final free = [
        for (var i = 0; i < 7; i++)
          DateTime(today.year, today.month, today.day + i),
      ].where((d) => !tickets.any((t) => _sameDay(t.event.start, d))).first;
      final label = _sameDay(free, today)
          ? 'Hari ini ${free.day}, tidak ada sesi'
          : '${dayNames[free.weekday]} ${free.day}, tidak ada sesi';
      await tapVisible(tester, find.bySemanticsLabel(label));
      expect(find.byType(EmptyDayCard), findsOneWidget);
      expect(
        find.text('${dayNames[free.weekday]} masih kosong'),
        findsOneWidget,
      );

      final busy = tickets.first.event.start;
      final that = [
        for (final t in tickets)
          if (_sameDay(t.event.start, busy)) t.event,
      ];
      final cell = find.bySemanticsLabel(
        RegExp('${busy.day}, ${that.length} sesi\$'),
      );
      await tapVisible(tester, cell);
      expect(find.byType(EmptyDayCard), findsNothing);
      for (final e in that) {
        final line = find.text('${formatLongDate(e.start)}, ${e.timeRange}');
        expect(line, findsOneWidget);
        expect(
          tester.getTopLeft(line).dy,
          greaterThan(tester.getTopLeft(cell).dy),
        );
      }
      // Kalendernya tetap ringkas, tetapi cukup besar untuk ditekan.
      expect(tester.getSize(cell).height, inInclusiveRange(44, 72));
    });

    testWidgets('nama PB yang panjang ditulis utuh', (tester) async {
      const name = 'PB Persatuan Bulu Tangkis Surabaya Timur Raya Sejahtera';
      await start(tester, pbName: name);
      final when = find.textContaining('$name, ');
      expect(when, findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(when).didExceedMaxLines,
        isFalse,
      );
      expect(find.text(name), findsOneWidget);
    });

    testWidgets('baris PB membuka halaman PB-nya', (tester) async {
      final c = await start(tester);
      await tapVisible(tester, find.text('Semua jadwal dan iuranku'));
      expect(c.read(routerProvider).state.uri.path, startsWith('/pb-ku/'));
      expect(find.byTooltip('Kembali'), findsOneWidget);
    });

    testWidgets('pita iuran menjumlah yang belum dibayar dan membuka '
        'tempat membayarnya', (tester) async {
      final c = await start(tester);
      final unpaid = c
          .read(membershipProvider)
          .fold(
            0,
            (s, m) => s + m.unpaidDues().fold(0, (t, d) => t + d.$2.remaining),
          );
      expect(unpaid, greaterThan(0));
      expect(find.text(formatRupiah(unpaid)), findsOneWidget);
      await tapVisible(tester, find.text('Bayar'));
      expect(c.read(routerProvider).state.uri.path, startsWith('/pb-ku/'));
    });

    testWidgets('pita iuran tidak tampil kalau semuanya lunas', (tester) async {
      await start(tester, memberships: _PaidMemberships());
      expect(find.text('Semua jadwal dan iuranku'), findsOneWidget);
      expect(find.text('Bayar'), findsNothing);
      expect(find.textContaining('lunas'), findsNothing);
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
      expect(find.text('Mode Pengurus · Pemilik'), findsOneWidget);
    });
  });

  group('jadwal kosong mengarahkan ke Cari PB', () {
    /// Hari pertama dalam seminggu ini yang tidak ada sesinya.
    DateTime freeDay(ProviderContainer c) {
      final tickets = c.read(upcomingTicketsProvider);
      return [
        for (var i = 0; i < 7; i++)
          DateTime(_now.year, _now.month, _now.day + i),
      ].firstWhere((d) => !tickets.any((t) => _sameDay(t.event.start, d)));
    }

    Future<void> pick(WidgetTester tester, DateTime day) => tapVisible(
      tester,
      find.bySemanticsLabel(RegExp(' ${day.day}, tidak ada sesi\$')),
    );

    testWidgets('tombol di hero hanya muncul kalau belum ada sesi', (
      tester,
    ) async {
      await start(tester);
      expect(find.text('Cari PB lain'), findsNothing);
    });

    testWidgets('tombol di hero membuka Cari PB', (tester) async {
      final c = await start(tester, noSessions: true);
      expect(find.text('Minggu ini\nbelum ada main'), findsOneWidget);
      await tapVisible(tester, find.text('Cari PB lain'));
      expect(location(c), '/cari');
      expect(c.read(filterProvider).weekday, isNull);
    });

    testWidgets('kartu hari kosong membuka Cari PB tersaring ke hari itu, '
        'dan chip hari bisa dihapus', (tester) async {
      final c = await start(tester);
      final free = freeDay(c);
      final day = dayNames[free.weekday]!;
      c
          .read(filterProvider.notifier)
          .set(const PbFilter(query: 'zzz', weekendOnly: true));
      await pick(tester, free);
      await tapVisible(tester, find.text('$day masih kosong'));

      expect(location(c), '/cari');
      final filter = c.read(filterProvider);
      expect(filter.weekday, free.weekday);
      // Saringan lama dibuang supaya hasilnya tidak kosong tanpa sebab.
      expect(filter.query, isEmpty);
      expect(filter.weekendOnly, isFalse);
      final results = c.read(filteredPbProvider).value!;
      expect(
        results.every(
          (pb) => pb.sessions.any((s) => s.weekday == free.weekday),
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
      final c = await start(tester, size: const Size(320, 640));
      final free = freeDay(c);
      await pick(tester, free);
      await tapVisible(
        tester,
        find.text('${dayNames[free.weekday]} masih kosong'),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Beranda tanpa PB', () {
    testWidgets('langkah memulai, PB tersimpan, dan satu tombol Cari PB', (
      tester,
    ) async {
      final c = await start(tester, member: false);
      expect(find.text('0 dari 3 selesai'), findsOneWidget);
      // Papan skor hero hanya untuk member.
      expect(find.bySemanticsLabel(RegExp('belum dijawab\$')), findsNothing);
      expect(find.text('Jadwalmu'), findsNothing);
      expect(find.text('PB tersimpan'), findsNothing);

      final pb = (await c.read(pbListProvider.future)).first;
      c.read(savedProvider.notifier).toggle(pb.id);
      await tester.pumpAndSettle();
      expect(find.text('1 dari 3 selesai'), findsOneWidget);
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

    testWidgets('sudah punya PB: langsung pindah tanpa pop up', (tester) async {
      final c = await start(tester);
      c
          .read(manageProvider.notifier)
          .registerPb((await const SeedPbRepository().fetchAll()).first);
      await tapPengurus(tester, c);
      expect(find.text('Belum punya PB'), findsNothing);
      expect(location(c), '/kelola/akun');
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
    // Foto besarnya mulai di atas bilah tab, di bawah ajakan memilih raket.
    final top = tester.getTopLeft(find.byType(ProductCard).first).dy;
    final bar = tester.getTopLeft(find.byType(YbTabBar)).dy;
    expect(bar - top, greaterThan(180));
    // Kategori berfoto, satu baris yang digeser.
    expect(find.text('Sepatu'), findsNWidgets(2));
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
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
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
