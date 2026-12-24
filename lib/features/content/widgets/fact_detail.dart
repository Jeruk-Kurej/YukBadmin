import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/comic.dart' show paintPrintDots;
import '../../../core/widgets/mascot.dart';
import '../../../core/widgets/photo.dart' show YbPhoto, ZoomablePhoto;
import '../../../core/widgets/yb_brand.dart' show YbNightBar, YbSheetHeader;
import '../../../core/widgets/yb_widgets.dart' show YbNetPattern;
import '../data/content_models.dart';
import 'article_body.dart' show ArticleBullets, capitalized;

/// Kepala Detail Tahukah Kamu?: pertanyaannya di biru malam, lalu jawabannya
/// langsung di pita limau di bawahnya. Lanjutan kartu tanya di Beranda dan
/// di halaman daftar.
class FactHeader extends StatelessWidget {
  const FactHeader({super.key, required this.article});

  final Article article;

  static const _photo = 236.0;

  @override
  Widget build(BuildContext context) {
    final a = article;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    // Maskot muncul dari balik pita jawaban dan menunjuknya. Kalau ada foto,
    // fotonya yang tampil. Di layar sempit atau huruf besar, ruangnya untuk
    // pertanyaan.
    final mascot =
        !a.hasCover && MediaQuery.sizeOf(context).width / scale > 300;
    return YbSheetHeader(
      padding: const EdgeInsets.fromLTRB(16, YbSheetHeader.topGap, 16, 0),
      coverHeight: _photo,
      cover: a.hasCover ? _Cover(article: a) : null,
      foot: _AnswerBand(article: a),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          YbNightBar(title: a.kind.label),
          SizedBox(height: a.hasCover ? _photo - 92 : 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Semantics(
                    header: true,
                    child: Text(
                      a.title,
                      style: YbText.hero(size: 28, color: YbColors.onNight),
                    ),
                  ),
                ),
              ),
              if (mascot)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Transform.translate(
                    offset: const Offset(4, 16),
                    child: const Mascot(
                      pose: MascotPose.tunjukBawah,
                      height: 136,
                      flip: true,
                      outline: true,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Foto artikel di puncak kepala, memudar ke biru malam di bawahnya. Tekan
/// untuk melihatnya penuh.
class _Cover extends StatelessWidget {
  const _Cover({required this.article});

  final Article article;

  @override
  Widget build(BuildContext context) => ZoomablePhoto(
    paths: [article.coverPath],
    label: 'Perbesar gambar ${article.title}',
    child: Stack(
      fit: StackFit.expand,
      children: [
        YbPhoto(
          path: article.coverPath,
          fallback: _TopicTile(topic: article.topic, size: 72),
        ),
        const NightFade(),
      ],
    ),
  );
}

/// Gelap di atas (supaya judul dan jam terbaca) dan di bawah foto (supaya
/// menyatu dengan biru malam).
class NightFade extends StatelessWidget {
  const NightFade({super.key});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0, 0.42, 0.62, 1],
        colors: [
          YbColors.night.withValues(alpha: 0.72),
          YbColors.night.withValues(alpha: 0),
          YbColors.night.withValues(alpha: 0),
          YbColors.night,
        ],
      ),
    ),
  );
}

/// Ikon topik di atas net, untuk tempat gambar yang belum ada gambarnya.
class _TopicTile extends StatelessWidget {
  const _TopicTile({required this.topic, required this.size});

  final ArticleTopic topic;
  final double size;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: YbBrand.nightRaised,
    child: Stack(
      fit: StackFit.expand,
      children: [
        YbNetPattern(color: YbColors.onNight.withValues(alpha: 0.07)),
        Center(
          child: Icon(topic.icon, size: size, color: YbColors.accent),
        ),
      ],
    ),
  );
}

/// Pita limau miring berisi jawabannya, dengan sekat putih dan titik cetak
/// yang sama dengan kartu tanya.
class _AnswerBand extends StatelessWidget {
  const _AnswerBand({required this.article});

  final Article article;

