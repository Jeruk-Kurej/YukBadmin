import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Daftar panjang dibagi per halaman, dengan navigasi nomor halaman.
void main() {
  group('ybPageSlice', () {
    final items = List.generate(12, (i) => i);

    test('memotong sesuai halaman', () {
      expect(ybPageSlice(items, 0, 5), [0, 1, 2, 3, 4]);
      expect(ybPageSlice(items, 2, 5), [10, 11]);
    });

    test('halaman di luar jangkauan digeser ke halaman terakhir', () {
      expect(ybPageSlice(items, 9, 5), [10, 11]);
      expect(ybPageSlice(<int>[], 3, 5), isEmpty);
    });

    test('jumlah halaman minimal satu', () {
      expect(ybPageCount(0, 5), 1);
      expect(ybPageCount(5, 5), 1);
      expect(ybPageCount(6, 5), 2);
    });
  });

  group('ybPagerSlots', () {
    test('lima halaman atau kurang: semua nomor tampil', () {
      expect(ybPagerSlots(2, 5), [0, 1, 2, 3, 4]);
    });

    test('banyak halaman: titik-titik di celah, ujung selalu tampil', () {
      expect(ybPagerSlots(0, 69), [0, null, 68]);
      expect(ybPagerSlots(34, 69), [0, null, 34, null, 68]);
      expect(ybPagerSlots(68, 69), [0, null, 68]);
    });

    test('celah satu halaman ditulis nomornya', () {
      expect(ybPagerSlots(2, 69), [0, 1, 2, null, 68]);
    });
  });

  Widget host(int page, int count, ValueChanged<int> onChanged) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: YbPager(page: page, pageCount: count, onChanged: onChanged),
      ),
    ),
  );

  testWidgets('pager tidak tampil kalau hanya satu halaman', (tester) async {
    await tester.pumpWidget(host(0, 1, (_) {}));
    expect(find.byTooltip('Halaman berikutnya'), findsNothing);
  });

  testWidgets('tombol dan nomor halaman mengganti halaman', (tester) async {
    int? got;
    await tester.pumpWidget(host(0, 3, (p) => got = p));
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_left_rounded),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Halaman berikutnya'));
    expect(got, 1);
    await tester.tap(find.text('3'));
    expect(got, 2);
  });

  testWidgets('halaman aktif bisa diketik', (tester) async {
    int? got;
    await tester.pumpWidget(host(0, 69, (p) => got = p));
    expect(find.text('…'), findsOneWidget);
    expect(find.text('69'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '40');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pump();
    expect(got, 39);
  });

  testWidgets('papan angka tanpa Lanjut: nomor diterapkan saat kotak '
      'ditinggalkan', (tester) async {
    int? got;
    await tester.pumpWidget(host(0, 69, (p) => got = p));
    await tester.enterText(find.byType(TextField), '12');
    // Menekan di luar kotak menutup papan angka.
    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    expect(got, 11);
  });

  testWidgets('berhenti mengetik sebentar langsung pindah halaman', (
    tester,
  ) async {
    int? got;
    await tester.pumpWidget(host(0, 69, (p) => got = p));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '25');
    await tester.pump(const Duration(milliseconds: 500));
    expect(got, isNull);
    await tester.pump(const Duration(milliseconds: 500));
    expect(got, 24);
  });

  testWidgets('nomor di luar jangkauan memberi tahu cara memperbaiki', (
    tester,
  ) async {
    int? got;
    await tester.pumpWidget(host(0, 69, (p) => got = p));
    await tester.enterText(find.byType(TextField), '90');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pump();
    expect(got, isNull);
    expect(find.text('Isi nomor halaman 1 sampai 69.'), findsOneWidget);
  });

  testWidgets('titik-titik membuka pilihan halaman', (tester) async {
    int? got;
    await tester.pumpWidget(host(0, 69, (p) => got = p));
    await tester.tap(find.bySemanticsLabel('Pilih halaman'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih halaman'), findsOneWidget);
    await tester.tap(find.text('7'));
    await tester.pumpAndSettle();
    expect(got, 6);
  });

  testWidgets('layar kecil dan teks besar: pager penuh tidak meluber', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(host(34, 69, (_) {}));
    expect(tester.takeException(), isNull);
    expect(find.text('…'), findsNWidgets(2));
  });

  testWidgets('YbPagedGroup membagi daftar dan kembali ke awal saat isi '
      'berubah', (tester) async {
    Widget list(int n) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: YbPagedGroup<int>(
            items: List.generate(n, (i) => i + 1),
            itemBuilder: (i) => ListTile(title: Text('Baris $i')),
          ),
        ),
      ),
    );
    await tester.pumpWidget(list(23));
    expect(find.text('Baris 10'), findsOneWidget);
    expect(find.text('Baris 11'), findsNothing);
    await tester.ensureVisible(find.byTooltip('Halaman berikutnya'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Halaman berikutnya'));
    await tester.pumpAndSettle();
    expect(find.text('Baris 11'), findsOneWidget);
    // Isi berubah (misalnya filter diganti): mulai lagi dari halaman 1.
    await tester.pumpWidget(list(15));
    expect(find.text('Baris 1'), findsOneWidget);
    // Sepuluh atau kurang: tanpa navigasi halaman.
    await tester.pumpWidget(list(8));
    expect(find.byType(YbPager), findsNothing);
  });

  Future<void> openSearch(WidgetTester tester, Size size, double scale) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/cari');
    await tester.pumpAndSettle();
  }

  testWidgets('Cari PB menampilkan lima PB per halaman', (tester) async {
    await openSearch(tester, const Size(390, 844), 1);
    final next = find.byTooltip('Halaman berikutnya');
    await tester.scrollUntilVisible(
      next,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    // Daftar dibangun malas, jadi cukup pastikan halaman pertama tidak
    // memuat lebih dari lima kartu.
    expect(
      find.byType(PbPhotoCard, skipOffstage: false).evaluate().length,
      lessThanOrEqualTo(5),
    );
    await tester.tap(next);
    await tester.pumpAndSettle();
    // Tujuh PB demo: halaman kedua berisi sisa dua PB.
    final pager = tester.widget<YbPager>(
      find.byType(YbPager, skipOffstage: false),
    );
    expect(pager.page, 1);
    expect(pager.pageCount, 2);
    expect(
      find.byType(PbPhotoCard, skipOffstage: false).evaluate().length,
      inInclusiveRange(1, 2),
    );
  });

  testWidgets('layar kecil dan teks besar: pager tidak meluber', (
    tester,
  ) async {
    await openSearch(tester, const Size(320, 640), 1.3);
    final next = find.byTooltip('Halaman berikutnya');
    await tester.scrollUntilVisible(
      next,
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
