import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/competition/data/competition_models.dart';
import 'package:yukbadmin/features/competition/pages/category_field.dart';
import 'package:yukbadmin/features/competition/widgets/competition_board.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';

/// Kategori lomba: tiap kategori punya rentang usia dan levelnya sendiri.
void main() {
  group('teks kategori', () {
    test('batas usia dan level ditulis di belakang namanya', () {
      String text(CompetitionCategory c) => joinCompetitionCategories([c]);
      expect(text(const CompetitionCategory('Beregu')), 'Beregu');
      expect(
        text(const CompetitionCategory('Tunggal putra', maxAge: 17)),
        'Tunggal putra (sampai 17 tahun)',
      );
      expect(
        text(const CompetitionCategory('Ganda putra', minAge: 40)),
        'Ganda putra (40 tahun ke atas)',
      );
      expect(
        text(
          const CompetitionCategory(
            'Ganda campuran',
            minAge: 17,
            maxAge: 35,
            minLevel: Level.d,
            maxLevel: Level.c,
          ),
        ),
        'Ganda campuran (17–35 tahun · level D–C)',
      );
      expect(
        text(
          const CompetitionCategory(
            'Tunggal putri',
            minAge: 12,
            maxAge: 12,
            minLevel: Level.b,
            maxLevel: Level.b,
          ),
        ),
        'Tunggal putri (12 tahun · level B)',
      );
    });

    test('terbaca lagi persis seperti yang disimpan', () {
      const all = [
        CompetitionCategory('Ganda bebas'),
        CompetitionCategory('Tunggal putra', maxAge: 13),
        CompetitionCategory('Tunggal putra', minAge: 14, maxAge: 17),
        CompetitionCategory('Veteran', minAge: 45),
        CompetitionCategory(
          'Ganda putra',
          minLevel: Level.f,
          maxLevel: Level.d,
        ),
        CompetitionCategory(
          'Ganda putri',
          minAge: 20,
          minLevel: Level.a,
          maxLevel: Level.a,
        ),
      ];
      expect(splitCompetitionCategories(joinCompetitionCategories(all)), all);
    });

    test('teks lama tetap jadi nama kategori', () {
      expect(
        [
          for (final c in splitCompetitionCategories(
            'ganda putra umum, tunggal U-17,, ganda 40+ (biaya per pasangan)',
          ))
            (c.name, c.limits),
        ],
        [
          ('Ganda putra umum', ''),
          ('Tunggal U-17', ''),
          ('Ganda 40+ (biaya per pasangan)', ''),
        ],
      );
      expect(splitCompetitionCategories('  '), isEmpty);
    });
  });

  group('formulir kategori', () {
    late List<CompetitionCategory> saved;

    Future<void> open(
      WidgetTester tester, {
      List<CompetitionCategory> initial = const [],
      Size size = const Size(390, 844),
      double text = 1,
    }) async {
      saved = initial;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: StatefulBuilder(
                builder: (_, setState) => CategoryField(
                  categories: saved,
                  onChanged: (v) => setState(() => saved = v),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> age(WidgetTester tester, String from, String to) async {
      await tester.enterText(find.byKey(const Key('usia-dari')), from);
      await tester.enterText(find.byKey(const Key('usia-sampai')), to);
      await tester.pumpAndSettle();
    }

    Finder level(Level l) =>
        find.widgetWithText(YbChoiceChip, l.label, skipOffstage: false);

    testWidgets('beberapa kategori sekaligus, usia dan levelnya sama', (
      tester,
    ) async {
      await open(tester);
      await tap(tester, find.text('Tambah kategori'));
      await tap(tester, find.text('Ganda putra'));
      await tap(tester, find.text('Ganda campuran'));
      await age(tester, '17', '35');
      await tap(tester, level(Level.c));
      await tap(tester, level(Level.d));
      await tap(tester, find.text('Tambah 2 kategori'));

      expect(
        joinCompetitionCategories(saved),
        'Ganda putra (17–35 tahun · level D–C), '
        'Ganda campuran (17–35 tahun · level D–C)',
      );
      expect(find.text('Ganda putra'), findsOneWidget);
      expect(find.text('17–35 tahun · level D–C'), findsNWidgets(2));
    });

    testWidgets('usia dan level boleh kosong', (tester) async {
      await open(tester);
      await tap(tester, find.text('Tambah kategori'));
      await tap(tester, find.text('Ganda bebas'));
      await tap(tester, find.text('Tambah kategori').last);
      expect(joinCompetitionCategories(saved), 'Ganda bebas');
      expect(find.text('Semua usia dan level'), findsOneWidget);
    });

    testWidgets('kategori yang sama boleh lagi untuk usia lain', (
      tester,
    ) async {
      await open(
        tester,
        initial: const [CompetitionCategory('Tunggal putra', maxAge: 13)],
      );
      await tap(tester, find.text('Tambah kategori'));
      await tap(tester, find.widgetWithText(YbChoiceChip, 'Tunggal putra'));
      await age(tester, '', '13');
      await tap(tester, find.text('Tambah kategori').last);
      expect(
        find.text(
          'Tunggal putra dengan usia dan level ini sudah ada. '
          'Ubah usia atau levelnya.',
        ),
        findsOneWidget,
      );
      expect(saved, hasLength(1));

      await age(tester, '14', '17');
      await tap(tester, find.text('Tambah kategori').last);
      expect(
        joinCompetitionCategories(saved),
        'Tunggal putra (sampai 13 tahun), Tunggal putra (14–17 tahun)',
      );
    });

    testWidgets('ditekan untuk diubah, tong sampah untuk dihapus', (
      tester,
    ) async {
      await open(
        tester,
        initial: const [
          CompetitionCategory('Ganda putra'),
          CompetitionCategory(
            'Veteran',
            minAge: 45,
            minLevel: Level.d,
            maxLevel: Level.b,
          ),
        ],
      );
      await tap(tester, find.text('Veteran'));
      expect(find.text('Ubah kategori'), findsOneWidget);
      // Isiannya sudah terisi, jadi menutupnya tidak bertanya.
      expect(find.widgetWithText(TextFormField, 'Veteran'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '45'), findsOneWidget);
      await tap(tester, find.byTooltip('Tutup'));
      expect(find.text('Buang perubahan?'), findsNothing);

      await tap(tester, find.text('Veteran'));
      await age(tester, '50', '');
      await tap(tester, find.text('Simpan'));
      expect(
        joinCompetitionCategories(saved),
        'Ganda putra, Veteran (50 tahun ke atas · level D–B)',
      );

      await tap(tester, find.byTooltip('Hapus Ganda putra'));
      expect(saved.single.name, 'Veteran');
    });

    testWidgets('isian yang salah ditahan dengan alasannya', (tester) async {
      await open(tester);
      await tap(tester, find.text('Tambah kategori'));
      await tap(tester, find.text('Tambah kategori').last);
      expect(
        find.text('Pilih minimal satu kategori yang dipertandingkan.'),
        findsOneWidget,
      );

      await tap(tester, find.text('Lainnya'));
      await age(tester, '35', '17');
      await tap(tester, find.text('Tambah kategori').last);
      expect(
        find.text('Tulis kategori lainnya, misalnya "Veteran".'),
        findsOneWidget,
      );
      expect(
        find.text('Usia pertama tidak boleh lebih tua dari usia kedua.'),
        findsOneWidget,
      );
      expect(saved, isEmpty);

      // Beberapa kategori lain sekaligus, dipisah koma.
      await tester.enterText(
        find.byKey(const Key('kategori-lain')),
        'veteran, Pasangan keluarga',
      );
      await age(tester, '17', '35');
      await tap(tester, find.text('Tambah 2 kategori'));
      expect(
        joinCompetitionCategories(saved),
        'Veteran (17–35 tahun), Pasangan keluarga (17–35 tahun)',
      );
    });

    testWidgets('perubahan tidak hilang diam-diam', (tester) async {
      await open(tester);
      await tap(tester, find.text('Tambah kategori'));
      await tap(tester, find.text('Ganda putra'));
      await tap(tester, find.byTooltip('Tutup'));
      expect(find.text('Buang perubahan?'), findsOneWidget);
    });

    testWidgets('layar kecil dan huruf besar tidak meluber', (tester) async {
      await open(
        tester,
        size: const Size(320, 640),
        text: 1.3,
        initial: const [
          CompetitionCategory(
            'Ganda campuran',
            minAge: 17,
            maxAge: 35,
            minLevel: Level.d,
            maxLevel: Level.c,
          ),
        ],
      );
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Tambah kategori'));
      await tap(tester, find.text('Lainnya'));
      await age(tester, '17', '35');
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('pemain melihat usia dan level di bawah nama kategorinya', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CompetitionEvents(
            'Ganda putra (17–35 tahun · level D–C), Beregu, '
            'Ganda bebas (level F–E)',
          ),
        ),
      ),
    );
    expect(find.text('Ganda putra'), findsOneWidget);
    expect(find.text('17–35 tahun · level D–C'), findsOneWidget);
    expect(find.text('Beregu'), findsOneWidget);
    expect(find.text('Level F–E'), findsOneWidget);
    expect(playersPerSide('Ganda bebas'), 2);
  });
}
