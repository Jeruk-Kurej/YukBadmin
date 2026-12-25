import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show ybWordWidth;
import '../../../core/widgets/yb_widgets.dart' show YbCard, YbCardLook;
import '../data/article_text.dart';
import '../data/content_models.dart' show ArticleTopic;
import 'article_art.dart';
import 'marked_text.dart';

/// Kotak biru malam di artikel. Selalu berjudul, jadi sebelum dibaca sudah
/// jelas isinya apa.
class ArticleBoard extends StatelessWidget {
  const ArticleBoard({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  static Color get rule => YbColors.onNight.withValues(alpha: 0.14);
  static Color get soft => YbColors.onNight.withValues(alpha: 0.82);

  @override
  Widget build(BuildContext context) => YbCard(
    look: YbCardLook.board,
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: YbText.display(
                size: 21,
                color: YbColors.onNight,
                height: 1.2,
              ),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

/// Satu poin di papan Tips Legenda. Yang tidak punya [image] tampil tanpa
/// gambar, dan tulisannya memakai seluruh lebar papan.
typedef TipPoint = ({String? term, String text, String? image});

/// Papan di Tips Legenda: langkah bernomor, masing-masing dengan judul
/// pendek, satu kalimat, dan gambarnya kalau ada.
class TipBoard extends StatelessWidget {
  const TipBoard({
    super.key,
    required this.tips,
    required this.topic,
    String? title,
  }) : title = title == null || title == '' ? defaultTitle : title;

  static const defaultTitle = 'Coba di lapangan';

  final List<TipPoint> tips;
  final ArticleTopic topic;
  final String title;

  /// Lebar gambarnya, dan yang paling kecil sebelum naik ke atas tulisan.
  static const _art = 112.0;
  static const _smallArt = 88.0;

  static TextStyle get _digit =>
      YbText.score(size: 48, color: YbColors.accent).copyWith(height: 1);
  static TextStyle get _term =>
      YbText.display(size: 18, color: YbColors.onNight, height: 1.2);

  /// Lebar gambar di samping tulisannya, setelah nomor dan kata terpanjang
  /// muat. Null: terlalu sempit, jadi tulisannya turun ke bawah nomor.
  double? _artWidth(BuildContext context, double width) {
    final number = math.max(
      34,
      12 + ybWordWidth(context, ['${tips.length}'], _digit),
    );
    double words(Iterable<TipPoint> tips) => math.max(
      ybWordWidth(context, [for (final t in tips) ?t.term], _term),
      ybWordWidth(context, [
        for (final t in tips) t.text,
      ], YbText.body(size: 15, weight: FontWeight.w700)),
    );
    if (width - 32 - number < words(tips)) return null;
    final pictured = tips.where((t) => hasArticlePicture(t.image));
    if (pictured.isEmpty) return 0;
    final line = 118 * MediaQuery.textScalerOf(context).scale(1);
    final art = width - 30 - number - math.max(line, words(pictured));
    return art < _smallArt ? null : math.min(_art, art);
  }

  @override
  Widget build(BuildContext context) => ArticleBoard(
    title: title,
    child: LayoutBuilder(
      builder: (context, box) {
        final art = _artWidth(context, box.maxWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, tip) in tips.indexed) ...[
              if (i > 0) Container(height: 1, color: ArticleBoard.rule),
              art == null ? _stacked(i + 1, tip) : _beside(i + 1, tip, art),
            ],
            const SizedBox(height: 6),
          ],
        );
      },
    ),
  );

  Widget _picture(TipPoint tip, double width) => ArticlePicture(
    path: tip.image!,
    name: tip.term ?? tip.text,
    topic: topic,
    width: width,
  );

  Widget _beside(int number, TipPoint tip, double art) {
    final pictured = hasArticlePicture(tip.image);
    return Padding(
      padding: pictured
          ? const EdgeInsets.fromLTRB(16, 10, 12, 10)
          : const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Row(
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 34),
                  child: _number(number),
                ),
                Expanded(child: _words(tip)),
              ],
            ),
          ),
          if (pictured) ...[const SizedBox(width: 8), _picture(tip, art - 6)],
        ],
      ),
    );
  }

  /// Layar sempit atau huruf besar: gambarnya naik ke samping nomor, supaya
  /// tulisannya memakai seluruh lebar.
  Widget _stacked(int number, TipPoint tip) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _number(number),
            if (hasArticlePicture(tip.image)) _picture(tip, 104),
          ],
        ),
        const SizedBox(height: 6),
        _words(tip),
      ],
    ),
  );

  Widget _number(int number) => Padding(
    padding: const EdgeInsets.only(right: 12),
    child: Text('$number', style: _digit),
  );

  Widget _words(TipPoint tip) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (tip.term != null) ...[
        const SizedBox(height: 3),
        Text(tip.term!, style: _term),
        const SizedBox(height: 4),
      ] else
        const SizedBox(height: 5),
      if (tip.text.isNotEmpty)
        MarkedText(
          tip.term == null ? tip.text : capitalized(tip.text),
          look: MarkLook.lime,
          style: YbText.body(
            size: 15,
            color: tip.term == null ? YbColors.onNight : ArticleBoard.soft,
          ),
        ),
    ],
  );
}