  @override
  Widget build(BuildContext context) {
    final lean = _lean(MediaQuery.sizeOf(context).width);
    return CustomPaint(
      painter: _BandPainter(below: YbColors.bg),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, lean + 14, 16, lean + 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (article.isQuestion) ...[
              Text(
                'Jawabannya',
                style: YbText.display(size: 18, color: YbColors.onAccent),
              ),
              const SizedBox(height: 4),
            ],
            Text(
              article.summary,
              style: YbText.body(
                size: 17,
                weight: FontWeight.w600,
                color: YbColors.onAccent,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Selisih tinggi sisi kiri dan kanan pita.
  static double _lean(double width) => (width * 0.06).clamp(18.0, 40.0);
}

class _BandPainter extends CustomPainter {
  const _BandPainter({required this.below});

  /// Warna halaman di bawah pita.
  final Color below;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final lean = _AnswerBand._lean(w);
    canvas.drawPath(
      Path()
        ..moveTo(0, h)
        ..lineTo(w, h - lean)
        ..lineTo(w, h + 1)
        ..lineTo(0, h + 1)
        ..close(),
      Paint()..color = below,
    );
    final band = Path()
      ..moveTo(0, lean)
      ..lineTo(w, 0)
      ..lineTo(w, h - lean)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(band, Paint()..color = YbPalette.light.accent);
    canvas.save();
    canvas.clipPath(band);
    paintPrintDots(canvas, size, from: 0.74);
    canvas.restore();
    // Sekatnya sedikit lewat tepi layar supaya ujungnya tidak terlihat.
    canvas.drawLine(
      Offset(-8, lean + 8 * lean / w),
      Offset(w + 8, -8 * lean / w),
      Paint()
        ..color = YbColors.onNight
        ..strokeWidth = 5,
    );
  }

  @override
  bool shouldRepaint(_BandPainter old) => old.below != below;
}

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

  bool get hasImage => imagePath != null && imagePath!.isNotEmpty;

  /// Kalimat pertamanya, dan sisanya.
  (String, String) get parts {
    final cut = text.indexOf('. ');
    if (cut < 0) return (_noStop(text), '');
    return (text.substring(0, cut), text.substring(cut + 2).trim());
  }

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

/// Daftar jenis di Detail Tahukah Kamu?. Bentuknya mengikuti isinya: kode
/// pendek (3U, 76) jadi papan skor, dua jenis berhadapan di seberang net,
/// selebihnya daftar biasa.
class FactItems extends StatelessWidget {
  const FactItems({
    super.key,
    required this.items,
    required this.topic,
    this.title,
  });

  final List<FactItem> items;
  final ArticleTopic topic;

  /// Null kalau kalimat sebelumnya sudah mengantarnya.
  final String? title;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final codes = items.every((i) => i.name.length <= 4 && !i.hasImage);
    final list = codes
        ? _ScoreItems(items)
        : items.length == 2
        ? _PairItems(items: items, topic: topic)
        : _ListItems(items);
    final heading = title?.trim();
    if (heading == null || heading.isEmpty) return list;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(heading, style: YbText.display(size: 20)),
        ),
        const SizedBox(height: 10),
        list,
      ],
    );
  }
}

/// Bingkai biru malam bertepi tegas untuk papan dan pasangan.
class _Board extends StatelessWidget {
  const _Board({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: YbColors.night,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(YbRadius.lg),
      side: BorderSide(color: YbDepth.popEdge, width: 1.5),
    ),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

Color get _soft => YbColors.onNight.withValues(alpha: 0.8);
Color get _rule => YbColors.onNight.withValues(alpha: 0.16);

/// Kode pendek sebagai angka papan skor: berjajar kalau muat, bersusun kalau
/// kolomnya terlalu sempit.
class _ScoreItems extends StatelessWidget {
  const _ScoreItems(this.items);

  final List<FactItem> items;

  @override
  Widget build(BuildContext context) => _Board(
    child: LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final wide = box.maxWidth / items.length / scale >= 94;
        return wide ? _columns() : _rows();
      },
    ),
  );

