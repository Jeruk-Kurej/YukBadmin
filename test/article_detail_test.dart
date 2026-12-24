import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/mascot.dart';
import 'package:yukbadmin/features/content/data/content_models.dart';
import 'package:yukbadmin/features/content/data/content_repository.dart';
import 'package:yukbadmin/features/content/state/content_providers.dart';
import 'package:yukbadmin/features/content/widgets/article_body.dart';
import 'package:yukbadmin/features/content/widgets/fact_detail.dart';
import 'package:yukbadmin/features/content/widgets/legend_card.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Halaman isi Tahukah Kamu? dan Tips Legenda.
void main() {
  Article seed(String id) => seedArticles.firstWhere((a) => a.id == id);

  group('Isi artikel', () {
    test('baris 1. 2. 3. jadi langkah bernomor, bukan satu paragraf', () {
      final blocks = parseArticleBody(seed('a-1').body);
      final steps = blocks.whereType<ArticleBullets>().single;
      expect(steps.ordered, isTrue);
      expect(steps.items, hasLength(3));
      expect(steps.items.first.text, startsWith('Di gim pertama'));
      expect(steps.items.last.text, startsWith('Setelah main'));
    });

    test('istilah di langkah bernomor tetap terpisah', () {
      final steps = parseArticleBody(seed('a-6').body)
          .whereType<ArticleBullets>()
          .single;
      expect(steps.items.map((i) => i.term), [
        'Kuda-kuda',
        'Langkah kaki',
        'Bertahan',
        'Serangan dasar',
      ]);
    });

    test('poin dan langkah yang berurutan tetap dua daftar', () {
      final lists = parseArticleBody('- satu\n- dua\n1. Mulai\n2. Selesai')
          .whereType<ArticleBullets>()
          .toList();
      expect(lists.map((l) => l.ordered), [false, true]);
      expect(lists.map((l) => l.items.length), [2, 2]);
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

  group('Daftar jenis', () {
    List<FactItem>? merged(String id) {
      final a = seed(id);
      for (final list in parseArticleBody(a.body).whereType<ArticleBullets>()) {
        final items = mergeFactItems(a.items, list);
        if (items != null) return items;
      }
      return null;
    }

    test(
      'poin yang sama dengan daftar jenis digabung, tidak ditulis dua kali',
      () {
        final u = merged('a-8')!;
        expect(u.map((i) => i.name), ['3U', '4U', '5U']);
        expect(u.first.text, '85–89 gram. Paling berat di antara ketiganya.');
        expect(u[1].text, '80–84 gram.');

        // Penjelasan di isi lebih lengkap, jadi itu yang dipakai. Urutannya
        // tetap urutan daftar jenis.
        final head = merged('a-9')!;
        expect(head.map((i) => i.name), [
          'Head heavy',
          'Even balance',
          'Head light',
        ]);
        expect(head.first.alias, 'kepala berat');
        expect(head.first.text, startsWith('Berat lebih banyak di kepala'));
        expect(head.first.text, contains('Badminton Warehouse'));
        expect(head[1].text, 'Jalan tengah di antara keduanya.');

        expect(merged('a-11')!.map((i) => i.alias), ['towel grip', null]);
      },
    );

    test('poin yang membahas hal lain tidak digabung', () {
      expect(merged('a-10'), isNull);
      expect(merged('a-12'), isNull);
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
            expect(find.text(a.personName!), findsOneWidget, reason: a.id);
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

    testWidgets('jawaban langsung di bawah pertanyaan', (tester) async {
      final a = seed('a-8');
      await open(tester, a);
      final question = tester.getRect(find.text(a.title));
      final answer = tester.getRect(find.text(a.summary));
      expect(find.text('Jawabannya'), findsOneWidget);
      expect(answer.top, greaterThan(question.bottom));
      expect(answer.top - question.bottom, lessThan(140));
      // Berat tiap kelas hanya ditulis sekali.
      expect(find.textContaining('85–89 gram'), findsOneWidget);
    });

    testWidgets('judul yang bukan pertanyaan tidak diberi jawaban', (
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
      expect(find.text('Jawabannya'), findsNothing);
      expect(find.text(a.summary), findsOneWidget);
    });

    testWidgets('langkah latihan legenda tampil satu per satu di papannya', (
      tester,
    ) async {
      await open(tester, seed('a-1'));
      final board = find.byType(PracticeBoard);
      expect(board, findsOneWidget);
      for (final t in ['Cara melatihnya di PB', '1', '2', '3']) {
        expect(
          find.descendant(of: board, matching: find.text(t)),
          findsOneWidget,
          reason: t,
        );
      }
      // Titik dua pengantarnya tidak ikut jadi judul.
      expect(find.text('Cara melatihnya di PB:'), findsNothing);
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
  });
}