/// Judul kecil di halaman artikel.
class ArticleTitle extends StatelessWidget {
  const ArticleTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(text, style: YbText.display(size: 20, height: 1.2)),
  );
}

/// Anggapan yang keliru di samping yang benarnya, masing-masing dengan warna
/// dan tandanya sendiri.
class ArticleRightWrong extends StatelessWidget {
  const ArticleRightWrong(this.verdict, {super.key});

  final ArticleVerdict verdict;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final wrong = _side(
        'Keliru',
        verdict.wrong,
        icon: Icons.cancel_rounded,
        color: YbColors.error,
        back: YbColors.errorSoft,
      );
      final right = _side(
        'Benar',
        verdict.right,
        icon: Icons.check_circle_rounded,
        color: YbColors.success,
        back: YbColors.successSoft,
      );
      final half = (box.maxWidth - 10) / 2;
      final words = ybWordWidth(context, [
        verdict.wrong,
        verdict.right,
      ], YbText.body(size: 15.5, weight: FontWeight.w700));
      if (half / scale < 140 || half - 26 < words) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [wrong, const SizedBox(height: 10), right],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: wrong),
            const SizedBox(width: 10),
            Expanded(child: right),
          ],
        ),
      );
    },
  );

  Widget _side(
    String label,
    String text, {
    required IconData icon,
    required Color color,
    required Color back,
  }) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 12, 16),
    decoration: BoxDecoration(
      color: back,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 24, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(label, style: YbText.display(size: 17, color: color)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        MarkedText(
          text,
          look: MarkLook.bold,
          style: YbText.body(size: 15.5, weight: FontWeight.w600),
        ),
      ],
    ),
  );
}

/// Daftar di Tahukah Kamu?: istilahnya di kiri dengan huruf judul,
/// penjelasannya di kanan. Daftar tanpa istilah memakai tanda bulat.
class ArticleList extends StatelessWidget {
  const ArticleList(this.points, {super.key});

  final List<ArticlePoint> points;

  @override
  Widget build(BuildContext context) =>
      points.every((p) => p.term != null) ? _terms() : _bullets(context);

  /// Bagian paling lebar untuk istilahnya.
  static const _side = 0.46;

  static TextStyle get _term =>
      YbText.display(size: 17, color: YbColors.primary, height: 1.25);
  static TextStyle get _text => YbText.body(size: 15.5);

  Widget _terms() => YbCard(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    child: LayoutBuilder(
      builder: (context, box) {
        final side = box.maxWidth * _side;
        final beside =
            ybWordWidth(context, points.map((p) => p.term!), _term) + 14 <=
                side &&
            ybWordWidth(context, points.map((p) => p.text), _text) <=
                box.maxWidth - side;
        return beside ? _table() : _stacked();
      },
    ),
  );

  Widget _table() => Table(
    columnWidths: const {
      0: MinColumnWidth(IntrinsicColumnWidth(), FractionColumnWidth(_side)),
      1: FlexColumnWidth(),
    },
    border: TableBorder(horizontalInside: BorderSide(color: YbColors.line)),
    children: [
      for (final p in points)
        TableRow(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 13, 14, 14),
              child: Text(p.term!, style: _term),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 13, 0, 14),
              child: MarkedText(capitalized(p.text), style: _text),
            ),
          ],
        ),
    ],
  );

  /// Layar sempit atau huruf besar: penjelasannya turun ke bawah istilahnya.
  Widget _stacked() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, p) in points.indexed) ...[
        if (i > 0) Container(height: 1, color: YbColors.line),
        const SizedBox(height: 13),
        Text(p.term!, style: _term),
        const SizedBox(height: 3),
        MarkedText(capitalized(p.text), style: _text),
        const SizedBox(height: 14),
      ],
    ],
  );

  Widget _bullets(BuildContext context) {
    final line = MediaQuery.textScalerOf(context).scale(16) * 1.5;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, p) in points.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Tanda bulatnya sejajar baris pertama teks.
              SizedBox(
                width: 22,
                height: line,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: YbColors.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: MarkedText(
                  p.term == null ? p.text : '**${p.term}:** ${p.text}',
                  style: YbText.body(size: 16, height: 1.5),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
