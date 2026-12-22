import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/discard_guard.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/auth/intro_page.dart';
import 'package:yukbadmin/features/auth/state/auth_providers.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

class _Putus implements PbRepository {
  @override
  Future<List<Pb>> fetchAll() async => throw Exception('tidak ada koneksi');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Kasus yang ditemukan saat perubahan dua gaya platform ditinjau ulang.
void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    PbRepository? pb,
    bool signIn = true,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        // Percobaan ulang otomatis sengaja dibiarkan seperti di HP.
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          if (pb != null) pbRepositoryProvider.overrideWithValue(pb),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    if (signIn) c.read(sessionProvider.notifier).signInDemo();
    await tester.pump(const Duration(seconds: 1));
    return c;
  }

  String where(ProviderContainer c) =>
      c.read(routerProvider).state.matchedLocation;

  testWidgets('kembali saat sedang menyimpan tidak menyisakan formulir', (
    tester,
  ) async {
    final saved = Completer<void>();
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: nav, home: const Text('Awal')),
    );
    unawaited(
      nav.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const DiscardGuard(
            dirty: true,
            busy: true,
            child: Scaffold(body: Text('Formulir')),
          ),
        ),
      ),
    );
    unawaited(saved.future.then((_) => nav.currentState!.pop()));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Buang perubahan?'), findsNothing);
    expect(find.text('Formulir'), findsOneWidget);
    saved.complete();
    await tester.pumpAndSettle();
    expect(find.text('Awal'), findsOneWidget);
  });

  testWidgets('PB gagal dimuat langsung diberi tahu', (tester) async {
    final c = await start(tester, pb: _Putus());
    for (final (route, title) in [
      ('/pb/pb-smash', 'PB gagal dimuat'),
      ('/cari', 'Daftar PB gagal dimuat'),
      ('/pb-ku', 'PB-ku gagal dimuat'),
      ('/tersimpan', 'Daftar PB gagal dimuat'),
    ]) {
      c.read(routerProvider).go(route);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(title), findsOneWidget, reason: route);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('Beranda tidak menyebut belum punya PB selama belum tahu', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(membershipProvider.notifier).state = const [];
    for (final load in [MembershipLoad.loading, MembershipLoad.failed]) {
      c.read(membershipLoadProvider.notifier).set(load);
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.textContaining('pertamamu', findRichText: true),
        findsNothing,
      );
      expect(find.text('Langkah memulai'), findsNothing);
    }
    expect(find.text('Coba lagi'), findsOneWidget);
    c.read(membershipLoadProvider.notifier).set(MembershipLoad.ready);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('pertamamu', findRichText: true),
      findsOneWidget,
    );
  });

  group('tamu yang masuk dari kartu PB', () {
    Future<ProviderContainer> tapPb(WidgetTester tester) async {
      final c = await start(tester, signIn: false);
      c.read(introSeenProvider.notifier).markSeen();
      c.read(guestProvider.notifier).enter();
      c.read(routerProvider).go('/cari');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PbPhotoCard).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Masuk atau buat akun'));
      await tester.pumpAndSettle();
      expect(where(c), '/masuk');
      return c;
    }

    testWidgets('langsung sampai di PB itu', (tester) async {
      final c = await tapPb(tester);
      await tester.tap(find.text('Masuk dengan email'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).first,
        'bryan@contoh.id',
      );
      await tester.enterText(find.byType(TextFormField).last, 'yukbadmin123');
      await tester.tap(find.widgetWithText(FilledButton, 'Masuk'));
      await tester.pumpAndSettle();
      if (where(c) == '/preferensi') {
        await tester.tap(find.text('Lewati'));
        await tester.pumpAndSettle();
      }
      expect(where(c), startsWith('/pb/'));
      // Kembali dari PB sampai di Beranda, bukan keluar app.
      await tester.tap(find.byType(YbBackButton).hitTestable().first);
      await tester.pumpAndSettle();
      expect(where(c), '/beranda');
    });

    testWidgets('batal masuk: tujuan lama dilupakan', (tester) async {
      final c = await tapPb(tester);
      c.read(routerProvider).go('/beranda');
      await tester.pumpAndSettle();
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      expect(where(c), '/beranda');
    });
  });
}
