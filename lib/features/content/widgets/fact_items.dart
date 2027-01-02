import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show ybFitSize, ybWordWidth;
import '../data/article_text.dart' show ArticleBullets, capitalized;
import '../data/content_models.dart';
import 'article_art.dart';
import 'article_blocks.dart' show ArticleBoard;

/// Satu hal tentang sebuah jenis: kelebihan, kekurangan, atau keterangan biasa
/// ([good] null).
typedef FactPoint = ({String text, bool? good});

/// Satu jenis yang siap ditampilkan.
class FactItem {
  const FactItem({
    required this.name,
    this.alias,
    this.text = '',
    this.imagePath,
  });

  final String name;

  /// Nama lain yang di isi artikel ditulis dalam kurung, misalnya "kepala
  /// berat".
  final String? alias;
  final String text;
  final String? imagePath;

  bool get pictured => hasArticlePicture(imagePath);

  /// Kalimat pertamanya, dan sisanya.
  (String, String) get parts {
    final cut = text.indexOf('. ');
    if (cut < 0) return (_noStop(text), '');
    return (text.substring(0, cut), text.substring(cut + 2).trim());
  }

  static final _sign = RegExp(r'^([+−-])\s+');

  /// Keterangan yang ditulis per hal, dipisah titik koma: "+ ringan; - cepat
  /// rusak". Kosong kalau ditulis sebagai kalimat biasa.
  List<FactPoint> get points => !text.contains(';') && !_sign.hasMatch(text)
      ? const []
      : [
          for (final part in text.split(';').map((t) => t.trim()))
            if (part.isNotEmpty)
              (
                text: capitalized(_noStop(part.replaceFirst(_sign, ''))),
                good: switch (_sign.firstMatch(part)?[1]) {
                  null => null,
                  final sign => sign == '+',
                },
              ),
        ];

  static String _noStop(String t) =>
      t.endsWith('.') ? t.substring(0, t.length - 1) : t;
}

/// Daftar jenis apa adanya, seperti yang diisi admin.
List<FactItem> factItems(List<ArticleItem> items) => [
  for (final i in items)
    FactItem(
      name: i.name,
      text: i.description?.trim() ?? '',
      imagePath: i.imagePath,
    ),
];

/// Menggabungkan daftar poin di isi artikel dengan daftar jenisnya kalau
/// keduanya membahas hal yang sama, supaya tidak ditulis dua kali. Yang
/// dipakai penjelasan yang lebih lengkap. Null kalau isinya berbeda.
List<FactItem>? mergeFactItems(List<ArticleItem> items, ArticleBullets list) {
  if (items.isEmpty || list.items.length != items.length) return null;
  final merged = <FactItem>[];
  for (final item in items) {
    final name = item.name.trim().toLowerCase();
    FactItem? found;
    for (final point in list.items) {
      final term = point.term?.trim();
      if (term == null) continue;
      final lower = term.toLowerCase();
      if (lower != name && !lower.startsWith('$name (')) continue;
      final open = term.indexOf('(');
      found = FactItem(
        name: item.name,
        alias: open < 0
            ? null
            : term.substring(open + 1).replaceAll(')', '').trim(),
        text: _sentence(point.text),
        imagePath: item.imagePath,
      );
    }
    if (found == null) return null;
    merged.add(found);
  }
  int length(Iterable<String?> texts) =>
      texts.fold(0, (sum, t) => sum + (t?.length ?? 0));
  if (length(merged.map((i) => i.text)) >=
      length(items.map((i) => i.description))) {
    return merged;
  }
  return [
    for (final (i, item) in items.indexed)
      FactItem(
        name: item.name,
        alias: merged[i].alias,
        text: item.description?.trim() ?? merged[i].text,
        imagePath: item.imagePath,
      ),
  ];
}

String _sentence(String text) {
  final t = capitalized(text.trim());
  return RegExp(r'[.!?…]$').hasMatch(t) ? t : '$t.';
}

/// Jawaban yang intinya sebuah angka, misalnya "565 km/jam" dengan kalimat "Jauh
/// lebih cepat dari mobil Formula 1." di bawahnya.
class FactNumber {
  const FactNumber._({
    required this.number,
    required this.unit,
    required this.line,
    required this.rest,
  });

  final String number;
  final String unit;

  /// Kalimat di bawah angkanya.
  final String line;

