import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/gear/pages/gear_feed_page.dart';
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

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    bool member = true,
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nowProvider.overrideWithValue(() => _now),
          if (!member)
            membershipRepositoryProvider.overrideWithValue(_NoMemberships()),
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
    testWidgets('jadwal, kalender mini, PB-ku, dan iuran; tanpa salinan '
        'Cari PB', (tester) async {
      final c = await start(tester);
      expect(find.text('Halo, Bryan'), findsOneWidget);
      expect(find.text('Jadwalmu'), findsOneWidget);
      expect(find.text('PB-ku'), findsWidgets);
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
      expect(
        find.text('Tidak ada sesi di hari ${dayNames[free.weekday]}.'),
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

      // Tiket jadi sorotan di atas; deretan hari ringkas di bawahnya.
      final dayCell = find.bySemanticsLabel(
        RegExp('${busy.day}, $count sesi\$'),
      );
      expect(
        tester.getTopLeft(find.byType(SessionTicket).first).dy,
        lessThan(tester.getTopLeft(dayCell).dy),
      );
      expect(tester.getSize(dayCell).height, lessThan(72));
    });

    testWidgets('pintasan PB-ku membuka halaman PB itu', (tester) async {
      final c = await start(tester);
      final pbId = c.read(membershipProvider).first.pbId;
      final pb = (await c.read(pbListProvider.future))
          .firstWhere((p) => p.id == pbId);
      final row = find.textContaining('Berikutnya');
      await tapVisible(tester, row.first);
      // Halaman PB-ku ditumpuk di atas Beranda.
      expect(find.text('Jadwalmu'), findsNothing);
      expect(find.text(pb.name), findsWidgets);
      expect(find.byTooltip('Kembali'), findsOneWidget);
    });

    testWidgets('pengurus melihat Kas PB-mu dan bisa membuka Iuran', (
      tester,
    ) async {
      final c = await start(tester);
      final pb = (await const SeedPbRepository().fetchAll()).first;
      c.read(manageProvider.notifier).registerPb(pb);
      await tester.pumpAndSettle();
      expect(find.text('Kas PB-mu'), findsOneWidget);
      await tapVisible(tester, find.text('Kas PB-mu'));
      await tapVisible(tester, find.text(pb.name).last);
      expect(location(c), '/kelola/iuran');
    });
  });

  group('Beranda tanpa PB', () {
    testWidgets('langkah memulai, PB tersimpan, dan satu tombol Cari PB', (
      tester,
    ) async {
      final c = await start(tester, member: false);
      expect(find.text('Langkah memulai (0/3)'), findsOneWidget);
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

    testWidgets('belum punya PB: Batal tetap di Akun', (tester) async {
      final c = await start(tester);
      await tapPengurus(tester, c);
      expect(find.text('Belum punya PB'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.text('Belum punya PB'), findsNothing);
      expect(find.textContaining('Langkah 1 dari 3'), findsNothing);
      expect(location(c), '/akun');
    });

    testWidgets('belum punya PB: Daftarkan PB membuka formulir', (
      tester,
    ) async {
      final c = await start(tester);
      await tapPengurus(tester, c);
      await tester.tap(find.text('Daftarkan').last);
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

    testWidgets('pop up di layar kecil dan teks besar', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      await tapPengurus(tester, c);
      expect(find.text('Belum punya PB'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  test('semua platform memakai transisi halaman iOS', () {
    final builders = buildYbTheme().pageTransitionsTheme.builders;
    for (final p in TargetPlatform.values) {
      expect(builders[p], isA<CupertinoPageTransitionsBuilder>());
    }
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
  });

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
