import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/widgets/pull_down.dart';
import 'package:yukbadmin/features/account/help_page.dart';
import 'package:yukbadmin/features/content/widgets/article_body.dart';
import 'package:yukbadmin/features/content/data/article_text.dart';

void main() {
  test('isi artikel dipecah jadi paragraf dan poin berisi istilah', () {
    final blocks = parseArticleBody(
      'Pembuka singkat.\n\n'
      '- Head heavy (kepala berat): berat di kepala.\n'
      '- Even balance: jalan tengah.\n'
      '- Tanpa istilah sama sekali\n\n'
      'Penutup.',
    );
    expect(blocks, hasLength(3));
    expect((blocks[0] as ArticleParagraph).text, 'Pembuka singkat.');
    final items = (blocks[1] as ArticleBullets).items;
    expect(items, hasLength(3));
    expect(items[0].term, 'Head heavy (kepala berat)');
    expect(items[0].text, 'berat di kepala.');
    expect(items[1].term, 'Even balance');
    expect(items[2].term, isNull);
    expect((blocks[2] as ArticleParagraph).text, 'Penutup.');
  });

  testWidgets('poin artikel tampil sebagai daftar, bukan tanda strip', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ArticleBody('Intro.\n\n- Head heavy: berat.')),
      ),
    );
    expect(find.textContaining('- Head heavy'), findsNothing);
    expect(find.text('Head heavy'), findsOneWidget);
    expect(find.textContaining('Berat.'), findsOneWidget);
  });

  testWidgets('Bantuan: membuka pertanyaan lain menutup yang sebelumnya', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: HelpPage())),
    );
    const a1 = 'Buka halaman PB-nya, tekan Gabung';
    const a2 = 'Alasan dari pengurus tertulis di tagihanmu';
    await tester.tap(find.text('Bagaimana cara bergabung ke PB?'));
    await tester.pumpAndSettle();
    expect(find.textContaining(a1), findsOneWidget);

    await tester.tap(find.text('Kenapa bukti transferku ditolak?'));
    await tester.pumpAndSettle();
    expect(find.textContaining(a2), findsOneWidget);
    expect(find.textContaining(a1), findsNothing);
  });

  testWidgets('menu pull-down kolom selebar kolomnya', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: YbPullDown<String>(
              value: 'Surabaya Utara',
              options: const [
                ('Surabaya Timur', 'Surabaya Timur'),
                ('Surabaya Utara', 'Surabaya Utara'),
              ],
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(InkWell).first);
    await tester.pumpAndSettle();
    final item = tester.getSize(find.byType(MenuItemButton).first);
    expect(item.width, 358);
  });
}
