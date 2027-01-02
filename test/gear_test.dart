import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/gear/data/advisor.dart';
import 'package:yukbadmin/features/gear/data/gear_codec.dart';
import 'package:yukbadmin/features/gear/data/gear_models.dart';
import 'package:yukbadmin/features/gear/data/gear_repository.dart';
import 'package:yukbadmin/features/gear/state/gear_providers.dart';
import 'package:yukbadmin/features/shop/data/shop_offer.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

void main() {
  test('jasa tersimpan dan terbaca ulang sebagai layanan', () {
    const jasa = Product(
      id: 'j1',
      shopId: 't1',
      name: 'Pasang senar',
      category: GearCategory.jasa,
      price: 35000,
      inStock: false,
      description: '',
    );
    final back = productFromJson(productToJson(jasa));
    expect(back.category, GearCategory.jasa);
    expect(back.category.isService, isTrue);
    expect(GearCategory.senar.isService, isFalse);
  });

  test('kategori baru tersimpan, tanpa spesifikasi, dan bukan jasa', () {
    expect(GearCategory.values.map((c) => c.label), [
      'Raket',
      'Sepatu',
      'Senar',
      'Grip',
      'Shuttlecock',
      'Pakaian & tas',
      'Lainnya',
      'Jasa',
    ]);
    for (final c in [
      GearCategory.shuttlecock,
      GearCategory.pakaian,
      GearCategory.lainnya,
    ]) {
      final p = Product(
        id: 'x-${c.name}',
        shopId: 't1',
        name: 'Barang',
        category: c,
        price: 10000,
        inStock: true,
        description: '',
      );
      final back = productFromJson(productToJson(p));
      expect(back.category, c);
      expect(c.isService, isFalse);
      expect(c.hasSpec, isFalse);
    }
    expect(GearCategory.raket.hasSpec, isTrue);
    expect(GearCategory.grip.hasSpec, isFalse);
  });

  late List<Product> products;
  const advisor = GearAdvisor();

  setUpAll(() async {
    products = await const SeedGearRepository().fetchProducts();
  });

  group('GearAdvisor raket', () {
    test(
      'pemula yang belum tahu gaya main mendapat raket ringan dan seimbang',
      () {
        final result = advisor.rackets(
          products,
          skill: SkillGroup.pemula,
          style: PlayStyle.belumTahu,
          position: CourtPosition.belumTahu,
        );
        expect(result.first.product.id, 'p-falcon-80');
        expect(result.first.matched, result.first.total);
        expect(
          result.first.total,
          3,
          reason: 'posisi belum tahu tidak dihitung',
        );
      },
    );

    test('pemain mahir yang menyerang diarahkan ke raket berat di kepala', () {
      final result = advisor.rackets(
        products,
        skill: SkillGroup.mahir,
        style: PlayStyle.menyerang,
        position: CourtPosition.belakang,
      );
      final top = result.first.product.racket!;
      expect(top.balance, RacketBalance.headHeavy);
      expect(result.first.total, 4);
    });

    test('setiap kriteria punya alasan yang bisa dibaca', () {
      final result = advisor.rackets(
        products,
        skill: SkillGroup.pemula,
        style: PlayStyle.bertahan,
        position: CourtPosition.depan,
      );
      for (final s in result) {
        expect(s.reasons, hasLength(s.total));
        expect(s.reasons.every((r) => r.text.isNotEmpty), isTrue);
      }
      final titan = result.firstWhere((s) => s.product.id == 'p-titan-pro');
      expect(titan.matched, lessThan(titan.total));
    });

    test('saran senar mengikuti level dan memilih yang stoknya ada', () {
      final pemula = advisor.rackets(
        products,
        skill: SkillGroup.pemula,
        style: PlayStyle.menyerang,
        position: CourtPosition.belumTahu,
      );
      final tip = pemula.first.stringTip!;
      expect(tip.type, StringType.tebal);
      expect(tip.tension, '20–22 lbs');
      expect(tip.product!.inStock, isTrue);

      final mahir = advisor.rackets(
        products,
        skill: SkillGroup.mahir,
        style: PlayStyle.menyerang,
        position: CourtPosition.belumTahu,
      );
      expect(mahir.first.stringTip!.type, StringType.tipis);
    });

    test('yang stoknya ada diutamakan kalau sama cocoknya', () {
      final result = advisor.rackets(
        products,
        skill: SkillGroup.mahir,
        style: PlayStyle.menyerang,
        position: CourtPosition.belumTahu,
      );
      final perfect = result.where((s) => s.matched == s.total).toList();
      final firstOut = perfect.indexWhere((s) => !s.product.inStock);
      final lastIn = perfect.lastIndexWhere((s) => s.product.inStock);
      if (firstOut != -1) expect(lastIn, lessThan(firstOut));
    });
  });

  group('GearAdvisor sepatu', () {
    test('hanya sepatu dengan ukuran yang dipilih', () {
      final size41 = advisor.shoes(products, size: 41);
      expect(size41.map((s) => s.product.id), [
        'p-langkah-lite',
        'p-gesit-court-pro',
      ]);
      expect(
        advisor.shoes(products, size: 44).single.product.id,
        'p-gesit-court-pro',
      );
      expect(advisor.shoes(products, size: 46), isEmpty);
    });
  });

  group('alur perlengkapan di layar', () {
    Future<void> signIn(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            geocodingProvider.overrideWithValue(const FakeGeocoding()),
          ],
          child: const YukBadminApp(),
        ),
      );
      await tester.pumpAndSettle();
      await signInWithEmail(tester);
      await tester.tap(find.text('Lewati'));
      await tester.pumpAndSettle();
    }

    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      // Item di ListView yang belum terlihat belum dibangun, jadi gulir dulu.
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

    testWidgets('feed, saring kategori, detail produk, lalu detail toko', (
      tester,
    ) async {
      await signIn(tester);
      await tester.tap(find.text('Perlengkapan'));
      await tester.pumpAndSettle();
      // Halaman awal meringkas per kelompok: sepatu dulu, lalu raket.
      expect(find.text('Sepatu Langkah Lite'), findsOneWidget);
      expect(find.text('Raket apa yang\ncocok buatmu?'), findsOneWidget);

      // Kategori bisa digeser; yang dipilih menyisakan daftarnya saja.
      await tester.ensureVisible(find.text('Senar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Senar'));
      await tester.pumpAndSettle();
      expect(find.text('Sepatu Langkah Lite'), findsNothing);
      expect(find.text('Raket apa yang\ncocok buatmu?'), findsNothing);
      expect(find.text('Senar Lincah 66'), findsOneWidget);

      // Kepala halaman V5 lebih tinggi, jadi produk digulir dulu ke layar.
      await tester.ensureVisible(find.text('Senar Lincah 66'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Senar Lincah 66'));
      await tester.pumpAndSettle();
      expect(find.text('Senar Lincah 66'), findsOneWidget);
      expect(find.text('Habis'), findsOneWidget);
      expect(find.text('Tanya kapan ada lagi'), findsOneWidget);

      await tapVisible(tester, find.text('Toko Gesit Sport'));
      expect(
        find.bySemanticsLabel(RegExp('Buka di Google Maps')),
        findsOneWidget,
      );
      // Buka atau tutup, jam berikutnya, lalu jam seminggu.
      expect(
        find.textContaining(RegExp('^(Buka sampai|Tutup buka)')),
        findsOneWidget,
      );
      expect(find.text('Sen–Sab 09.00–20.00\nMin tutup'), findsOneWidget);
      // Keterangan tokonya terbaca utuh.
      expect(find.textContaining('tunggu sekitar 30 menit'), findsOneWidget);
      expect(find.textContaining('Jl. Raya Nginden No. 12'), findsOneWidget);
    });

    testWidgets('saran raket menampilkan alasan dan saran senar', (
      tester,
    ) async {
      await signIn(tester);
      await tester.tap(find.text('Perlengkapan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cari tahu'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Bagaimana saran dipilih?'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Bagaimana saran dipilih?'));
      await tester.pumpAndSettle();
      // Penjelasan dibuka di sheet, tidak memenuhi halaman.
      await tester.tap(find.text('Bagaimana saran dipilih?'));
      await tester.pumpAndSettle();
      expect(find.text('Cara kami memilih saran'), findsOneWidget);
      expect(find.text('Titik berat'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Lihat saran'));
      await tester.pumpAndSettle();
      expect(find.text('Paling cocok'), findsOneWidget);
      expect(find.text('Raket Falcon 80'), findsOneWidget);
      // Tiap kriteria punya alasan, dan yang tidak cocok sama sekali tidak
      // ikut ditawarkan.
      expect(find.text('Kenapa cocok buatmu'), findsOneWidget);
      expect(find.text('Ringan, enak untuk yang baru mulai.'), findsOneWidget);
      expect(find.text('Raket Titan Pro'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Senar untuk raketmu'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('tarikan 20–22 lbs'), findsOneWidget);
    });

    testWidgets('saran sepatu wajib pilih ukuran', (tester) async {
      await signIn(tester);
      await tester.tap(find.text('Perlengkapan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cari tahu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sepatu'));
      await tester.pumpAndSettle();
      expect(find.text('Ukuran sepatumu'), findsOneWidget);

      await tester.tap(find.text('Lihat saran'));
      await tester.pumpAndSettle();
      expect(find.text('Pilih ukuran sepatumu dulu.'), findsOneWidget);

      await tapVisible(tester, find.text('46'));
      await tester.tap(find.text('Lihat saran'));
      await tester.pumpAndSettle();
      expect(find.text('Belum ada sepatu ukuran 46'), findsOneWidget);
    });

    testWidgets('daftar toko, tambah produk, lalu muncul di feed pemain', (
      tester,
    ) async {
      await signIn(tester);
      await tester.tap(find.text('Akun'));
      await tester.pumpAndSettle();
      // Toko partner mengajukan kerja sama langsung dari Akun.
      expect(find.text('Toko partner'), findsNothing);
      await tapVisible(tester, find.text('Punya toko perlengkapan?'));
      await tester.pumpAndSettle();

      Finder field(String hint) => find.widgetWithText(TextFormField, hint);
      Future<void> type(String hint, String text) async {
        await tester.ensureVisible(field(hint));
        await tester.pumpAndSettle();
        await tester.enterText(field(hint), text);
        await tester.pumpAndSettle();
      }

      await type('Misal: Toko Gesit Sport', 'Toko Uji Raket');
      await type('Misal: 0821 5555 0101', '0821 9999 0000');
      await type(
        'Misal: Jl. Merdeka No. 12, Klojen, Malang',
        'Jl. Uji Coba No. 1, Surabaya',
      );
      await pickLocation(tester, 'Toko Uji');
      // Jam buka: Minggu awalnya tidak dipilih, lalu dipilih lewat chip hari.
      await tapVisible(tester, find.text('Min'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Atur jam berbeda per hari'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('buka-Minggu')), findsOneWidget);

      // Jam tutup Minggu diubah lewat roda jam iOS: 20.00 jadi 21.00.
      await tester.ensureVisible(find.byKey(const ValueKey('tutup-Minggu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('tutup-Minggu')));
      await tester.pumpAndSettle();
      expect(find.text('Tutup Minggu'), findsOneWidget);
      // Kolom pertama roda adalah jam (kolom menit juga punya "20").
      await tester.drag(find.text('20').first, const Offset(0, -40));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Selesai'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tutup-Minggu')),
          matching: find.text('21.00'),
        ),
        findsOneWidget,
      );
      await tapVisible(tester, find.text('Ajukan kerja sama'));
      await tester.pumpAndSettle();

      expect(find.text('Pengajuan sedang ditinjau'), findsOneWidget);
      final applied = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      ).read(ownShopProvider).shop!;
      expect(
        applied.openingHours!.days.last,
        const DayHours(open: 540, close: 1260),
      );
      expect(applied.hours, 'Sen–Sab 09.00–20.00, Min 09.00–21.00');
      expect(find.text('Belum ada produk'), findsOneWidget);
      await tapVisible(tester, find.text('Tambah produk'));
      await tester.pumpAndSettle();
      await type('Misal: Raket Falcon 80', 'Raket Uji Ringan');
      await type('Misal: 1.250.000', '500000');

      // Raket tanpa spesifikasi ditolak.
      await tester.tap(find.text('Simpan produk'));
      await tester.pumpAndSettle();
      expect(
        find.text('Lengkapi berat, titik berat, dan kelenturan raket.'),
        findsOneWidget,
      );

      await tapVisible(tester, find.bySemanticsLabel('5U, 75–79 gram'));
      await tapVisible(tester, find.text('Seimbang'));
      await tapVisible(tester, find.text('Lentur'));
      await tester.tap(find.text('Simpan produk'));
      await tester.pumpAndSettle();
      expect(find.text('Raket Uji Ringan'), findsOneWidget);

      // Produk ditekan untuk diubah; tombol hapusnya ada di halaman itu.
      await tester.tap(find.text('Raket Uji Ringan'));
      await tester.pumpAndSettle();
      expect(find.text('Ubah produk'), findsOneWidget);
      await tester.tap(find.byTooltip('Hapus produk'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus Raket Uji Ringan?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.text('Raket Uji Ringan'), findsOneWidget);

      // Ganti stok langsung dari daftar.
      await tester.tap(find.text('Tersedia'));
      await tester.pumpAndSettle();
      expect(find.text('Habis'), findsOneWidget);

      // Jasa (misalnya pasang senar) tanpa spesifikasi.
      await tapVisible(tester, find.text('Tambah'));
      await type('Misal: Raket Falcon 80', 'Pasang Senar Uji');
      await type('Misal: 1.250.000', '35000');
      await tapVisible(tester, find.text('Jasa'));
      expect(find.text('Ketersediaan'), findsOneWidget);
      expect(find.text('Penuh'), findsOneWidget);
      await tester.tap(find.text('Simpan produk'));
      await tester.pumpAndSettle();
      expect(find.text('Pasang Senar Uji'), findsOneWidget);

      // Barang jarang masuk Lainnya; jenisnya ditulis di nama produk.
      await tapVisible(tester, find.text('Tambah'));
      await type('Misal: Raket Falcon 80', 'Grommet Uji isi 10');
      await type('Misal: 1.250.000', '15000');
      await tapVisible(tester, find.text('Lainnya'));
      expect(
        find.textContaining('Tulis jenis barangnya di nama produk'),
        findsOneWidget,
      );
      expect(find.text('Status stok'), findsOneWidget);
      await tester.tap(find.text('Simpan produk'));
      await tester.pumpAndSettle();
      expect(find.text('Grommet Uji isi 10'), findsOneWidget);

      // Tim mengirim penawaran setelah chat WhatsApp, lalu toko membayar
      // (demo).
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      final now = DateTime.now();
      c
          .read(ownShopProvider.notifier)
          .localSendOffer(
            ShopOffer(
              id: 'tawar-uji',
              shopId: c.read(ownShopProvider).shop!.id,
              plan: ShopPlan.basic,
              monthlyPrice: 49000,
              maxProducts: 5,
              months: 1,
              discount: 0,
              total: 49000,
              createdAt: now,
            ),
            now,
          );
      await tester.pumpAndSettle();
      expect(find.text('Penawaran menunggu dibayar'), findsOneWidget);
      await tapVisible(tester, find.text('Lihat paket'));
      await tester.pumpAndSettle();
      expect(find.text('Penawaran kerja sama'), findsOneWidget);
      await tapVisible(tester, find.text('Bayar Rp49.000'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('produk tampil di Perlengkapan'),
        findsOneWidget,
      );
      c.read(routerProvider).go('/toko-saya/produk');
      await tester.pumpAndSettle();

      // Kembali ke mode pemain dari Akun.
      await tester.tap(find.text('Akun'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(RegExp('^Ganti mode')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(MenuItemButton),
          matching: find.text('Pemain'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perlengkapan'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'uji');
      await tester.pumpAndSettle();
      expect(find.text('Raket Uji Ringan'), findsOneWidget);
      final jasa = c
          .read(ownShopProvider)
          .products
          .singleWhere((p) => p.name == 'Pasang Senar Uji');
      expect(jasa.category, GearCategory.jasa);
      expect(jasa.racket, isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            geocodingProvider.overrideWithValue(const FakeGeocoding()),
          ],
          child: const YukBadminApp(),
        ),
      );
      await tester.pumpAndSettle();
      await signInWithEmail(tester);
      await tester.tap(find.text('Lewati'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perlengkapan'));
      await tester.pumpAndSettle();
      Future<void> scrollTap(Finder f) async {
        await tester.scrollUntilVisible(
          f,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await scrollTap(find.text('Raket Falcon 80'));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Toko Gesit Sport').last);
      await tester.pumpAndSettle();
      expect(find.text('Tanya stok via WhatsApp'), findsOneWidget);
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      // Detail produk tadi tergulir ke bawah; tombol kembali ada di atas.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Cari tahu'),
        -150,
        scrollable: find.byType(Scrollable).first,
      );
      await tapVisible(tester, find.text('Cari tahu'));
      await tester.tap(find.text('Lihat saran'));
      await tester.pumpAndSettle();
      expect(find.text('Paling cocok'), findsOneWidget);
    });
  });
}