  /// Sisa penjelasannya, untuk awal bacaan.
  final String rest;

  static final _start = RegExp(
    r'^(\d[\d.,]*(?:[–-]\d[\d.,]*)?) ([^\s.]+(?: [^\s.]+)?)\.(?:\s+|$)',
  );

  /// Null kalau ringkasannya tidak diawali angka dan satuannya sebagai satu
  /// kalimat ("565 km/jam. Rekor Guinness ini ...").
  static FactNumber? of(Article a) {
    final m = _start.firstMatch(a.summary.trim());
    if (m == null) return null;
    final after = a.summary.trim().substring(m.end).trim();
    final item = a.items.length == 1 ? a.items.single : null;
    // Satu-satunya jenisnya angka yang sama: keterangannya dipakai di sini.
    if (item == null || item.name.trim() != '${m[1]} ${m[2]}') {
      final (line, rest) = _split(after);
      return FactNumber._(number: m[1]!, unit: m[2]!, line: line, rest: rest);
    }
    final (line, more) = _split(item.description?.trim() ?? '');
    return FactNumber._(
      number: m[1]!,
      unit: m[2]!,
      line: line,
      rest: [after, more].where((t) => t.isNotEmpty).join(' '),
    );
  }

  /// Kalimat pertama dan sisanya.
  static (String, String) _split(String text) {
    final cut = text.indexOf('. ');
    return cut < 0
        ? (text, '')
        : (text.substring(0, cut + 1), text.substring(cut + 2).trim());
  }

  /// Jenisnya sudah tampil sebagai angka ini, jadi papannya tidak diulang.
  bool covers(Article a) =>
      a.items.length == 1 && a.items.single.name.trim() == '$number $unit';
}

/// Papan jenis di Detail Tahukah Kamu?. Bentuknya mengikuti isinya: satu angka
/// besar, kode pendek (3U, 76) berjajar seperti papan skor, dua jenis
/// berdampingan, selebihnya bersusun. Yang tidak bergambar tampil tulisannya
/// saja.
class FactItems extends StatelessWidget {
  const FactItems({
    super.key,
    required this.items,
    required this.topic,
    this.title,
  });

  final List<FactItem> items;
  final ArticleTopic topic;
  final String? title;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final heading = title?.trim() ?? '';
    // Berdampingan hanya kalau semuanya bergambar atau semuanya tidak, supaya
    // isinya mulai sejajar.
    final level = items.every((i) => i.pictured == items.first.pictured);
    return ArticleBoard(
      title: heading.isEmpty ? 'Macam-macam' : heading,
      child: items.length == 1
          ? _BigItem(items.single, topic)
          : items.every((i) => i.name.length <= 4)
          ? _ScoreItems(items, topic, level: level)
          : items.length == 2 && level
          // Tulisannya mulai sejajar judulnya.
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: _PairItems(items, topic),
            )
          : _ListItems(items, topic, level: level),
    );
  }
}

/// Gambar sebuah jenis.
Widget _picture(FactItem item, ArticleTopic topic, {required double width}) =>
    ArticlePicture(
      path: item.imagePath!,
      name: item.name,
      topic: topic,
      width: width,
      aspect: ArticlePicture.fact,
    );

/// Keterangan sebuah jenis: hal demi hal dengan tandanya, atau kalimat biasa
/// yang kalimat pertamanya lebih tebal.
class _Words extends StatelessWidget {
  const _Words(this.item, {this.size = 14.5});

  final FactItem item;
  final double size;

  /// Lebar tanda di depan tiap hal.
  static const _mark = 26.0;