  Widget _columns() => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, item) in items.indexed) ...[
          if (i > 0) VerticalDivider(width: 1, thickness: 1, color: _rule),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 16),
              child: Column(
                children: [
                  Text(
                    item.name,
                    style: YbText.score(size: 46, color: YbColors.accent),
                  ),
                  const SizedBox(height: 6),
                  ..._text(item, TextAlign.center),
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _rows() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    child: Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder(horizontalInside: BorderSide(color: _rule)),
      children: [
        for (final item in items)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 10, 18, 10),
                child: Text(
                  item.name,
                  style: YbText.score(size: 38, color: YbColors.accent),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _text(item, TextAlign.start),
                ),
              ),
            ],
          ),
      ],
    ),
  );

  List<Widget> _text(FactItem item, TextAlign align) {
    final (first, rest) = item.parts;
    return [
      if (first.isNotEmpty)
        Text(
          first,
          textAlign: align,
          style: YbText.body(
            size: 15,
            weight: FontWeight.w700,
            color: YbColors.onNight,
          ),
        ),
      if (rest.isNotEmpty) ...[
        const SizedBox(height: 2),
        Text(
          rest,
          textAlign: align,
          style: YbText.body(size: 13, color: _soft),
        ),
      ],
    ];
  }
}

/// Dua jenis berhadapan, dipisah net seperti dua sisi lapangan.
class _PairItems extends StatelessWidget {
  const _PairItems({required this.items, required this.topic});

  final List<FactItem> items;
  final ArticleTopic topic;

  static const _net = 14.0;

  @override
  Widget build(BuildContext context) {
    final images = items.any((i) => i.hasImage);
    return _Board(
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final half = (box.maxWidth - _net) / 2;
          if (half / scale < 128) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _side(items.first, images: images),
                const SizedBox(height: _net, child: _Net()),
                _side(items.last, images: images),
              ],
            );
          }
          return Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _side(items.first, images: images)),
                  const SizedBox(width: _net),
                  Expanded(child: _side(items.last, images: images)),
                ],
              ),
              Positioned(
                left: half,
                top: 0,
                bottom: 0,
                width: _net,
                child: const _Net(),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _side(FactItem item, {required bool images}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (images)
        SizedBox(
          height: 128,
          child: _ItemImage(item: item, topic: topic),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 12, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              item.name,
              style: YbText.display(size: 18, color: YbColors.accent),
            ),
            if (item.alias != null)
              Text(item.alias!, style: YbText.body(size: 13, color: _soft)),
            if (item.text.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                item.text,
                style: YbText.body(size: 14, color: YbColors.onNight),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

/// Potongan net: anyaman rapat dengan pita putih di kedua tepinya.
class _Net extends StatelessWidget {
  const _Net();

  @override
  Widget build(BuildContext context) =>
      const ExcludeSemantics(child: CustomPaint(painter: _NetStrip()));
}

class _NetStrip extends CustomPainter {
  const _NetStrip();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final thread = Paint()
      ..color = YbColors.onNight.withValues(alpha: 0.42)
      ..strokeWidth = 1;
    const cell = 7.0;
    for (var x = cell; x < size.width; x += cell) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), thread);
    }
    for (var y = cell; y < size.height; y += cell) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), thread);
    }
    final tape = Paint()
      ..color = YbColors.onNight
      ..strokeWidth = 2;
    if (size.height > size.width) {
      canvas.drawLine(const Offset(1, 0), Offset(1, size.height), tape);
      final right = size.width - 1;
      canvas.drawLine(Offset(right, 0), Offset(right, size.height), tape);
    } else {
      canvas.drawLine(const Offset(0, 1), Offset(size.width, 1), tape);
      final low = size.height - 1;
      canvas.drawLine(Offset(0, low), Offset(size.width, low), tape);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NetStrip old) => false;
}

class _ItemImage extends StatelessWidget {
  const _ItemImage({required this.item, required this.topic});

  final FactItem item;
  final ArticleTopic topic;

  @override
  Widget build(BuildContext context) {
    final fallback = _TopicTile(topic: topic, size: 36);
    return ZoomablePhoto(
      paths: [item.imagePath],
      label: 'Perbesar gambar ${item.name}',
      child: item.hasImage
          ? YbPhoto(path: item.imagePath, fallback: fallback)
          : fallback,
    );
  }
}

/// Tiga jenis atau lebih yang namanya panjang: bersusun, gambarnya di kiri
/// kalau ada.
class _ListItems extends StatelessWidget {
  const _ListItems(this.items);

