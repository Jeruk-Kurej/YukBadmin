import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/auth/intro_page.dart';
import 'package:yukbadmin/features/auth/state/auth_providers.dart';
import 'package:yukbadmin/features/gear/pages/gear_feed_page.dart';
import 'package:yukbadmin/features/gear/pages/product_detail_page.dart';
import 'package:yukbadmin/features/pb/pages/detail_page.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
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

    testWidgets('tombol masuk dekat tengah layar, syarat di bawahnya', (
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
      // Rapat ke tombol Google, sementara catatan syarat agak terpisah.
      expect(guest.top - google.bottom, lessThan(36));
      final terms = tester.getRect(find.textContaining('Syarat dan Ketentuan'));
      expect(terms.top - guest.bottom, greaterThan(guest.top - google.bottom));
      expect(terms.bottom, lessThan(844 - 24));
    });

    testWidgets('tamu melihat daftar PB, tapi menekan PB meminta masuk', (
      tester,
    ) async {
      final c = await asGuest(tester);
      await tester.tap(cariPbTab);
      await tester.pumpAndSettle();
      expect(where(c), '/cari');
      expect(find.byType(PbPhotoCard), findsWidgets);

      await tester.tap(find.byType(PbPhotoCard).first);
      await tester.pumpAndSettle();
      expect(find.text('Masuk untuk melihat detail PB'), findsOneWidget);
      expect(find.byType(PbDetailPage), findsNothing);
      expect(where(c), '/cari');

      await tester.tap(find.text('Nanti saja'));
      await tester.pumpAndSettle();
      expect(find.text('Masuk untuk melihat detail PB'), findsNothing);
      expect(where(c), '/cari');
    });

    testWidgets('kartu PB di peta juga meminta masuk', (tester) async {
      final c = await asGuest(tester);
      c.read(routerProvider).go('/cari/peta');
      await tester.pumpAndSettle();
      final pb = c.read(pbListProvider).value!.first;
      final pin = find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            (w.properties.label ?? '').startsWith(pb.name) &&
            w.properties.button == true,
      );
      await tester.tap(pin.first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PbRowCard));
      await tester.pumpAndSettle();
      expect(find.text('Masuk untuk melihat detail PB'), findsOneWidget);
      expect(find.byType(PbDetailPage), findsNothing);
    });

    testWidgets(
      'tamu melihat perlengkapan, tapi menekan produk meminta masuk',
      (tester) async {
        final c = await asGuest(tester);
        c.read(routerProvider).go('/perlengkapan');
        await tester.pumpAndSettle();
        expect(find.byType(ProductCard), findsWidgets);
        await tester.tap(find.byType(ProductCard).first);
        await tester.pumpAndSettle();
        expect(find.text('Masuk untuk melihat detail produk'), findsOneWidget);
        expect(find.byType(ProductDetailPage), findsNothing);
        await tester.tap(find.text('Nanti saja'));
        await tester.pumpAndSettle();
        expect(where(c), '/perlengkapan');

        // Setelah masuk, produk yang tadi ditekan langsung terbuka.
        await tester.tap(find.byType(ProductCard).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Masuk dengan email'));
        await tester.pumpAndSettle();
        c.read(sessionProvider.notifier).signInDemo();
        await tester.pumpAndSettle();
        expect(find.byType(ProductDetailPage), findsOneWidget);
      },
    );

    testWidgets('setelah masuk, detail PB bisa dibuka seperti biasa', (
      tester,
    ) async {
      final c = await asGuest(tester);
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/cari');
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PbPhotoCard).first);
      await tester.pumpAndSettle();
      expect(find.byType(PbDetailPage), findsOneWidget);
    });

    testWidgets('rute yang butuh akun mengarah ke layar Masuk', (tester) async {
      final c = await asGuest(tester);
      for (final path in [
        '/pb/pb-smash-surabaya',
        '/produk/p-falcon-80',
        '/toko/t-gesit',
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

    testWidgets('bintang PB: tamu masuk dulu, lalu PB-nya langsung tersimpan', (
      tester,
    ) async {
      final c = await asGuest(tester);
      // Halaman PB belum bisa dibuka tamu, jadi bintangnya dipasang di layar
      // yang terbuka.
      final pb = c.read(pbListProvider).value!.first;
      final overlay = Overlay.of(tester.element(find.byType(Scaffold).first));
      final entry = OverlayEntry(
        builder: (_) => Align(
          alignment: Alignment.topLeft,
          child: Material(child: SaveStar(pb: pb)),
        ),
      );
      overlay.insert(entry);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SaveStar));
      await tester.pumpAndSettle();
      expect(find.text('Simpan ${pb.name}?'), findsOneWidget);
      expect(find.text('Masuk dulu, nanti langsung tersimpan.'), findsOne);
      await tester.tap(find.text('Masuk dengan email'));
      await tester.pumpAndSettle();
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      expect(c.read(savedProvider), {pb.id});
      expect(where(c), '/pb/${pb.id}');
      entry.remove();
      await tester.pumpAndSettle();
    });

    testWidgets('lembar masuk dulu membuka layar email', (tester) async {
      final c = await asGuest(tester);
      await tester.tap(cariPbTab);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PbPhotoCard).first);
      await tester.pumpAndSettle();
      expect(find.text('Masuk dengan Google'), findsOneWidget);
      await tester.tap(find.text('Masuk dengan email'));
      await tester.pumpAndSettle();
      expect(where(c), '/masuk/email');
      expect(find.text('Belum punya akun?'), findsOneWidget);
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
