import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart' show YbCard, YbCardLook;

/// Satu bagian isi artikel: paragraf biasa, atau daftar poin.
sealed class ArticleBlock {
  const ArticleBlock();
}

class ArticleParagraph extends ArticleBlock {
  const ArticleParagraph(this.text);
  final String text;
}

/// Satu poin: istilah di depan titik dua (kalau ada) dan penjelasannya.
typedef ArticlePoint = ({String? term, String text});

class ArticleBullets extends ArticleBlock {
  const ArticleBullets(this.items, {this.ordered = false});

  final List<ArticlePoint> items;

  /// Langkah bernomor ("1. ", "2. "), bukan poin lepas.
  final bool ordered;
}

final _bullet = RegExp(r'^[-•*]\s+');
final _step = RegExp(r'^(\d{1,2})[.)]\s+');

/// Memecah isi artikel menjadi paragraf (dipisah baris kosong), daftar poin
/// (baris yang diawali "-", "•", atau "*"), dan langkah bernomor (diawali
/// "1. ", "2. ", dan seterusnya).
List<ArticleBlock> parseArticleBody(String body) {
  final blocks = <ArticleBlock>[];
  final para = <String>[];
  final points = <ArticlePoint>[];
  var ordered = false;

  void flushPara() {
    if (para.isEmpty) return;
    blocks.add(ArticleParagraph(para.join(' ')));
    para.clear();
  }

  void flushPoints() {
    if (points.isEmpty) return;
    blocks.add(ArticleBullets([...points], ordered: ordered));
    points.clear();
  }

  void addPoint(String text, {required bool step}) {
    flushPara();
    if (step != ordered) flushPoints();
    ordered = step;
    final colon = text.indexOf(': ');
    // Istilah pendek di depan titik dua ditebalkan, misalnya "Head heavy".
    points.add(
      colon > 0 && colon <= 60
          ? (term: text.substring(0, colon), text: text.substring(colon + 2))
          : (term: null, text: text),
    );
  }

  for (final raw in body.replaceAll('\r\n', '\n').split('\n')) {
    final line = raw.trim();
    final step = _step.firstMatch(line);
    // Langkah selalu mulai dari 1 dan berurutan. Angka lain di awal baris
    // hanyalah kalimat biasa.
    final next = ordered && points.isNotEmpty ? points.length + 1 : 1;
    if (line.isEmpty) {
      flushPara();
      flushPoints();
    } else if (_bullet.hasMatch(line)) {
      addPoint(line.replaceFirst(_bullet, ''), step: false);
    } else if (step != null && int.parse(step[1]!) == next) {
      addPoint(line.substring(step.end), step: true);
    } else {
      flushPoints();
      para.add(line);
    }
  }
  flushPara();
  flushPoints();
  return blocks;
}

/// Kalimat terakhir paragraf yang mengantar sebuah daftar ("Cara melatihnya
/// di PB:"), tanpa titik duanya. Sisanya tetap paragraf.
({String? before, String? lead}) articleLead(String paragraph) {
  final text = paragraph.trim();
  if (!text.endsWith(':')) return (before: text, lead: null);
  final cut = text.lastIndexOf(RegExp(r'[.!?]\s'));
  return (
    before: cut < 0 ? null : text.substring(0, cut + 1),
    lead: text.substring(cut + 1, text.length - 1).trim(),
  );
}

