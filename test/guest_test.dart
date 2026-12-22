import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/auth/intro_page.dart';
import 'package:yukbadmin/features/auth/state/auth_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

void main() {
  test('mode tamu berakhir begitu ada akun yang masuk', () {
    final c = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(MemoryLocalStore())],
    );
    addTearDown(c.dispose);
    expect(c.read(guestProvider), isFalse);
    c.read(guestProvider.notifier).enter();
    expect(c.read(guestProvider), isTrue);
    c.read(sessionProvider.notifier).signInDemo();
    expect(c.read(guestProvider), isFalse);
  });

  Future<ProviderContainer> openLogin(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mapTilesEnabledProvider.overrideWithValue(false)],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(introSeenProvider.notifier).markSeen();
    c.read(routerProvider).go('/masuk');
    await tester.pumpAndSettle();
    return c;
  }

  Future<ProviderContainer> asGuest(WidgetTester tester) async {
    final c = await openLogin(tester);
    await tester.tap(find.text('Masuk tanpa akun'));
    await tester.pumpAndSettle();
    return c;
  }

  String where(ProviderContainer c) =>
      c.read(routerProvider).state.matchedLocation;

  group('masuk sebagai tamu', () {
    testWidgets(
      'tombol Masuk tanpa akun ada di layar Masuk dan membuka Beranda',
      (tester) async {
        final c = await openLogin(tester);
        expect(find.text('Masuk dengan email'), findsOneWidget);
        expect(find.text('Masuk tanpa akun'), findsOneWidget);
        await tester.tap(find.text('Masuk tanpa akun'));
        await tester.pumpAndSettle();
        expect(where(c), '/beranda');
        expect(c.read(sessionProvider), isNull);
        expect(find.text('Jelajahi YukBadmin'), findsOneWidget);
        expect(find.text('Masuk untuk bergabung'), findsOneWidget);
      },
    );

    testWidgets('tombol masuk dekat tengah layar, syarat di paling bawah', (
      tester,
    ) async {
      await openLogin(tester);
      final email = tester.getRect(find.text('Masuk dengan email'));
      final google = tester.getRect(find.text('Masuk dengan Google'));
      expect(email.center.dy, lessThan(844 * 0.68));
      expect(google.top, greaterThan(email.bottom));
      // Jumlah PB tidak ditampilkan: daerah pengguna belum diketahui.
      expect(find.textContaining('PB aktif'), findsNothing);
      // Pilihan tanpa akun ada di bawah tombol Google.
      final guest = tester.getRect(find.text('Masuk tanpa akun'));
      expect(guest.top, greaterThan(google.bottom));
      // Rapat ke tombol Google, sementara catatan syarat ada di bawah layar.
      expect(guest.top - google.bottom, lessThan(30));
      final terms = tester.getRect(find.textContaining('Syarat dan Ketentuan'));
      expect(terms.bottom, greaterThan(844 - 40));
    });

    testWidgets('tamu bisa membuka Cari PB dan detail PB', (tester) async {
      final c = await asGuest(tester);
      await tester.tap(cariPbTab);
      await tester.pumpAndSettle();
      expect(where(c), '/cari');
      c.read(routerProvider).push('/pb/pb-smash-surabaya');
      await tester.pumpAndSettle();
      expect(where(c), '/pb/pb-smash-surabaya');
    });

    testWidgets('rute yang butuh akun mengarah ke layar Masuk', (tester) async {
      final c = await asGuest(tester);
      for (final path in [
        '/pb-ku',
        '/riwayat',
        '/notifikasi',
        '/tersimpan',
        '/daftar-pb',
        '/daftar-toko',
        '/kelola/beranda',
        '/toko-saya/produk',
        '/lombaku',
        '/info-lomba/promosi',
        '/admin/konten',
      ]) {
        c.read(routerProvider).go(path);
        await tester.pumpAndSettle();
        expect(where(c), '/masuk', reason: path);
      }
    });

    testWidgets('menyimpan PB meminta masuk dulu', (tester) async {
      final c = await asGuest(tester);
      c.read(routerProvider).push('/pb/pb-smash-surabaya');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Simpan PB'));
      await tester.pumpAndSettle();
      expect(find.text('Masuk untuk menyimpan PB'), findsOneWidget);
      expect(c.read(savedProvider), isEmpty);
      await tester.tap(find.text('Nanti saja'));
      await tester.pumpAndSettle();
      expect(find.text('Masuk untuk menyimpan PB'), findsNothing);
      expect(where(c), '/pb/pb-smash-surabaya');
    });

    testWidgets('lembar masuk dulu membuka layar Masuk', (tester) async {
      final c = await asGuest(tester);
      c.read(routerProvider).push('/pb/pb-smash-surabaya');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Simpan PB'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Masuk atau buat akun'));
      await tester.pumpAndSettle();
      expect(where(c), '/masuk');
      expect(find.text('Masuk dengan email'), findsOneWidget);
    });

    testWidgets('tab Akun tamu hanya memuat ajakan masuk, bantuan, tur', (
      tester,
    ) async {
      await asGuest(tester);
      await tester.tap(find.text('Akun').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Kamu sedang memakai YukBadmin sebagai tamu.'),
        findsOneWidget,
      );
      expect(find.text('Masuk atau buat akun'), findsOneWidget);
      expect(find.text('Bantuan'), findsOneWidget);
      expect(find.text('Aktivitas saya'), findsNothing);
      expect(find.text('Punya PB sendiri?'), findsNothing);
    });

    testWidgets('masuk dari mode tamu membawa ke Beranda pemain', (
      tester,
    ) async {
      final c = await asGuest(tester);
      c.read(routerProvider).push('/masuk');
      await tester.pumpAndSettle();
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      expect(where(c), '/beranda');
      expect(c.read(guestProvider), isFalse);
      expect(find.text('Jelajahi YukBadmin'), findsNothing);
    });

    testWidgets('keluar dari akun kembali ke layar Masuk, bukan mode tamu', (
      tester,
    ) async {
      final c = await asGuest(tester);
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      c.read(sessionProvider.notifier).signOut();
      await tester.pumpAndSettle();
      expect(where(c), '/masuk');
      expect(c.read(guestProvider), isFalse);
    });

    testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
      final c = await openLogin(
        tester,
        size: const Size(320, 640),
        textScale: 1.3,
      );
      expect(tester.takeException(), isNull);
      // Di layar kecil pilihan ini bisa berada di bawah lipatan.
      await tester.ensureVisible(find.text('Masuk tanpa akun'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Masuk tanpa akun'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Akun').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(where(c), '/akun');
    });
  });
}
