import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/court_art.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart' show Level;
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

/// Menjalankan alur pemain dari masuk sampai sheet hubungi pengurus pada
/// ukuran layar ponsel, untuk menangkap galat tata letak dan navigasi.
void main() {
  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    await tester.pumpAndSettle();
  }

  Future<void> signIn(WidgetTester tester) async {
    await signInWithEmail(tester);
  }

  testWidgets('belum masuk diarahkan ke layar Masuk', (tester) async {
    await pumpApp(tester);
    // Nama app di gambar pembuka dibacakan pembaca layar.
    expect(find.bySemanticsLabel('YukBadmin'), findsOneWidget);
    expect(find.text('Masuk dengan Google'), findsOneWidget);
  });

  testWidgets(
    'daftar dengan email menolak isian salah, lalu akun belum terverifikasi',
    (tester) async {
      await pumpApp(tester);
      await tester.tap(find.text('Masuk dengan email'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Daftar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Buat akun').last);
      await tester.pumpAndSettle();
      expect(find.text('Isi namamu, minimal 2 huruf.'), findsOneWidget);
      expect(
        find.text('Isi email yang benar, misalnya nama@email.com.'),
        findsOneWidget,
      );
      expect(find.text('Kata sandi minimal 8 karakter.'), findsOneWidget);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Sinta Dewi');
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(1), 'sinta@contoh.id');
      await tester.pumpAndSettle();
      await tester.enterText(fields.at(2), 'rahasia123');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buat akun').last);
      await tester.pumpAndSettle();

      expect(find.text('Atur preferensi main'), findsOneWidget);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      final user = c.read(sessionProvider)!;
      expect(user.name, 'Sinta Dewi');
      expect(user.emailVerified, isFalse);
    },
  );

  testWidgets('masuk, isi preferensi, lalu sampai beranda', (tester) async {
    await pumpApp(tester);
    await signIn(tester);

    expect(find.text('Atur preferensi main'), findsOneWidget);
    // Tidak ada "Belum tahu": yang belum tahu levelnya masuk Baru mulai (F).
    expect(find.text('Belum tahu'), findsNothing);
    // Pilihan level per huruf membuat halaman lebih panjang: gulir dulu.
    await tester.scrollUntilVisible(
      find.text('Sab'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sab'));
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();

    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    expect(c.read(preferencesProvider).weekdays, contains(DateTime.saturday));
    expect(c.read(preferencesProvider).level, Level.f);

    expect(find.textContaining('main, Bryan!'), findsOneWidget);
  });

  testWidgets(
    'level dipilih di satu batang F sampai S, lengkap dengan artinya',
    (tester) async {
      await pumpApp(tester);
      await signIn(tester);

      // Kedua ujung batangnya dijelaskan; bawaan F dengan artinya.
      for (final end in ['Baru mulai', 'Atlet klub']) {
        expect(find.text(end), findsOneWidget);
      }
      expect(find.text('Level F'), findsOneWidget);
      expect(
        find.text('Masih belajar pegang raket dan servis.'),
        findsOneWidget,
      );

      await tester.tap(find.text('C'));
      await tester.pumpAndSettle();
      expect(find.text('Level C'), findsOneWidget);
      expect(find.text('Smash dan drop sudah cukup terarah.'), findsOneWidget);
      await tester.ensureVisible(find.text('Lanjut'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();

      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      expect(c.read(preferencesProvider).level, Level.c);
    },
  );

  testWidgets('cari, filter, buka detail, simpan, dan hubungi pengurus', (
    tester,
  ) async {
    await pumpApp(tester);
    await signIn(tester);
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();

    await tester.tap(cariPbTab);
    await tester.pumpAndSettle();
    expect(find.textContaining('PB terdaftar'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'rungkut');
    await tester.pumpAndSettle();
    expect(find.text('PB Kok Kuning'), findsOneWidget);
    expect(find.text('PB Rajawali'), findsNothing);

    await tester.enterText(find.byType(TextField), 'tidak ada pb ini');
    await tester.pumpAndSettle();
    expect(find.text('Belum ada PB yang cocok'), findsOneWidget);
    await tester.tap(find.text('Hapus semua filter'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Filter'));
    await tester.pumpAndSettle();
    expect(find.text('Filter PB'), findsOneWidget);
    // Kotak level juga ada di halaman Cari; yang di sheet ada di atas.
    await tester.tap(find.text('S').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tampilkan 1 PB'));
    await tester.pumpAndSettle();
    expect(find.text('1 PB cocok'), findsOneWidget);
    expect(find.text('PB Garuda Muda'), findsOneWidget);

    await tester.tap(find.text('PB Garuda Muda'));
    await tester.pumpAndSettle();
    expect(find.textContaining('slot penuh'), findsOneWidget);

    await tester.tap(find.byTooltip('Simpan PB'));
    await tester.pump();
    expect(find.text('PB Garuda Muda disimpan'), findsOneWidget);

    // Slotnya penuh: tombolnya jujur soal itu, dan pemula diarahkan bertanya
    // dulu lewat WhatsApp.
    expect(
      find.text(
        'Slot penuh, 28 dari 28 terisi. Permintaanmu tetap sampai ke pengurus.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Minta gabung'));
    await tester.pumpAndSettle();
    expect(find.text('Minta gabung PB Garuda Muda'), findsOneWidget);
    expect(find.textContaining('bisa masuk daftar tunggu'), findsWidgets);
    await tester.ensureVisible(find.text('Tanya pengurus dulu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tanya pengurus dulu'));
    await tester.pumpAndSettle();
    expect(find.text('Buka WhatsApp'), findsOneWidget);
    expect(find.textContaining('Halo Pak Bambang, saya Bryan'), findsOneWidget);
  });

  testWidgets('PB yang sudah dihubungi muncul di PB tersimpan', (tester) async {
    await pumpApp(tester);
    await signIn(tester);
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(routerProvider).push('/tersimpan');
    await tester.pumpAndSettle();
    expect(find.text('Status gabung'), findsNothing);
    expect(find.text('Simpan PB yang kamu suka'), findsOneWidget);

    c
        .read(contactedProvider.notifier)
        .mark('pb-smash-surabaya', DateTime(2026, 11, 16, 9));
    await tester.pumpAndSettle();
    expect(find.text('Status gabung'), findsOneWidget);
    expect(find.text('Lewat WhatsApp · Sen, 16 Nov'), findsOneWidget);
  });

  testWidgets(
    'detail PB menampilkan level, sisa tempat, dan satu tombol utama',
    (tester) async {
      await pumpApp(tester);
      await signIn(tester);
      await tester.tap(find.text('Lewati'));
      await tester.pumpAndSettle();
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(routerProvider).push('/pb/pb-smash-surabaya');
      await tester.pumpAndSettle();

      // Hero adalah bagian pertama isi yang bisa digulir. Nama PB di bilah
      // judul baru dibangun setelah hero tergulir.
      final hero = find.byType(SliverToBoxAdapter).first;
      expect(find.text('D sampai B'), findsOneWidget);
      expect(
        find.descendant(of: hero, matching: find.text('PB Smash Surabaya')),
        findsOneWidget,
      );
      // PB contoh tanpa foto memakai ilustrasi lapangan.
      expect(
        find.descendant(of: hero, matching: find.byType(CourtArt)),
        findsOneWidget,
      );
      // Akun contoh sudah member PB ini: bar bawah membuka PB-ku, bukan
      // mengajak gabung lagi.
      expect(find.text('Jadwal dan iuranku'), findsOneWidget);
      expect(find.text('Gabung'), findsNothing);
      expect(find.byTooltip('Simpan PB'), findsOneWidget);
      expect(find.textContaining('sisa 6 tempat'), findsOneWidget);
      expect(find.text('2 kali seminggu'), findsOneWidget);

      // Setelah hero tergulir habis, nama PB tampil di bilah atas.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      final barTitle = find
          .descendant(
            of: find.byType(YbCollapsingTitle),
            matching: find.byType(AnimatedOpacity),
          )
          .last;
      expect(tester.widget<AnimatedOpacity>(barTitle).opacity, 1);
    },
  );

  testWidgets('bilah atas Detail PB baru berganti saat hero habis tergulir', (
    tester,
  ) async {
    // iPhone ber-notch: status bar 59 px.
    tester.view.padding = const FakeViewPadding(top: 59);
    addTearDown(tester.view.resetPadding);
    await pumpApp(tester);
    await signIn(tester);
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(routerProvider).push('/pb/pb-smash-surabaya');
    await tester.pumpAndSettle();

    double titleOpacity() => tester
        .widget<AnimatedOpacity>(
          find
              .descendant(
                of: find.byType(YbCollapsingTitle),
                matching: find.byType(AnimatedOpacity),
              )
              .last,
        )
        .opacity;

    // Bilah judul muncul setelah 272 px (372 - 100); di 250 px belum.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(titleOpacity(), 0);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(titleOpacity(), 1);
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester, size: const Size(320, 640));
    await signIn(tester);
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    await tester.tap(cariPbTab);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('PB Smash Surabaya'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('PB Smash Surabaya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PB Smash Surabaya'));
    await tester.pumpAndSettle();
    expect(find.text('Jadwal dan iuranku'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