/// Huruf pertama dibesarkan, untuk penjelasan yang di isinya menyambung
/// istilah ("Head heavy: berat di kepala").
String capitalized(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// Isi artikel yang mudah dibaca: paragraf berjarak jelas dan daftar poin
/// dengan istilah tebal. Teksnya bisa dipilih.
class ArticleBody extends StatelessWidget {
  const ArticleBody(
    this.body, {
    super.key,
    this.practice = false,
    this.replace,
  });

  final String body;

  /// Daftar poin dan langkahnya tampil di [PracticeBoard] (Tips Legenda).
  final bool practice;

  /// Pengganti sebuah daftar, misalnya dengan papan jenisnya. Null: daftar itu
  /// tampil seperti biasa.
  final Widget? Function(ArticleBullets list)? replace;

  /// Kata pembuka yang ditebalkan, misalnya "Fakta kecil:".
  static final _opening = RegExp(r'^Fakta[^.,:]{0,40}:\s');

  @override
  Widget build(BuildContext context) {
    final style = YbText.body(size: 16).copyWith(height: 1.55);
    final blocks = parseArticleBody(body);
    final parts = <Widget>[];
    for (final (i, block) in blocks.indexed) {
      switch (block) {
        case ArticleParagraph(:final text):
          final introduces =
              practice &&
              i + 1 < blocks.length &&
              blocks[i + 1] is ArticleBullets;
          final shown = introduces ? articleLead(text).before : text;
          if (shown != null) parts.add(_paragraph(shown, style));
        case final ArticleBullets list:
          final before = i == 0 ? null : blocks[i - 1];
          parts.add(
            replace?.call(list) ??
                (practice
                    ? PracticeBoard(
                        list: list,
                        title: before is ArticleParagraph
                            ? articleLead(before.text).lead
                            : null,
                      )
                    : _PlainList(list: list, style: style)),
          );
      }
    }
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, part) in parts.indexed) ...[
            // Papan butuh ruang lebih lega daripada antarparagraf.
            if (i > 0)
              SizedBox(height: part is Text && parts[i - 1] is Text ? 16 : 20),
            part,
          ],
        ],
      ),
    );
  }

  Widget _paragraph(String text, TextStyle style) {
    final opening = _opening.stringMatch(text);
    if (opening == null) return Text(text, style: style);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: opening,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          TextSpan(text: text.substring(opening.length)),
        ],
      ),
      style: style,
    );
  }
}

/// Daftar biasa: tanda bulat atau nomor, dengan istilah tebal.
class _PlainList extends StatelessWidget {
  const _PlainList({required this.list, required this.style});

  final ArticleBullets list;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final line = MediaQuery.textScalerOf(context).scale(16) * 1.55;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, item) in list.items.indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Tanda poin sejajar baris pertama teks.
              SizedBox(
                width: list.ordered ? line : 22,
                height: line,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: list.ordered
                      ? Text(
                          '${i + 1}.',
                          style: style.copyWith(
                            fontWeight: FontWeight.w700,
                            color: YbColors.primary,
                          ),
                        )
                      : Container(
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
                          style: const TextStyle(fontWeight: FontWeight.w700),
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
    );
  }
}

/// Papan latihan di Tips Legenda: bagian yang bisa langsung dicoba di
/// lapangan. Langkah yang berurutan diberi angka papan skor, poin lepas cukup
/// tanda limau.
class PracticeBoard extends StatelessWidget {
  const PracticeBoard({super.key, required this.list, this.title});

  final ArticleBullets list;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final body = YbText.body(size: 15, color: YbColors.onNight, height: 1.5);
    final line = scaler.scale(15) * 1.5;
    return YbCard(
      look: YbCardLook.board,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null && title!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                title!,
                style: YbText.display(size: 18, color: YbColors.onNight),
              ),
            ),
          for (final (i, item) in list.items.indexed) ...[
            if (i > 0)
              Container(
                height: 1,
                margin: const EdgeInsets.symmetric(horizontal: 16),
                color: YbColors.onNight.withValues(alpha: 0.14),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (list.ordered)
                    SizedBox(
                      width: scaler.scale(30),
                      child: Text(
                        '${i + 1}',
                        style: YbText.score(size: 34, color: YbColors.accent),
                      ),
                    )
                  else
                    SizedBox(
                      width: 22,
                      height: line,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: YbColors.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (item.term != null)
                          Text(
                            item.term!,
                            style: YbText.body(
                              size: 16,
                              weight: FontWeight.w700,
                              color: YbColors.onNight,
                            ),
                          ),
                        Text(
                          item.term == null
                              ? item.text
                              : capitalized(item.text),
                          style: body,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