  /// Lebar paling sempit yang tidak mematahkan satu kata pun.
  static double narrowest(
    BuildContext context,
    Iterable<FactItem> items, {
    double size = 14.5,
  }) => items.fold(
    0,
    (widest, item) => math.max(
      widest,
      item.points.isEmpty
          ? ybWordWidth(context, [
              item.text,
            ], YbText.body(size: size, weight: FontWeight.w700))
          : _mark +
                ybWordWidth(
                  context,
                  item.points.map((p) => p.text),
                  YbText.body(size: size),
                ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final style = YbText.body(size: size, color: YbColors.onNight);
    if (item.points.isEmpty) {
      final (first, rest) = item.parts;
      final soft = style.copyWith(color: ArticleBoard.soft);
      if (rest.isEmpty) return Text(item.text, style: soft);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            first,
            style: YbText.body(
              size: size,
              weight: FontWeight.w700,
              color: YbColors.onNight,
            ),
          ),
          const SizedBox(height: 2),
          Text(rest, style: soft),
        ],
      );
    }
    final line = MediaQuery.textScalerOf(context).scale(size) * style.height!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, p) in item.points.indexed) ...[
          if (i > 0) const SizedBox(height: 7),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: _mark, height: line, child: _sign(p.good)),
              Expanded(child: Text(p.text, style: style)),
            ],
          ),
        ],
      ],
    );
  }

  /// Tandanya sejajar baris pertama teks.
  static Widget _sign(bool? good) => Align(
    alignment: Alignment.centerLeft,
    child: switch (good) {
      true => Icon(
        Icons.check_circle_rounded,
        size: 20,
        color: YbColors.accent,
        semanticLabel: 'Kelebihan',
      ),
      false => Icon(
        Icons.cancel_rounded,
        size: 20,
        color: YbPalette.dark.error,
        semanticLabel: 'Kekurangan',
      ),
      null => Container(
        width: 7,
        height: 7,
        margin: const EdgeInsets.only(left: 6),
        decoration: BoxDecoration(
          color: YbColors.accent,
          shape: BoxShape.circle,
        ),
      ),
    },
  );
}

/// Satu angka yang jadi intinya, misalnya "565 km/jam".
class _BigItem extends StatelessWidget {
  const _BigItem(this.item, this.topic);

  final FactItem item;
  final ArticleTopic topic;

  static final _number = RegExp(r'^([\d.,–-]+)\s+(.+)$');

  @override
  Widget build(BuildContext context) {
    final number = _number.firstMatch(item.name);
    final (first, rest) = item.parts;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: number?[1] ?? item.name),
                        if (number != null)
                          TextSpan(
                            text: ' ${number[2]}',
                            style: YbText.score(
                              size: 30,
                              color: YbColors.accent,
                            ),
                          ),
                      ],
                    ),
                    style: YbText.score(
                      size: number == null ? 34 : 80,
                      color: YbColors.accent,
                    ),
                  ),
                ),
              ),
              if (item.pictured) ...[
                const SizedBox(width: 8),
                _picture(item, topic, width: 128),
              ],
            ],
          ),
          if (first.isNotEmpty)
            Text(
              first,
              style: YbText.body(
                size: 17,
                weight: FontWeight.w700,
                color: YbColors.onNight,
              ),
            ),
          if (rest.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(rest, style: YbText.body(color: ArticleBoard.soft)),
          ],
        ],
      ),
    );
  }
}

/// Kode pendek sebagai angka papan skor: berjajar kalau muat, bersusun kalau
/// kolomnya terlalu sempit.
class _ScoreItems extends StatelessWidget {
  const _ScoreItems(this.items, this.topic, {required this.level});

  final List<FactItem> items;
  final ArticleTopic topic;

