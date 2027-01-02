import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/mascot.dart';
import 'package:yukbadmin/features/content/data/content_models.dart';
import 'package:yukbadmin/features/content/data/content_repository.dart';
import 'package:yukbadmin/features/content/state/content_providers.dart';
import 'package:yukbadmin/features/content/widgets/article_art.dart';
import 'package:yukbadmin/features/content/widgets/legend_card.dart';
import 'package:yukbadmin/features/content/widgets/legend_quote.dart';
import 'package:yukbadmin/features/content/data/article_text.dart';
import 'package:yukbadmin/features/content/widgets/fact_items.dart';
import 'package:yukbadmin/features/content/widgets/article_blocks.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Halaman isi Tahukah Kamu? dan Tips Legenda.
void main() {
  Article seed(String id) => seedArticles.firstWhere((a) => a.id == id);

  group('Isi artikel', () {
    test('baris 1. 2. 3. jadi daftar poin, bukan satu paragraf', () {
      final blocks = parseArticleBody(
        'Pembuka.\n\n1. Amati lawan.\n2. Cari sebabnya.\n3. Siapkan strategi.',
      );
      final steps = blocks.whereType<ArticleBullets>().single;
      expect(steps.items.map((i) => i.text), [
        'Amati lawan.',
        'Cari sebabnya.',
        'Siapkan strategi.',
      ]);
    });

    test('istilah di baris bernomor tetap terpisah', () {
      final steps = parseArticleBody(
        '1. Pukulan serang: Latih smash.\n2. Kuda-kuda: Turunkan badan.',
      ).whereType<ArticleBullets>().single;
      expect(steps.items.map((i) => i.term), ['Pukulan serang', 'Kuda-kuda']);
      expect(steps.items.last.text, 'Turunkan badan.');
    });

    test('ucapan asli terpisah dari tempat dan tanggalnya', () {
      final quote =
          parseArticleBody(
                'Pembuka.\n\n“Main saja dulu.”\nAntara, 27 Februari 2024',
              ).last
              as ArticleQuote;
      expect(quote.text, 'Main saja dulu.');
      expect(quote.from, 'Antara, 27 Februari 2024');

      // Tanda kutip lurus dari papan ketik HP juga terbaca.
      final plain = parseArticleBody('"Main saja dulu."').single;
      expect((plain as ArticleQuote).text, 'Main saja dulu.');
      expect(plain.from, isNull);
    });

    test('kata berkutip di tengah kalimat bukan ucapan', () {
      for (final text in [
        '“Aku” atau “kamu”, pilih satu.',
        'Kata pelatih, "tenang dulu".',
        '“Aku” dan “kamu”',
      ]) {
        final block = parseArticleBody(text).single;
        expect((block as ArticleParagraph).text, text);
      }
    });

    test('baris bertanda dan bernomor jadi satu daftar yang sama', () {
      final list = parseArticleBody('- satu\n- dua\n1. Mulai\n2. Selesai')
          .whereType<ArticleBullets>()
          .single;
      expect(list.items.map((i) => i.text), [
        'satu',
        'dua',
        'Mulai',
        'Selesai',
      ]);
    });

    test('nomor yang melompat bukan lanjutan daftarnya', () {
      final blocks = parseArticleBody('1. Mulai\n2. Lanjut\n5. Bukan langkah');
      expect((blocks.first as ArticleBullets).items, hasLength(2));
      expect((blocks.last as ArticleParagraph).text, '5. Bukan langkah');
    });

    test('angka di awal kalimat biasa bukan langkah', () {
      for (final text in ['16. Angka biasa', '565 km/jam itu cepat.']) {
        final blocks = parseArticleBody(text);
        expect((blocks.single as ArticleParagraph).text, text);
      }
    });

    test('tidak ada langkah yang tertinggal di dalam paragraf contoh', () {
      for (final a in seedArticles) {
        for (final p in parseArticleBody(
          a.body,
        ).whereType<ArticleParagraph>()) {
          expect(
            p.text,
            isNot(contains(RegExp(r'(^|\s)[12]\. '))),
            reason: a.id,
          );
        }
      }
    });

    test('kalimat pengantar daftar dipisah dari paragrafnya', () {
      expect(articleLead('Cara melatihnya di PB:'), (
        before: null,
        lead: 'Cara melatihnya di PB',
      ));
      expect(
        articleLead('Tidak harus panjang. Sepakati tiga hal sebelum main:'),
        (
          before: 'Tidak harus panjang.',
          lead: 'Sepakati tiga hal sebelum main',
        ),
      );
      expect(articleLead('Kalimat biasa.'), (
        before: 'Kalimat biasa.',
        lead: null,
      ));
    });
  });

  group('Jawaban berupa angka', () {
    Article fact(String summary, [List<ArticleItem> items = const []]) =>
        Article(
          id: 'x',
          topic: ArticleTopic.kok,
          title: 'Seberapa cepat?',
          summary: summary,
          body: '',
          publishedAt: DateTime(2026),
          items: items,
        );

    test('angka dan satuannya diambil dari awal ringkasan', () {
      final n = FactNumber.of(seed('a-14'))!;
      expect((n.number, n.unit), ('565', 'km/jam'));
      // Keterangan jenisnya yang sama dipakai, tidak ditulis dua kali.
      expect(n.line, 'Jauh lebih cepat dari mobil Formula\u00A01.');
      expect(n.rest, startsWith('Rekor Guinness ini milik'));
      expect(n.rest, endsWith('Soka, Jepang.'));
      expect(n.covers(seed('a-14')), isTrue);
    });

    test('tanpa jenis yang sama, kalimat berikutnya yang dipakai', () {
      final n = FactNumber.of(fact('4,75–5,50 gram. Ringan. Sekali.'))!;
      expect((n.number, n.unit), ('4,75–5,50', 'gram'));
      expect((n.line, n.rest), ('Ringan.', 'Sekali.'));
      expect(FactNumber.of(fact('16 helai.'))!.line, '');
    });

    test('kalimat biasa bukan angka besar', () {
      for (final text in [
        'Sekitar 16 helai bulu.',
        '16 helai bulu angsa atau bebek, ditancapkan pada gabus.',
        'Itu kecepatannya.',
        '',
      ]) {
        expect(FactNumber.of(fact(text)), isNull, reason: text);
      }
    });

    testWidgets('angkanya tampil sekali, tanpa papan yang mengulangnya', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/artikel/a-14');
      await tester.pumpAndSettle();
      expect(find.text('565 km/jam'), findsOneWidget);
      expect(find.byType(ArticleBoard), findsNothing);
    });
  });

  group('Daftar jenis', () {
    List<FactItem>? merged(List<ArticleItem> items, String body) =>
        mergeFactItems(
          items,
          parseArticleBody(body).whereType<ArticleBullets>().single,
        );

    test(
      'poin yang sama dengan daftar jenis digabung, tidak ditulis dua kali',
      () {
        final u = merged(const [
          ArticleItem(name: '3U', description: '85–89 gram. Paling berat.'),
          ArticleItem(name: '4U', description: '80–84 gram.'),
        ], '- 3U: 85–89 gram\n- 4U: 80–84 gram')!;
        expect(u.map((i) => i.name), ['3U', '4U']);
        expect(u.map((i) => i.text), [
          '85–89 gram. Paling berat.',
          '80–84 gram.',
        ]);

        // Penjelasan di isi lebih lengkap, jadi itu yang dipakai. Urutannya
        // tetap urutan daftar jenis.
        final head = merged(
          const [
            ArticleItem(name: 'Head heavy', description: 'Berat di kepala.'),
            ArticleItem(name: 'Head light'),
          ],
          '- Head light: berat di gagang, lebih mudah ganti arah\n'
          '- Head heavy (kepala berat): berat lebih banyak di kepala raket',
        )!;
        expect(head.map((i) => i.name), ['Head heavy', 'Head light']);
        expect(head.map((i) => i.alias), ['kepala berat', null]);
        expect(head.first.text, 'Berat lebih banyak di kepala raket.');
        expect(head.last.text, startsWith('Berat di gagang'));
      },
    );

    test('poin yang membahas hal lain tidak digabung', () {
      const items = [
        ArticleItem(name: 'Lebih kendur'),
        ArticleItem(name: 'Lebih kencang'),
      ];
      expect(merged(items, '- 20–22 lbs: Anak-anak.'), isNull);
      expect(
        merged(items, '- 20–22 lbs: Anak-anak.\n- 22–24 lbs: Pemain baru.'),
        isNull,
      );
    });
  });

  group('Halaman isi', () {
    Future<ProviderContainer> startApp(
      WidgetTester tester, {
      required Size size,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      return c;
    }

    Future<ProviderContainer> open(
      WidgetTester tester,
      Article a, {
      Size size = const Size(390, 5000),
      double scale = 1,
    }) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await startApp(tester, size: size);
      if (!seedArticles.any((s) => s.id == a.id)) {
        await c.read(articlesProvider.notifier).save(a);
      }
      c.read(routerProvider).push('/artikel/${a.id}');
      await tester.pumpAndSettle();
      return c;
    }

    for (final (size, scale) in [
      (const Size(390, 5000), 1.0),
      (const Size(320, 9000), 1.3),
    ]) {
      testWidgets('semua artikel contoh muat (lebar ${size.width}, teks '
          '$scale)', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final c = await startApp(tester, size: size);
        for (final a in seedArticles) {
          c.read(routerProvider).go('/artikel/${a.id}');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: a.id);
          // Judulnya ditulis sekali. Nama legenda ada di pita, jadi tidak
          // diulang di judul.
          final title = a.isLegend ? legendQuote(a) : a.title;
          expect(find.text(title), findsOneWidget, reason: a.id);
          if (a.isLegend) {
            // Di pita fotonya dan di bawah ucapannya.
            expect(find.text(a.personName!), findsNWidgets(2), reason: a.id);
            expect(find.text(a.personRole!), findsOneWidget, reason: a.id);
          }
          for (final i in a.items) {
            expect(find.text(i.name), findsOneWidget, reason: '${a.id} $i');
          }
          // Satu maskot paling banyak.
          expect(
            find.byType(Mascot).evaluate().length,
            lessThanOrEqualTo(1),
            reason: a.id,
          );
        }
      });
    }

    /// Tulisan "Sumber: …" tanpa ikon di ujungnya.
    final sourceLine = find
        .descendant(
          of: find.textContaining('Sumber:'),
          matching: find.byType(RichText),
        )
        .first;

    /// Gaya [text] di tulisan yang memuatnya, juga kalau hanya sebagian
    /// tulisannya bergaya itu.
    TextStyle? styleOf(WidgetTester tester, String text) {
      TextStyle? found;
      void walk(InlineSpan span, TextStyle above) {
        final style = above.merge(span.style);
        if (span is! TextSpan) return;
        if (span.text?.trim() == text) found = style;
        for (final child in span.children ?? const <InlineSpan>[]) {
          walk(child, style);
        }
      }

      final line = tester.renderObject<RenderParagraph>(sourceLine);
      walk(line.text, const TextStyle());
      return found;
    }

    testWidgets('nama sumber biru dan mudah ditekan', (tester) async {
      await open(tester, seed('a-1'));
      final name = styleOf(tester, 'CNN Indonesia');
      expect(name?.color, YbColors.primary);
      expect(name?.fontVariations, contains(const FontVariation('wght', 600)));
      // Hanya namanya yang biru, kata "Sumber:" tidak.
      expect(styleOf(tester, 'Sumber:')?.color, YbColors.ink);
      final button = find.ancestor(
        of: find.textContaining('Sumber:'),
        matching: find.byType(TextButton),
      );
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      // Sudut tombolnya tidak memotong huruf pertama.
      expect(
        tester
            .widget<Material>(
              find.descendant(of: button, matching: find.byType(Material)),
            )
            .clipBehavior,
        Clip.none,
      );
      expect(
        tester.getSemantics(button),
        isSemantics(label: 'Sumber: CNN Indonesia', isButton: true),
      );
    });

    testWidgets('nama sumber yang turun baris tetap rapi', (tester) async {
      await open(tester, seed('a-4'), size: const Size(320, 9000), scale: 1.3);
      final line = tester.getRect(sourceLine);
      expect(tester.takeException(), isNull);
      expect(line.right, lessThanOrEqualTo(300));
      // Tidak menempel ke ucapan di atasnya.
      final quote = tester.getRect(find.byType(LegendQuote));
      expect(line.top - quote.bottom, greaterThanOrEqualTo(8));
    });

    testWidgets('asal foto langsung di bawah sumbernya', (tester) async {
      final a = seed('a-15');
      await open(tester, a);
      final about = tester.getRect(sourceLine);
      final credit = tester.getRect(find.text(a.photoCredit!));
      expect(credit.top, greaterThanOrEqualTo(about.bottom));
      expect(credit.top - about.bottom, lessThan(8));
    });

    testWidgets('topik dan tanggal menempel di bawah sumbernya', (
      tester,
    ) async {
      final a = seed('a-1');
      await open(tester, a);
      final source = tester.getRect(sourceLine);
      final about = tester.getRect(
        find.text(
          '${a.topic.label} · ${a.author} · ${articleDate(a.publishedAt)}',
        ),
      );
      expect(about.top - source.bottom, inInclusiveRange(1, 8));
      expect(about.left, source.left);
      // Tahukah Kamu? cukup sumbernya, lalu tombol ke barangnya.
      await open(tester, seed('a-8'));
      expect(find.textContaining('Tim YukBadmin'), findsNothing);
      expect(
        tester.getRect(find.text('Lihat raket di Perlengkapan')).top,
        greaterThan(tester.getRect(sourceLine).bottom),
      );
    });

    testWidgets('jawaban langsung di bawah pertanyaan', (tester) async {
      final a = seed('a-8');
      await open(tester, a);
      final question = tester.getRect(find.text(a.title));
      final answer = tester.getRect(find.text(a.summary));
      expect(answer.top, greaterThan(question.bottom));
      expect(answer.top - question.bottom, lessThan(140));
      // Berat tiap kelas hanya ditulis sekali.
      expect(find.textContaining('85–89 gram'), findsOneWidget);
    });

    testWidgets('judul yang bukan pertanyaan tetap menampilkan intinya', (
      tester,
    ) async {
      final a = Article(
        id: 'uji-fakta',
        topic: ArticleTopic.lapangan,
        title: 'Garis ganda lebih lebar',
        summary: 'Lebar lapangan ganda 6,1 meter.',
        body: 'Isi',
        publishedAt: DateTime(2026, 12, 1),
      );
      await open(tester, a);
      expect(find.text(a.summary), findsOneWidget);
    });

    testWidgets('pesan legenda di papannya bernomor, tanpa gambar bawaan', (
      tester,
    ) async {
      await open(tester, seed('a-1'));
      final board = find.byType(TipBoard);
      expect(board, findsOneWidget);
      Finder inBoard(Finder f) => find.descendant(of: board, matching: f);
      for (final t in [
        '3 pesan Susy buat kamu',
        'Amati lawanmu',
        'Cari tahu kenapa kalah',
        'Siapkan strategi',
      ]) {
        expect(inBoard(find.textContaining(t)), findsOneWidget, reason: t);
      }
      for (final n in ['1', '2', '3']) {
        expect(inBoard(find.text(n)), findsOneWidget, reason: n);
      }
      expect(inBoard(find.byType(ArticlePicture)), findsNothing);
      // Langsung setelah kalimat pembuka, sebelum ucapannya.
      final top = tester.getRect(board).top;
      expect(
        top,
        greaterThan(
          tester.getRect(find.textContaining('Susy minta pemain')).bottom,
        ),
      );
      expect(top, lessThan(tester.getRect(find.byType(LegendQuote)).top));
    });

    Article points(
      List<ArticleItem> items, {
      String body = 'Pembuka.',
      String? title = '3 pesan uji',
    }) => Article(
      id: 'uji-poin',
      topic: ArticleTopic.mental,
      title: 'Greysia Polii: tenang dulu',
      summary: 'Ringkas',
      body: body,
      publishedAt: DateTime(2026, 12, 1),
      personName: 'Greysia Polii',
      itemsTitle: title,
      items: items,
    );

    testWidgets('poin tanpa gambar tampil tanpa gambar, tulisannya lebar', (
      tester,
    ) async {
      const long =
          'Tarik napas pelan, lihat senarmu, lalu pikirkan satu pukulan '
          'berikutnya saja.';
      await open(
        tester,
        points([
          ArticleItem(
            name: 'Bergambar',
            description: '$long A',
            imagePath: 'https://cdn.uji/target.jpg',
          ),
          const ArticleItem(name: 'Kosong', description: '$long B'),
        ]),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(ArticlePicture), findsOneWidget);
      double height(String end) =>
          tester.getSize(find.textContaining('$long $end')).height;
      expect(height('B'), lessThan(height('A')));
    });

    testWidgets('semua poin tanpa gambar: papannya tetap rapi', (tester) async {
      await open(
        tester,
        points(const [
          ArticleItem(name: 'Amati lawanmu', description: 'Cari celahnya.'),
          ArticleItem(name: 'Cukup judulnya'),
        ]),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('3 pesan uji'), findsOneWidget);
      expect(find.text('Cukup judulnya'), findsOneWidget);
      expect(find.byType(ArticlePicture), findsNothing);
    });

    testWidgets('huruf sangat besar: tulisan poin turun ke bawah nomornya', (
      tester,
    ) async {
      const items = [
        ArticleItem(name: 'Fokus', description: 'Satu poin.'),
        ArticleItem(name: 'Tenang', description: 'Tarik napas.'),
      ];
      await open(tester, points(items));
      double left(String t) => tester.getTopLeft(find.text(t)).dx;
      expect(left('Tenang'), greaterThan(left('2')));

      await open(tester, points(items), size: const Size(250, 5000), scale: 2);
      expect(tester.takeException(), isNull);
      expect(left('Tenang'), left('2'));
      // Tidak ada kata yang patah di tengah.
      expect(
        tester.getSize(find.text('Tenang')).height,
        tester.getSize(find.text('Fokus')).height,
      );
    });

    testWidgets('foto sendiri di poin bisa diperbesar', (tester) async {
      await open(
        tester,
        points(const [
          ArticleItem(name: 'Tarik napas', imagePath: '/napas.jpg'),
          ArticleItem(name: 'Lihat senar'),
        ]),
      );
      expect(
        find.bySemanticsLabel('Perbesar gambar Tarik napas'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Perbesar gambar Lihat senar'),
        findsNothing,
      );
    });

    testWidgets('daftar di isi tulisan lama tetap jadi papan bernomor', (
      tester,
    ) async {
      await open(
        tester,
        points(
          const [],
          title: null,
          body:
              'Pembuka.\n\nPesan lamanya:\n1. Amati: Cari celahnya.\n'
              '2. Catat: Tulis sebabnya.',
        ),
      );
      final board = find.byType(TipBoard);
      Finder inBoard(Finder f) => find.descendant(of: board, matching: f);
      expect(board, findsOneWidget);
      expect(inBoard(find.text('Amati')), findsOneWidget);
      expect(inBoard(find.text('2')), findsOneWidget);
      // Titik dua pengantarnya tidak ikut jadi judul.
      expect(inBoard(find.text('Pesan lamanya')), findsOneWidget);
      expect(find.byType(ArticlePicture), findsNothing);
    });

    testWidgets('nama legenda di dalam kartu ucapannya, tanpa foto kecil', (
      tester,
    ) async {
      final a = seed('a-3');
      final said = parseArticleBody(a.body).whereType<ArticleQuote>().single;
      await open(tester, a);
      final box = find.byType(LegendQuote);
      Finder inBox(Finder f) => find.descendant(of: box, matching: f);
      expect(box, findsOneWidget);
      // Dibaca pembaca layar lengkap dengan tanda kutipnya, sekali saja.
      final label = tester
          .getSemantics(inBox(find.text('“${said.text}”')))
          .label;
      expect('“'.allMatches(label), hasLength(1));
      expect(label, contains('“${said.text}”'));
      expect(inBox(find.byType(LegendPortrait)), findsNothing);
      expect(inBox(find.text(a.personName!)), findsOneWidget);
      // Media dan tanggalnya hanya catatan tim.
      expect(find.text(said.from!), findsNothing);
      // Setelah ucapannya. Di bawah kartunya tidak ada nama lagi.
      final name = tester.getRect(inBox(find.text(a.personName!)));
      final words = tester.getRect(inBox(find.text('“${said.text}”')));
      expect(name.top, greaterThan(words.bottom));
      expect(name.left, words.left);
      expect(name.bottom, lessThan(tester.getRect(box).bottom - 12));
      // Setelah papannya, sebelum sumbernya.
      final top = tester.getRect(box).top;
      expect(
        top,
        greaterThanOrEqualTo(tester.getRect(find.byType(TipBoard)).bottom),
      );
      expect(top, lessThan(tester.getRect(find.textContaining('Sumber:')).top));
    });

    testWidgets('tulisan tanpa ucapan asli tidak diberi tanda kutip', (
      tester,
    ) async {
      final a = Article(
        id: 'uji-tips',
        topic: ArticleTopic.mental,
        title: 'Greysia Polii: tenang dulu',
        summary: 'Ringkas',
        body: 'Pembuka.\n\n1. Tarik napas: Pelan-pelan.\n\nPenutup biasa.',
        publishedAt: DateTime(2026, 12, 1),
        personName: 'Greysia Polii',
      );
      await open(tester, a);
      expect(find.byType(LegendQuote), findsNothing);
      expect(find.text('Penutup biasa.'), findsOneWidget);
      // Papannya tetap berjudul walau penulisnya lupa memberi judul.
      expect(find.text(TipBoard.defaultTitle), findsOneWidget);
    });

    testWidgets('kotak biru di setiap artikel selalu berjudul', (tester) async {
      for (final a in seedArticles) {
        await open(tester, a);
        for (final e in find.byType(ArticleBoard).evaluate()) {
          final title = (e.widget as ArticleBoard).title;
          expect(title.trim(), isNotEmpty, reason: a.id);
          expect(find.text(title), findsOneWidget, reason: a.id);
        }
      }
    });

    test('tanggal artikel ditulis lengkap', () {
      expect(articleDate(DateTime(2026, 12, 4)), '4 Desember 2026');
    });

    testWidgets('gambar jenis tetap bisa diperbesar', (tester) async {
      final a = Article(
        id: 'uji-gambar',
        topic: ArticleTopic.sepatu,
        title: 'Sepatu mana yang cocok?',
        summary: 'Ringkas',
        body: 'Isi',
        publishedAt: DateTime(2026, 12, 1),
        coverPath: '/tidak-ada.jpg',
        itemsTitle: 'Bedanya',
        items: const [
          ArticleItem(name: 'Sepatu lari', imagePath: '/lari.jpg'),
          ArticleItem(name: 'Sepatu badminton', imagePath: '/bad.jpg'),
        ],
      );
      await open(tester, a);
      expect(find.text('Bedanya'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Perbesar gambar Sepatu lari'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Perbesar gambar ${a.title}'),
        findsOneWidget,
      );
      // Berfoto: maskotnya tidak ikut.
      expect(find.byType(Mascot), findsNothing);
    });

    for (final (name, second, third) in [
      ('berdampingan', 'Sepatu badminton', null),
      ('kode pendek', '4U', '5U'),
      ('bersusun', 'Sepatu badminton', 'Sepatu tenis'),
    ]) {
      testWidgets('jenis yang gambarnya dihapus tampil tulisannya saja '
          '($name)', (tester) async {
        Article kinds(List<String?> art) => Article(
          id: 'uji-jenis-${art.where((a) => a != null).length}',
          topic: ArticleTopic.raket,
          title: 'Apa bedanya?',
          summary: 'Ringkas',
          body: 'Isi',
          publishedAt: DateTime(2026, 12, 1),
          items: [
            for (final (i, n) in [
              if (second == '4U') '3U' else 'Sepatu lari',
              second,
              ?third,
            ].indexed)
              ArticleItem(
                name: n,
                description: 'Keterangan $n.',
                imagePath: art[i] == null ? null : articleArt(art[i]!),
              ),
          ],
        );
        for (final art in [
          ['3u', null, '5u'],
          [null, null, null],
          ['3u', '4u', '5u'],
        ]) {
          final a = kinds(art);
          await open(tester, a);
          expect(tester.takeException(), isNull);
          expect(
            find.byType(ArticlePicture),
            findsNWidgets(a.items.where((i) => i.imagePath != null).length),
          );
          for (final i in a.items) {
            expect(find.text(i.name), findsOneWidget);
          }
          // Semua namanya mulai sejajar, juga kalau hanya sebagian bergambar.
          if (art.contains(null) && art.nonNulls.isNotEmpty) {
            expect({
              for (final i in a.items) tester.getTopLeft(find.text(i.name)).dx,
            }, hasLength(1));
          }
        }
      });
    }
  });
}
