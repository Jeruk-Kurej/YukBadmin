import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/widgets/mascot.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/content/data/content_models.dart';
import 'package:yukbadmin/features/content/data/fact_gallery.dart';
import 'package:yukbadmin/features/content/data/content_repository.dart'
    show seedArticles;
import 'package:yukbadmin/features/content/state/content_providers.dart';
import 'package:yukbadmin/features/content/widgets/article_card.dart';
import 'package:yukbadmin/features/content/widgets/fact_card.dart';
import 'package:yukbadmin/features/content/widgets/legend_card.dart';
import 'package:yukbadmin/features/content/data/article_text.dart';
import 'package:yukbadmin/features/content/widgets/fact_items.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

void main() {
  group('sumber artikel', () {
    test('kosong boleh, setengah terisi ditolak, harus https', () {
      expect(articleSourceError('', ''), isNull);
      expect(
        articleSourceError('Tempo', ''),
        startsWith('Isi tautan sumbernya'),
      );
      expect(
        articleSourceError('', 'https://a.id'),
        startsWith('Isi nama sumbernya'),
      );
      expect(
        articleSourceError('Tempo', 'tempo.co'),
        startsWith('Tautan harus diawali https://'),
      );
      expect(articleSourceError('Tempo', 'https://tempo.co/x'), isNull);
    });
  });

  group('tahukah kamu', () {
    final fact = Article(
      id: 'a-20',
      topic: ArticleTopic.raket,
      title: 'Macam-macam keseimbangan raket',
      summary: 'Ringkasan',
      body: 'Isi',
      publishedAt: DateTime(2026, 12, 10),
      coverPath: 'https://contoh.id/sampul.png',
      itemsTitle: 'Macam-macam raket',
      items: const [
        ArticleItem(
          name: 'Head heavy',
          description: 'Berat di kepala.',
          imagePath: 'https://contoh.id/hh.png',
        ),
        ArticleItem(name: 'Even balance'),
      ],
    );

    test('item artikel tersimpan di cache dan baris server', () {
      final fromJson = articleFromJson(articleToJson(fact));
      expect(fromJson.coverPath, 'https://contoh.id/sampul.png');
      expect(fromJson.itemsTitle, 'Macam-macam raket');
      expect(fromJson.items.map((i) => i.name), ['Head heavy', 'Even balance']);
      expect(fromJson.items.first.imagePath, 'https://contoh.id/hh.png');
      expect(fromJson.items.last.imagePath, isNull);
      final row = articleToRow(fact);
      expect(row['cover_url'], 'https://contoh.id/sampul.png');
      final fromRow = articleFromRow({
        ...row,
        'id': 'x',
        'published_at': '2026-12-10T00:00:00Z',
      });
      expect(fromRow.items.first.description, 'Berat di kepala.');
      expect(fromRow.items.first.imagePath, 'https://contoh.id/hh.png');
      expect(fromRow.hasCover, isTrue);
      // Yang sengaja tanpa gambar dicatat kosong, bukan "belum dipilih".
      expect((row['items']! as List).last, containsPair('image_url', ''));
      expect(fromRow.items.last.imagePath, isNull);
    });

    test('artikel lama tanpa items terbaca kosong', () {
      final old = articleFromRow({
        'id': 'x',
        'topic': 'raket',
        'title': 'Judul',
        'summary': 'Ringkas',
        'body': 'Isi',
        'published_at': '2026-12-10T00:00:00Z',
      });
      expect(old.items, isEmpty);
      expect(old.coverPath, isNull);
      final cached = articleFromJson({
        'id': 'a-1',
        'topic': 'raket',
        'title': 'Judul',
        'summary': 'Ringkas',
        'body': 'Isi',
        'publishedAt': '2026-12-10T00:00:00.000',
      });
      expect(cached.items, isEmpty);
    });

    test('topik baru milik Tahukah Kamu?', () {
      expect(
        ArticleTopic.of(ArticleKind.edukasi),
        containsAll([
          ArticleTopic.aturan,
          ArticleTopic.skor,
          ArticleTopic.lapangan,
        ]),
      );
      expect(ArticleKind.edukasi.label, 'Tahukah Kamu?');
    });

    test('baris server yang rusak dilewati, bukan menggagalkan semua', () {
      Map<String, dynamic> row(String id, String topic, [Object? items]) => {
        'id': id,
        'topic': topic,
        'title': 'Judul',
        'summary': 'Ringkas',
        'body': 'Isi',
        'published_at': '2026-12-10T00:00:00Z',
        'items': ?items,
      };
      final list = articlesFromRows([
        row('a', 'raket', [
          {'name': 'Head heavy'},
          {'description': 'tanpa nama'},
          'bukan objek',
        ]),
        row('b', 'topik_dari_versi_baru'),
        row('c', 'aturan'),
      ]);
      expect(list.map((a) => a.id), ['a', 'c']);
      expect(list.first.items.map((i) => i.name), ['Head heavy']);
    });

    test('label jenis dalam kalimat', () {
      expect(ArticleKind.tips.phrase, 'tips legenda');
      expect(ArticleKind.edukasi.phrase, 'artikel Tahukah Kamu?');
    });

    test('judul poin dan nama jenis wajib', () {
      expect(
        articleItemError(ArticleKind.tips, '  '),
        startsWith('Isi judul poinnya'),
      );
      expect(
        articleItemError(ArticleKind.edukasi, '  '),
        startsWith('Isi nama jenisnya'),
      );
      expect(articleItemError(ArticleKind.edukasi, 'Head heavy'), isNull);
      expect(maxArticleItems, 8);
    });

    test('gambar galeri hanya untuk Tahukah Kamu?, di tips dikosongkan', () {
      Article read(String topic) => articleFromRow({
        'id': 'x',
        'topic': topic,
        'title': 'Judul',
        'summary': 'Ringkas',
        'body': 'Isi',
        'published_at': '2026-12-10T00:00:00Z',
        'items': [
          {'name': 'A', 'image_url': 'gambar:3u'},
          {'name': 'B', 'image_url': 'https://contoh.id/b.jpg'},
        ],
      });
      List<String?> images(Article a) => [for (final i in a.items) i.imagePath];
      expect(images(read('mental')), [null, 'https://contoh.id/b.jpg']);
      expect(images(read('raket')), ['gambar:3u', 'https://contoh.id/b.jpg']);
      // Juga yang tersimpan di HP dari versi app sebelumnya.
      final json = articleToJson(read('raket'));
      expect(images(articleFromJson({...json, 'topic': 'mental'})), [
        null,
        'https://contoh.id/b.jpg',
      ]);
    });

    test('isi folder galeri jadi pilihan gambar', () {
      const files = [
        'kendur.webp',
        '.emptyFolderPlaceholder',
        'Net.PNG',
        '3u.webp',
        'catatan.txt',
      ];
      expect(galleryNames(files), ['3u', 'Net.PNG', 'kendur']);
      expect(galleryNames(files).map(galleryFile), [
        '3u.webp',
        'Net.PNG',
        'kendur.webp',
      ]);
      expect(galleryLabel('kepala-berat'), 'Kepala berat');
      expect(galleryLabel('Net.PNG'), 'Net');
    });

    test('gambar galeri dibedakan dari foto', () {
      expect(articleArt('amati'), 'gambar:amati');
      expect(articleArtName('gambar:amati'), 'amati');
      expect(articleArtName('https://contoh.id/gambar:amati.jpg'), isNull);
      expect(articleArtName('/hp/foto.jpg'), isNull);
      expect(articleArtName(null), isNull);
    });
  });

  group('tips legenda', () {
    final legend = Article(
      id: 'a-9',
      topic: ArticleTopic.mental,
      title: 'Susy Susanti: baca lawan sendiri',
      summary: 'Ringkasan',
      body: 'Isi',
      publishedAt: DateTime(2026, 12, 10),
      personName: 'Susy Susanti',
      personRole: 'Emas Olimpiade Barcelona 1992',
      photoPath: 'https://contoh.id/susy.jpg',
      photoCredit: 'Foto: PBSI',
    );

    test('data legenda tersimpan di cache dan baris server', () {
      final fromJson = articleFromJson(articleToJson(legend));
      expect(fromJson.personName, 'Susy Susanti');
      expect(fromJson.personRole, 'Emas Olimpiade Barcelona 1992');
      expect(fromJson.photoPath, 'https://contoh.id/susy.jpg');
      expect(fromJson.photoCredit, 'Foto: PBSI');
      final row = articleToRow(legend);
      expect(row['photo_url'], 'https://contoh.id/susy.jpg');
      final fromRow = articleFromRow({
        ...row,
        'id': 'x',
        'published_at': '2026-12-10T00:00:00Z',
      });
      expect(fromRow.isLegend, isTrue);
      expect(fromRow.photoCredit, 'Foto: PBSI');
    });

    for (final scale in [1.0, 1.3]) {
      testWidgets(
        'pita nama sejajar walau panjang teksnya beda (teks $scale)',
        (tester) async {
          Article card(String name, String title, String? role) => Article(
            id: name,
            topic: ArticleTopic.mental,
            title: '$name: $title',
            summary: 'Ringkasan',
            body: 'Isi',
            publishedAt: DateTime(2026, 12, 10),
            personName: name,
            personRole: role,
          );
          final cards = [
            card(
              'Viktor Axelsen',
              'kerja keras, tapi tetap bersenang-senang',
              'Emas Olimpiade Tokyo 2020 dan Paris 2024',
            ),
            card('Greysia Polii', 'mental dulu', 'Emas Tokyo 2020'),
            card('Tanpa Prestasi', 'main saja', null),
            card(
              'Nama Pemain yang Panjang Sekali Sampai Terpotong',
              'judul yang sangat panjang sampai butuh lebih dari dua baris di '
                  'kartu',
              'Emas Olimpiade, Juara Dunia, Juara All England, Piala Thomas, '
                  'Piala Sudirman',
            ),
          ];
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: Wrap(
                      children: [
                        for (final a in cards)
                          LegendTipCard(article: a, width: 200),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          final boxes = [
            for (final a in cards)
              (
                card: tester.getRect(
                  find.ancestor(
                    of: find.text(a.personName!),
                    matching: find.byType(LegendTipCard),
                  ),
                ),
                ribbon: tester.getRect(
                  find
                      .ancestor(
                        of: find.text(a.personName!),
                        matching: find.byType(LegendName),
                      )
                      .first,
                ),
              ),
          ];
          for (final b in boxes) {
            expect(b.card.height, boxes.first.card.height);
            expect(
              b.ribbon.top - b.card.top,
              closeTo(boxes.first.ribbon.top - boxes.first.card.top, 0.01),
            );
            expect(b.ribbon.height, closeTo(boxes.first.ribbon.height, 0.01));
          }
        },
      );
    }

    test('kutipan kartu tanpa nama di depan, huruf besar', () {
      expect(legendQuote(legend), 'Baca lawan sendiri');
    });

    test('prestasi di kartu paling banyak dua', () {
      expect(legendFeats(null), '');
      expect(
        legendFeats('Emas Olimpiade Tokyo 2020 dan Paris 2024'),
        'Emas Olimpiade Tokyo 2020 dan Paris 2024',
      );
      expect(
        legendFeats('Emas Olimpiade 1992, Juara Dunia 1993, Piala Uber 1994'),
        'Emas Olimpiade 1992, Juara Dunia 1993',
      );
    });

    test('foto butuh nama legenda dan asal foto', () {
      expect(articlePersonError(name: '', photoPath: null, credit: ''), isNull);
      expect(
        articlePersonError(name: '', photoPath: 'a.jpg', credit: 'Foto: X'),
        startsWith('Isi nama legenda'),
      );
      expect(
        articlePersonError(name: 'Susy', photoPath: 'a.jpg', credit: ' '),
        startsWith('Isi asal fotonya'),
      );
      expect(
        articlePersonError(name: 'Susy', photoPath: 'a.jpg', credit: 'PBSI'),
        isNull,
      );
    });

    test('tips contoh menyebut legenda dan prestasinya', () {
      final tips = seedArticles.where((a) => a.kind == ArticleKind.tips);
      expect(tips.every((a) => a.isLegend && a.personRole != null), isTrue);
    });
  });

  group('artikel lokal', () {
    ProviderContainer make(LocalStore store) {
      final c = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      return c;
    }

    Article draft() => Article(
      id: '',
      topic: ArticleTopic.mental,
      title: 'Fokus satu poin',
      summary: 'Ringkasan',
      body: 'Isi',
      publishedAt: DateTime(2026, 12, 10),
    );

    test('isi contoh punya tips dan edukasi', () async {
      final c = make(MemoryLocalStore());
      await c.read(articlesProvider.future);
      expect(
        c.read(visibleArticlesProvider(ArticleKind.tips)).value!.length,
        greaterThanOrEqualTo(3),
      );
      expect(
        c.read(visibleArticlesProvider(ArticleKind.edukasi)).value!.length,
        greaterThanOrEqualTo(3),
      );
    });

    test('artikel baru tersimpan di perangkat', () async {
      final store = MemoryLocalStore();
      final c = make(store);
      await c.read(articlesProvider.future);
      final saved = await c.read(articlesProvider.notifier).save(draft());
      expect(saved.id, isNotEmpty);

      final again = make(store);
      final list = await again.read(articlesProvider.future);
      expect(list.where((a) => a.title == 'Fokus satu poin'), hasLength(1));
      // Terbaru tampil paling atas.
      expect(
        again.read(visibleArticlesProvider(ArticleKind.tips)).value!.first.id,
        saved.id,
      );
    });

    test('diturunkan tidak tampil, tayangkan lagi kembali', () async {
      final c = make(MemoryLocalStore());
      final first = (await c.read(articlesProvider.future)).first;
      await c.read(articlesProvider.notifier).setHidden(first.id, true);
      expect(
        c.read(visibleArticlesProvider(first.kind)).value!.map((a) => a.id),
        isNot(contains(first.id)),
      );
      // Tetap ada untuk admin.
      expect(c.read(articleByIdProvider(first.id)).value!.hidden, isTrue);
      await c.read(articlesProvider.notifier).setHidden(first.id, false);
      expect(
        c.read(visibleArticlesProvider(first.kind)).value!.map((a) => a.id),
        contains(first.id),
      );
    });

    test('hapus menghilangkan artikel', () async {
      final c = make(MemoryLocalStore());
      final first = (await c.read(articlesProvider.future)).first;
      await c.read(articlesProvider.notifier).remove(first.id);
      expect(c.read(articleByIdProvider(first.id)).value, isNull);
    });

    test('cache rusak kembali ke isi contoh', () async {
      final c = make(MemoryLocalStore({CacheKeys.articles: '{rusak'}));
      final list = await c.read(articlesProvider.future);
      expect(list, isNotEmpty);
    });
  });

  group('Tips dan Edukasi untuk pemain', () {
    Future<ProviderContainer> start(
      WidgetTester tester, {
      Size size = const Size(390, 844),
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

    Finder section(String title) => find.widgetWithText(YbSectionTitle, title);

    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('Beranda: seksi Tips dan Edukasi, Lihat semua, buka artikel', (
      tester,
    ) async {
      final c = await start(tester);
      expect(section('Tips Legenda'), findsOneWidget);
      expect(section('Tahukah Kamu?'), findsOneWidget);

      await tapVisible(
        tester,
        find.descendant(
          of: section('Tips Legenda'),
          matching: find.text('Lihat semua'),
        ),
      );
      // Setelah push, lokasi router tetap Beranda; cek isi layarnya.
      expect(section('Tips Legenda'), findsNothing);
      final tips = c.read(visibleArticlesProvider(ArticleKind.tips)).value!;
      // Yang pertama selebar halaman, dua berikutnya berdampingan.
      final quote = find.text(legendQuote(tips.first));
      expect(quote, findsOneWidget);
      expect(find.byType(LegendTipCard), findsWidgets);
      expect(find.text('Semua'), findsOneWidget);
      if (tips.length > 2) {
        Rect card(int i) => tester.getRect(
          find.ancestor(
            of: find.text(legendQuote(tips[i])),
            matching: find.byType(LegendTipCard),
          ),
        );
        expect(card(1).top, greaterThan(card(0).bottom));
        expect(card(2).top, card(1).top);
        expect(card(2).left, greaterThan(card(1).right));
      }

      await tester.tap(quote);
      await tester.pumpAndSettle();
      final firstPara =
          (parseArticleBody(tips.first.body).first as ArticleParagraph).text;
      // Tanda sorotnya jadi warna, bukan bintang yang ikut terbaca.
      expect(find.text(firstPara.replaceAll('**', '')), findsOneWidget);
      expect(find.byTooltip('Kembali'), findsOneWidget);
    });

    testWidgets('Tips Legenda berfoto di Beranda dan detail', (tester) async {
      final c = await start(tester);
      await tester.scrollUntilVisible(
        section('Tips Legenda'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(LegendTipCard), findsWidgets);
      final tip = c
          .read(visibleArticlesProvider(ArticleKind.tips))
          .value!
          .first;
      c.read(routerProvider).push('/artikel/${tip.id}');
      await tester.pumpAndSettle();
      expect(find.byType(LegendHero), findsOneWidget);
      expect(find.text(tip.personRole!), findsOneWidget);
    });

    testWidgets('satu Tahukah Kamu? di dasar Perlengkapan', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).go('/perlengkapan');
      await tester.pumpAndSettle();
      // Gulir sampai dasar daftar produk.
      for (var i = 0; i < 8; i++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
        await tester.pumpAndSettle();
      }
      expect(section('Tahukah Kamu?'), findsOneWidget);
      expect(find.byType(FactCard), findsOneWidget);
    });

    Future<Article> saveFact(ProviderContainer c) => c
        .read(articlesProvider.notifier)
        .save(
          Article(
            id: '',
            topic: ArticleTopic.raket,
            title: 'Macam-macam keseimbangan raket',
            summary: 'Tiga jenis keseimbangan.',
            body: 'Isi',
            publishedAt: DateTime(2026, 12, 30),
            itemsTitle: 'Macam-macam raket',
            items: const [
              ArticleItem(name: 'Head heavy', description: 'Berat di kepala.'),
              ArticleItem(name: 'Even balance'),
            ],
          ),
        );

    testWidgets('Tahukah Kamu? tampil sebagai kartu di Beranda', (
      tester,
    ) async {
      await start(tester);
      await tester.scrollUntilVisible(
        section('Tahukah Kamu?'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(FactCard), findsWidgets);
    });

    for (final (size, scale) in [
      (const Size(390, 3000), 1.0),
      (const Size(320, 6000), 1.3),
    ]) {
      testWidgets('daftar Tahukah Kamu? satu bentuk kartu '
          '(teks $scale)', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final c = await start(tester, size: size);
        await c
            .read(articlesProvider.notifier)
            .save(
              Article(
                id: '',
                topic: ArticleTopic.lapangan,
                title:
                    'Kenapa garis lapangan ganda lebih lebar daripada garis '
                    'lapangan tunggal di badminton?',
                summary: 'Ringkas',
                body: 'Isi',
                publishedAt: DateTime(2026, 1, 1),
                coverPath: '/tidak-ada.jpg',
              ),
            );
        c.read(routerProvider).push('/artikel?jenis=edukasi');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final all = c.read(visibleArticlesProvider(ArticleKind.edukasi)).value!;
        // Semua kartu satu bentuk: foto atau ikon topik, tanpa maskot.
        expect(find.byType(Mascot), findsNothing);
        expect(find.byType(FactCard), findsNWidgets(all.length));
        expect(find.text('Lihat jawabannya'), findsNWidgets(all.length));
        for (final a in all) {
          final card = find.ancestor(
            of: find.text(a.title),
            matching: find.byType(FactCard),
          );
          expect(card, findsOneWidget, reason: a.title);
          // Topiknya cukup dibacakan pembaca layar; di layar sudah ada tabnya.
          expect(
            find.bySemanticsLabel(
              'Tahukah kamu: ${a.title}. Topik ${a.topic.label}',
            ),
            findsOneWidget,
            reason: a.title,
          );
        }
      });
    }

    test('foto kartu: sampul, lalu gambar jenis pertama yang ada', () {
      Article fact({String? cover, List<String?> images = const []}) => Article(
        id: 'x',
        topic: ArticleTopic.raket,
        title: 'Uji?',
        summary: '',
        body: '',
        publishedAt: DateTime(2026),
        coverPath: cover,
        items: [for (final i in images) ArticleItem(name: 'a', imagePath: i)],
      );
      expect(fact(cover: 'c', images: ['i']).cardPhoto, 'c');
      expect(fact(cover: '', images: [null, '', 'i']).cardPhoto, 'i');
      expect(fact(images: [null]).cardPhoto, isNull);
      // Kartunya memakai foto asli, bukan gambar galeri.
      expect(fact(images: [articleArt('3u')]).cardPhoto, isNull);
      expect(fact(images: [articleArt('3u'), 'i']).cardPhoto, 'i');
    });

    testWidgets('kartu di daftar Tahukah Kamu? membuka artikelnya', (
      tester,
    ) async {
      final c = await start(tester);
      c.read(routerProvider).push('/artikel?jenis=edukasi');
      await tester.pumpAndSettle();
      final card = find.byType(FactCard).first;
      final a = tester.widget<FactCard>(card).article;
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.byType(FactCard), findsNothing);
      expect(find.text(a.title), findsOneWidget);
    });

    testWidgets('detail menampilkan daftar jenis', (tester) async {
      final c = await start(tester);
      final a = await saveFact(c);
      c.read(routerProvider).push('/artikel/${a.id}');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Even balance'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Macam-macam raket'), findsOneWidget);
      expect(find.text('Head heavy'), findsOneWidget);
      expect(find.text('Berat di kepala.'), findsOneWidget);
      expect(find.byType(FactItems), findsOneWidget);
    });

    testWidgets('Perlengkapan hanya topik perlengkapan', (tester) async {
      final c = await start(tester);
      for (final a in c.read(articlesProvider).value!) {
        if (a.kind == ArticleKind.edukasi) {
          await c.read(articlesProvider.notifier).remove(a.id);
        }
      }
      await c
          .read(articlesProvider.notifier)
          .save(
            Article(
              id: '',
              topic: ArticleTopic.aturan,
              title: 'Servis harus di bawah pinggang',
              summary: 'Ringkas',
              body: 'Isi',
              publishedAt: DateTime(2026, 12, 1),
            ),
          );
      c.read(routerProvider).go('/perlengkapan');
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(find.text('Servis harus di bawah pinggang'), findsNothing);
      expect(section('Tahukah Kamu?'), findsNothing);
    });

    testWidgets(
      'artikel diturunkan hilang dari Beranda dan tidak bisa dibuka',
      (tester) async {
        final c = await start(tester);
        final first = c
            .read(visibleArticlesProvider(ArticleKind.tips))
            .value!
            .first;
        await c.read(articlesProvider.notifier).setHidden(first.id, true);
        await tester.pumpAndSettle();
        expect(find.text(first.title), findsNothing);

        c.read(routerProvider).push('/artikel/${first.id}');
        await tester.pumpAndSettle();
        expect(find.text('Artikel ini sudah tidak tersedia'), findsOneWidget);
      },
    );

    testWidgets('semua tips diturunkan: seksi hilang, daftar kosong', (
      tester,
    ) async {
      final c = await start(tester);
      for (final a
          in c.read(visibleArticlesProvider(ArticleKind.tips)).value!) {
        await c.read(articlesProvider.notifier).setHidden(a.id, true);
      }
      await tester.pumpAndSettle();
      expect(section('Tips Legenda'), findsNothing);
      expect(section('Tahukah Kamu?'), findsOneWidget);

      c.read(routerProvider).push('/artikel?jenis=tips');
      await tester.pumpAndSettle();
      expect(find.text('Belum ada tips legenda'), findsOneWidget);

      for (final a
          in c.read(visibleArticlesProvider(ArticleKind.edukasi)).value!) {
        await c.read(articlesProvider.notifier).setHidden(a.id, true);
      }
      c.read(routerProvider).push('/artikel?jenis=edukasi');
      await tester.pumpAndSettle();
      expect(find.text('Belum ada artikel Tahukah Kamu?'), findsOneWidget);
    });

    testWidgets('saring topik tanpa hasil menawarkan Lihat semua', (
      tester,
    ) async {
      final c = await start(tester);
      for (final a in c.read(articlesProvider).value!) {
        if (a.topic == ArticleTopic.kok) {
          await c.read(articlesProvider.notifier).remove(a.id);
        }
      }
      c.read(routerProvider).push('/artikel?jenis=edukasi');
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Shuttlecock'));
      expect(find.text('Belum ada artikel shuttlecock'), findsOneWidget);
      await tester.tap(find.text('Lihat semua'));
      await tester.pumpAndSettle();
      expect(find.byType(ArticleCard), findsWidgets);
    });

    testWidgets('layar kecil dan teks besar: Beranda, daftar, dan artikel', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      c.read(routerProvider).push('/artikel?jenis=edukasi');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      c.read(routerProvider).push('/artikel?jenis=tips');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Layar sempit dan huruf besar: satu kolom selebar layar.
      expect(
        tester.getSize(find.byType(LegendTipCard).first).width,
        greaterThan(250),
      );
      final tip = c
          .read(visibleArticlesProvider(ArticleKind.tips))
          .value!
          .first;
      c.read(routerProvider).push('/artikel/${tip.id}');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final a = await saveFact(c);
      c.read(routerProvider).push('/artikel/${a.id}');
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
