import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Daftar panjang dibagi per halaman, dengan navigasi nomor halaman.
/// PB di daftar: yang pertama kartu besar, sisanya baris.
Finder _pbCards() => find.byWidgetPredicate(
  (w) => w is PbPhotoCard || w is PbRowCard,
  skipOffstage: false,
);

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

  testWidgets('panah mengganti halaman dan mati di ujung', (tester) async {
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
    await tester.pumpWidget(host(2, 3, (p) => got = p));
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_right_rounded),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.byTooltip('Halaman sebelumnya'));
    expect(got, 1);
  });

  testWidgets('kotak nomor selalu di tengah dan tidak bergeser', (
    tester,
  ) async {
    final field = find.byType(TextField);
    for (final count in [3, 12, 120]) {
      Rect? first;
      for (final page in [0, 1, count ~/ 2, count - 1]) {
        await tester.pumpWidget(host(page, count, (_) {}));
        final rect = tester.getRect(field);
        first ??= rect;
        expect(rect, first, reason: 'halaman ${page + 1} dari $count');
        final left = tester.getRect(find.byTooltip('Halaman sebelumnya'));
        final right = tester.getRect(find.byTooltip('Halaman berikutnya'));
        expect(
          rect.center.dx,
          moreOrLessEquals((left.left + right.right) / 2, epsilon: 0.5),
        );
        expect(rect.center.dx, moreOrLessEquals(400, epsilon: 0.5));
        for (final arrow in [left, right]) {
          expect(arrow.width, greaterThanOrEqualTo(44));
          expect(arrow.height, greaterThanOrEqualTo(44));
        }
        expect(find.text('Halaman'), findsOneWidget);
        expect(find.text('dari $count'), findsOneWidget);
        expect(find.text('${page + 1}'), findsOneWidget);
      }
    }
  });

  testWidgets('kotak nomor berwarna limau dengan angka gelap', (tester) async {
    await tester.pumpWidget(host(1, 12, (_) {}));
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.decoration!.fillColor, YbColors.accent);
    expect(field.style!.color, YbColors.onAccent);
  });

  testWidgets('kotak nomor dibacakan sebagai kolom isian', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(1, 12, (_) {}));
    expect(
      find.bySemanticsLabel(
        RegExp('Halaman 2 dari 12. Ketik nomor untuk pindah.'),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('halaman aktif bisa diketik', (tester) async {
    int? got;
    await tester.pumpWidget(host(0, 69, (p) => got = p));
    expect(find.text('dari 69'), findsOneWidget);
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

  testWidgets('layar kecil dan teks besar: pager penuh tidak meluber', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(host(1233, 1234, (_) {}));
    expect(tester.takeException(), isNull);
    for (final tip in ['Halaman sebelumnya', 'Halaman berikutnya']) {
      final arrow = tester.getRect(find.byTooltip(tip));
      expect(arrow.width, greaterThanOrEqualTo(44));
      expect(arrow.left, greaterThanOrEqualTo(0));
      expect(arrow.right, lessThanOrEqualTo(320));
    }
    expect(
      tester.getCenter(find.byType(TextField)).dx,
      moreOrLessEquals(160, epsilon: 0.5),
    );
  });

  Widget pagedList(int n, {Key? key}) => MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: YbPagedGroup<int>(
          key: key,
          items: List.generate(n, (i) => i + 1),
          itemBuilder: (i) => ListTile(title: Text('Baris $i')),
        ),
      ),
    ),
  );

  Future<void> next(WidgetTester tester) async {
    await tester.ensureVisible(find.byTooltip('Halaman berikutnya'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Halaman berikutnya'));
    await tester.pumpAndSettle();
  }

  testWidgets('YbPagedGroup tetap di halamannya saat isinya berubah', (
    tester,
  ) async {
    await tester.pumpWidget(pagedList(23));
    expect(find.text('Baris 10'), findsOneWidget);
    expect(find.text('Baris 11'), findsNothing);
    await next(tester);
    await next(tester);
    expect(find.text('Baris 21'), findsOneWidget);
    // Satu baris selesai diurus: tidak melompat ke awal.
    await tester.pumpWidget(pagedList(22));
    expect(find.text('Baris 21'), findsOneWidget);
    // Halaman terakhir habis: mundur ke halaman terakhir yang masih ada.
    await tester.pumpWidget(pagedList(20));
    await tester.pumpAndSettle();
    expect(find.text('Baris 11'), findsOneWidget);
    expect(find.text('Baris 20'), findsOneWidget);
    expect(find.text('dari 2'), findsOneWidget);
    expect(find.widgetWithText(TextField, '2'), findsOneWidget);
    // Isinya bertambah lagi: tetap di halaman 2.
    await tester.pumpWidget(pagedList(23));
    expect(find.text('Baris 11'), findsOneWidget);
    // Sepuluh atau kurang: tanpa navigasi halaman.
    await tester.pumpWidget(pagedList(8));
    expect(find.text('Baris 1'), findsOneWidget);
    expect(find.byType(YbPager), findsNothing);
  });

  testWidgets('YbPagedGroup mulai dari awal kalau key saringannya berganti', (
    tester,
  ) async {
    await tester.pumpWidget(pagedList(23, key: const ValueKey('semua')));
    await next(tester);
    expect(find.text('Baris 11'), findsOneWidget);
    await tester.pumpWidget(pagedList(23, key: const ValueKey('raket')));
    expect(find.text('Baris 1'), findsOneWidget);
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
    expect(_pbCards().evaluate().length, lessThanOrEqualTo(5));
    await tester.tap(next);
    await tester.pumpAndSettle();
    // Tujuh PB demo: halaman kedua berisi sisa dua PB.
    final pager = tester.widget<YbPager>(
      find.byType(YbPager, skipOffstage: false),
    );
    expect(pager.page, 1);
    expect(pager.pageCount, 2);
    expect(_pbCards().evaluate().length, inInclusiveRange(1, 2));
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