  /// Semuanya bergambar, atau semuanya tidak. Kalau campuran, gambarnya di
  /// kanan supaya tulisannya tetap mulai sejajar.
  final bool level;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final column = box.maxWidth / items.length;
      final fits =
          _Words.narrowest(context, items, size: _size(column)) <= column - 10;
      return level && fits && column / scale >= 78 ? _columns(column) : _rows();
    },
  );

  static double _size(double column) => column < 96 ? 13.5 : 15;

  Widget _columns(double width) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 18),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0)
              VerticalDivider(width: 1, thickness: 1, color: ArticleBoard.rule),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Column(
                  children: [
                    if (item.pictured)
                      _picture(item, topic, width: math.min(width - 14, 132)),
                    _code(item, 38),
                    ..._text(item, TextAlign.center, _size(width)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _rows() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, item) in items.indexed) ...[
          if (i > 0) Container(height: 1, color: ArticleBoard.rule),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              textDirection: level ? TextDirection.ltr : TextDirection.rtl,
              children: [
                if (item.pictured) ...[
                  _picture(item, topic, width: 88),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _code(item, 32),
                      ..._text(item, TextAlign.start, 15),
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

  Widget _code(FactItem item, double size) => Text(
    item.name,
    style: YbText.score(size: size, color: YbColors.accent),
  );

  List<Widget> _text(FactItem item, TextAlign align, double size) {
    final (first, rest) = item.parts;
    return [
      if (first.isNotEmpty)
        Text(
          first,
          textAlign: align,
          style: YbText.body(
            size: size,
            weight: FontWeight.w700,
            color: YbColors.onNight,
          ),
        ),
      if (rest.isNotEmpty) ...[
        const SizedBox(height: 2),
        Text(
          rest.contains('. ') ? rest : FactItem._noStop(rest),
          textAlign: align,
          style: YbText.body(size: 13, color: ArticleBoard.soft),
        ),
      ],
    ];
  }
}

/// Dua jenis berdampingan supaya bedanya langsung terlihat.
class _PairItems extends StatelessWidget {
  const _PairItems(this.items, this.topic);

  final List<FactItem> items;
  final ArticleTopic topic;

  static const _side = 13.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final half = (box.maxWidth - 1) / 2;
      final columns =
          half / scale >= 128 &&
          half - _side * 2 >= _Words.narrowest(context, items);
      final width = (columns ? half : box.maxWidth) - _side * 2;
      // Kedua nama sama besar dan sebaris, supaya isinya mulai sejajar.
      final style = YbText.display(size: 18, color: YbColors.accent);
      final size = ybFitSize(
        context,
        items.map((i) => i.name),
        style,
        width,
        min: 14,
      );
      final sides = [
        for (final item in items)
          _column(item, width, style.copyWith(fontSize: size)),
      ];
      if (!columns) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            sides.first,
            Container(height: 1, color: ArticleBoard.rule),
            sides.last,
          ],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: sides.first),
            VerticalDivider(
              width: 1,
              thickness: 1,
              indent: 10,
              endIndent: 18,
              color: ArticleBoard.rule,
            ),
            Expanded(child: sides.last),
          ],
        ),
      );
    },
  );

  Widget _column(FactItem item, double width, TextStyle name) => Padding(
    padding: const EdgeInsets.fromLTRB(_side, 8, _side, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (item.pictured) ...[
          Center(child: _picture(item, topic, width: math.min(width, 180))),
          const SizedBox(height: 10),
        ],
        Text(item.name, style: name, textScaler: TextScaler.noScaling),
        if (item.alias != null)
          Text(
            item.alias!,
            style: YbText.body(size: 13, color: ArticleBoard.soft),
          ),
        if (item.text.isNotEmpty) ...[const SizedBox(height: 8), _Words(item)],
      ],
    ),
  );
}

/// Jenis yang namanya panjang: bersusun, gambarnya di samping.
class _ListItems extends StatelessWidget {
  const _ListItems(this.items, this.topic, {required this.level});

  final List<FactItem> items;
  final ArticleTopic topic;

  /// Sama seperti [_ScoreItems.level].
  final bool level;

  /// Lebar gambarnya, dan yang paling kecil sebelum naik ke atas tulisan.
  static const _wide = 138.0;
  static const _small = 108.0;

  static TextStyle get _name =>
      YbText.display(size: 18, color: YbColors.accent, height: 1.2);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final words = [
        118 * MediaQuery.textScalerOf(context).scale(1),
        ybWordWidth(context, items.map((i) => i.name), _name),
        _Words.narrowest(context, items, size: 15),
      ].reduce(math.max);
      final room = math.min(_wide, box.maxWidth - 38 - words);
      final beside = room >= _small;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) Container(height: 1, color: ArticleBoard.rule),
            Padding(
              padding: EdgeInsets.fromLTRB(
                item.pictured && beside && level ? 10 : 16,
                12,
                item.pictured && beside && !level ? 10 : 16,
                14,
              ),
              child: !item.pictured
                  ? _words(item)
                  : beside
                  ? Row(
                      textDirection: level
                          ? TextDirection.ltr
                          : TextDirection.rtl,
                      children: [
                        _picture(item, topic, width: room),
                        const SizedBox(width: 12),
                        Expanded(child: _words(item)),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _picture(item, topic, width: _wide),
                        const SizedBox(height: 8),
                        _words(item),
                      ],
                    ),
            ),
          ],
        ],
      );
    },
  );

  Widget _words(FactItem item) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(item.name, style: _name),
      if (item.alias != null)
        Text(
          item.alias!,
          style: YbText.body(size: 13, color: ArticleBoard.soft),
        ),
      if (item.text.isNotEmpty) ...[
        const SizedBox(height: 4),
        _Words(item, size: 15),
      ],
    ],
  );
}
