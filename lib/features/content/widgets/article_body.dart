import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../data/article_text.dart';
import '../data/content_models.dart' show Article;
import 'article_blocks.dart';
import 'fact_items.dart' show FactItems;
import 'legend_quote.dart';
import 'marked_text.dart';

/// Isi artikel, disusun supaya intinya langsung ketemu: kalimat pembuka yang
/// besar, papan bernomor (Tips Legenda) atau daftar istilah (Tahukah Kamu?),
/// kotak keliru dan benar, lalu ucapan aslinya. Papan dan ucapannya selebar
/// layar, selebihnya berjarak 20 dari tepi. Teksnya bisa dipilih.
class ArticleBody extends StatelessWidget {
  const ArticleBody(this.body, {super.key, this.legend, this.replace});

  final String body;

  /// Artikel Tips Legenda pemilik isi ini: poin-poinnya tampil di [TipBoard],
  /// dan ucapan aslinya di kartu bernama legendanya ([LegendQuote]).
  final Article? legend;

  /// Pengganti sebuah daftar, misalnya dengan papan jenisnya. Null: daftar itu
  /// tampil seperti biasa.
  final Widget? Function(ArticleBullets list)? replace;

  /// Kata pembuka yang ditebalkan, misalnya "Fakta kecil:".
  static final _opening = RegExp(r'^Fakta[^.,:]{0,40}:(?=\s)');

  /// Kalimat pembuka yang lebih panjang dari ini tampil sebagai paragraf
  /// biasa.
  static const _shortest = 150;

  @override
  Widget build(BuildContext context) {
    final parts = legend == null ? _facts() : _tips(legend!);
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, part) in parts.indexed) ...[
            if (i > 0) SizedBox(height: _gap(parts[i - 1], part)),
            if (_wide(part))
              part
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: part,
              ),
          ],
        ],
      ),
    );
  }

  /// Bagian yang latarnya selebar layar.
  static bool _wide(Widget part) =>
      part is TipBoard || part is LegendQuote || part is FactItems;

  /// Judul menempel ke isinya dan menjauh dari bagian sebelumnya. Dua bagian
  /// selebar layar saling menempel.
  static double _gap(Widget above, Widget below) => switch ((above, below)) {
    _ when _wide(above) && _wide(below) => 0,
    (ArticleTitle(), _) => 6,
    (_, ArticleTitle()) => 22,
    (MarkedText(), MarkedText()) => 14,
    _ => 22,
  };

  List<Widget> _tips(Article legend) {
    final blocks = parseArticleBody(body);
    final parts = <Widget>[];
    TipBoard board(List<TipPoint> tips, String? title) =>
        TipBoard(tips: tips, topic: legend.topic, title: title?.trim());
    String? title;
    for (final (i, block) in blocks.indexed) {
      final listNext = i + 1 < blocks.length && blocks[i + 1] is ArticleBullets;
      switch (block) {
        case ArticleHeading(:final text) when listNext:
          title = text;
        case ArticleParagraph(:final text):
          final (:before, :lead) = listNext
              ? articleLead(text)
              : (before: text, lead: null);
          title = lead;
          if (before != null) {
            parts.add(_paragraph(before, opening: parts.isEmpty));
          }
        case ArticleBullets(:final items):
          // Tulisan lama menaruh poinnya di isi, tanpa gambar.
          parts.add(
            board([
              for (final p in items) (term: p.term, text: p.text, image: null),
            ], title),
          );
          title = null;
        case final ArticleQuote quote:
          parts.add(LegendQuote(article: legend, quote: quote));
        default:
          parts.addAll(_common(block));
      }
    }
    if (legend.items.isNotEmpty) {
      // Poinnya langsung setelah kalimat pembuka.
      final opened = blocks.firstOrNull is ArticleParagraph;
      parts.insert(
        opened ? math.min(1, parts.length) : 0,
        board([
          for (final i in legend.items)
            (term: i.name, text: i.description ?? '', image: i.imagePath),
        ], legend.itemsTitle),
      );
    }
    return parts;
  }

  List<Widget> _facts() => [
    for (final block in parseArticleBody(body))
      ...switch (block) {
        final ArticleBullets list => [
          replace?.call(list) ?? ArticleList(list.items),
        ],
        _ => _common(block),
      },
  ];

  List<Widget> _common(ArticleBlock block) => switch (block) {
    ArticleParagraph(:final text) => [_paragraph(text)],
    ArticleHeading(:final text) => [ArticleTitle(text)],
    ArticleBullets(:final items) => [ArticleList(items)],
    ArticleVerdict() => [
      const ArticleTitle('Yang sering keliru'),
      ArticleRightWrong(block),
    ],
    ArticleQuote(:final text) => [
      Text('“$text”', style: YbText.display(size: 22, height: 1.3)),
    ],
    ArticleNote(:final text) => [
      Text(text, style: YbText.body(size: 13, color: YbColors.muted)),
    ],
  };

  Widget _paragraph(String text, {bool opening = false}) {
    if (opening && text.length <= _shortest) {
      return MarkedText(text, style: YbText.body(size: 18, height: 1.5));
    }
    final word = _opening.stringMatch(text);
    return MarkedText(
      word == null ? text : '**$word**${text.substring(word.length)}',
      style: YbText.body(size: 16, height: 1.5),
    );
  }
}
