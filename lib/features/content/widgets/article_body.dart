import 'package:flutter/material.dart';

import '../../../app/theme.dart';

/// Satu bagian isi artikel: paragraf biasa, atau daftar poin.
sealed class ArticleBlock {
  const ArticleBlock();
}

class ArticleParagraph extends ArticleBlock {
  const ArticleParagraph(this.text);
  final String text;
}

class ArticleBullets extends ArticleBlock {
  const ArticleBullets(this.items);

  /// Tiap poin: istilah di depan titik dua (kalau ada) dan penjelasannya.
  final List<({String? term, String text})> items;
}

final _bullet = RegExp(r'^\s*[-•*]\s+');

/// Memecah isi artikel menjadi paragraf (dipisah baris kosong) dan daftar
/// poin (baris yang diawali "-", "•", atau "*").
List<ArticleBlock> parseArticleBody(String body) {
  final blocks = <ArticleBlock>[];
  final para = <String>[];
  final bullets = <({String? term, String text})>[];

  void flushPara() {
    if (para.isEmpty) return;
    blocks.add(ArticleParagraph(para.join(' ')));
    para.clear();
  }

  void flushBullets() {
    if (bullets.isEmpty) return;
    blocks.add(ArticleBullets([...bullets]));
    bullets.clear();
  }

  for (final raw in body.replaceAll('\r\n', '\n').split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) {
      flushPara();
      flushBullets();
    } else if (_bullet.hasMatch(line)) {
      flushPara();
      final text = line.replaceFirst(_bullet, '');
      final colon = text.indexOf(': ');
      // Istilah pendek di depan titik dua ditebalkan, misalnya "Head heavy".
      if (colon > 0 && colon <= 60) {
        bullets.add((
          term: text.substring(0, colon),
          text: text.substring(colon + 2),
        ));
      } else {
        bullets.add((term: null, text: text));
      }
    } else {
      flushBullets();
      para.add(line);
    }
  }
  flushPara();
  flushBullets();
  return blocks;
}

/// Isi artikel yang mudah dibaca: paragraf berjarak jelas, daftar poin
/// dengan tanda bulat dan istilah tebal. Teks tetap bisa dipilih.
class ArticleBody extends StatelessWidget {
  const ArticleBody(this.body, {super.key});

  final String body;

  @override
  Widget build(BuildContext context) {
    final style = YbText.body(size: 16).copyWith(height: 1.55);
    final blocks = parseArticleBody(body);
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, b) in blocks.indexed) ...[
            if (i > 0) const SizedBox(height: 16),
            switch (b) {
              ArticleParagraph(:final text) => Text(text, style: style),
              ArticleBullets(:final items) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (j, item) in items.indexed) ...[
                    if (j > 0) const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Tanda poin sejajar baris pertama teks.
                        SizedBox(
                          width: 22,
                          height: 16 * 1.55,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: YbColors.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                if (item.term != null)
                                  TextSpan(
                                    text: '${item.term}: ',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                TextSpan(text: item.text),
                              ],
                            ),
                            style: style,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            },
          ],
        ],
      ),
    );
  }
}