  final List<FactItem> items;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, item) in items.indexed) ...[
        if (i > 0) Divider(height: 1, thickness: 1, color: YbColors.line),
        _row(item),
      ],
    ],
  );

  Widget _row(FactItem item) {
    final balance = _balancePoints[item.name.trim().toLowerCase()];
    final art = item.hasImage
        ? ZoomablePhoto(
            paths: [item.imagePath],
            label: 'Perbesar gambar ${item.name}',
            child: YbPhoto(
              path: item.imagePath,
              fallback: const SizedBox.expand(),
            ),
          )
        : balance == null
        ? null
        : BalanceArt(at: balance);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (art != null) ...[
            Container(
              width: 104,
              height: 72,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: YbColors.night,
                borderRadius: BorderRadius.circular(YbRadius.md),
              ),
              child: art,
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(item.name, style: YbText.display(size: 17)),
                if (item.alias != null)
                  Text(
                    item.alias!,
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                if (item.text.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(item.text, style: YbText.body(size: 15)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Letak titik keseimbangan raket dari ujung kepalanya, bagian dari
  /// panjang raket.
  static const _balancePoints = {
    'head heavy': 0.34,
    'even balance': 0.5,
    'head light': 0.66,
  };
}

/// Raket yang ditumpu tepat di titik keseimbangannya: makin berat kepalanya,
/// makin dekat tumpuannya ke kepala.
class BalanceArt extends StatelessWidget {
  const BalanceArt({super.key, required this.at});

  final double at;

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: CustomPaint(painter: _BalancePainter(at)));
}

class _BalancePainter extends CustomPainter {
  const _BalancePainter(this.at);

  final double at;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final cy = size.height * 0.42;
    final left = w * 0.1;
    final length = w * 0.8;
    final head = Rect.fromLTWH(
      left,
      cy - length * 0.15,
      length * 0.38,
      length * 0.3,
    );
    final line = Paint()
      ..color = YbColors.onNight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final string = Paint()
      ..color = YbColors.onNight.withValues(alpha: 0.35)
      ..strokeWidth = 0.8;
    canvas.save();
    canvas.clipPath(Path()..addOval(head));
    for (var x = head.left + 4; x < head.right; x += 5) {
      canvas.drawLine(Offset(x, head.top), Offset(x, head.bottom), string);
    }
    for (var y = head.top + 4; y < head.bottom; y += 5) {
      canvas.drawLine(Offset(head.left, y), Offset(head.right, y), string);
    }
    canvas.restore();
    canvas.drawOval(head, line);
    canvas.drawLine(
      Offset(head.right, cy),
      Offset(left + length * 0.76, cy),
      line,
    );
    canvas.drawLine(
      Offset(left + length * 0.76, cy),
      Offset(left + length, cy),
      Paint()
        ..color = YbColors.onNight
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    // Tumpuan limau menyentuh raket dari bawah.
    final x = left + length * at;
    final touch = x < head.right ? _headBottom(head, x) : cy;
    final top = touch + 3;
    canvas.drawPath(
      Path()
        ..moveTo(x, top)
        ..lineTo(x + 8, size.height * 0.86)
        ..lineTo(x - 8, size.height * 0.86)
        ..close(),
      Paint()..color = YbColors.accent,
    );
    canvas.drawLine(
      Offset(w * 0.1, size.height * 0.88),
      Offset(w * 0.9, size.height * 0.88),
      Paint()
        ..color = YbColors.onNight.withValues(alpha: 0.3)
        ..strokeWidth = 1.5,
    );
  }

  /// Tepi bawah kepala raket (elips) di titik [x].
  double _headBottom(Rect head, double x) {
    final dx = (x - head.center.dx) / (head.width / 2);
    final inside = (1 - dx * dx).clamp(0.0, 1.0);
    return head.center.dy + head.height / 2 * _sqrt(inside);
  }

  static double _sqrt(double v) {
    var r = v == 0 ? 0.0 : 1.0;
    for (var i = 0; i < 12 && r > 0; i++) {
      r = (r + v / r) / 2;
    }
    return r;
  }

  @override
  bool shouldRepaint(_BalancePainter old) => old.at != at;
}
