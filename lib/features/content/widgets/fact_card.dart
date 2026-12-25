import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/comic.dart';
import '../../../core/widgets/fit_text.dart' show ybFitSize;
import '../../../core/widgets/photo.dart' show YbPhoto;
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/content_models.dart';

/// Kartu Tahukah Kamu?, satu bentuk untuk Beranda, Perlengkapan, dan halaman
/// daftar: pertanyaannya di panel limau dengan tombol jawabannya, foto
/// artikelnya di balik sekat miring. Tanpa foto, ikon topiknya di biru malam.
class FactCard extends StatelessWidget {
  const FactCard({super.key, required this.article, required this.width});

  final Article article;
  final double width;

  @override
  Widget build(BuildContext context) {
    final a = article;
    final shape = FactCardShape.of(context, width);
    return YbSharedSource(
      builder: (context, tag) {
        void open() => context.push('/artikel/${a.id}', extra: tag);
        return SizedBox(
          width: width,
          child: Semantics(
            button: true,
            label: 'Tahukah kamu: ${a.title}. Topik ${a.topic.label}',
            excludeSemantics: true,
            onTap: open,
            child: YbShared.custom(
              tag: tag,
              child: YbComicCard(
                onTap: open,
                child: CustomPaint(
                  painter: YbPanelPainter(
                    split: shape.split,
                    slant: FactCardShape.slant,
                    gutter: FactCardShape.gutter,
                  ),
                  child: Stack(
                    fit: StackFit.passthrough,
                    children: [
                      Positioned(
                        left: shape.photoLeft,
                        right: 0,
                        top: 0,
                        bottom: 0,
                        child: ClipPath(
                          clipper: FactSlant(shape.lean),
                          child: FactCardPhoto(article: a),
                        ),
                      ),
                      FactQuestion(article: a, shape: shape),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Letak panel dan foto di [FactCard]. Dipakai juga saat kartunya membuka
/// menjadi halaman, supaya geraknya berangkat dari letak yang sama.
class FactCardShape {
  const FactCardShape._({
    required this.width,
    required this.large,
    required this.minHeight,
  });

  factory FactCardShape.of(BuildContext context, double cardWidth) {
    final scaler = MediaQuery.textScalerOf(context);
    final large = scaler.scale(1) > 1.2;
    final width = cardWidth - edge * 2;
    return FactCardShape._(
      width: width,
      large: large,
      // Muat judul empat baris, supaya semua kartu di daftar sama tinggi.
      minHeight:
          _pad * 2 +
          scaler.scale(12) * 1.4 +
          _topicGap +
          _titleSize(context, large, width) * 1.15 * 4 +
          _buttonGap +
          scaler.scale(14) * 1.4 +
          _buttonPad * 2,
    );
  }

  /// Jarak isi dari tepi luar [YbComicCard]: garis tepinya dan sela di
  /// dalamnya.
  static const edge = 3.0;
  static const slant = 0.06;
  static const gutter = 5.0;

  static const _pad = 18.0;
  static const _topicGap = 6.0;
  static const _buttonGap = 14.0;
  static const _buttonPad = 9.0;

  static TextStyle _titleStyle(bool large, double width) => YbText.display(
    size: large || width < 300 ? 17 : 20,
    color: YbColors.onAccent,
  );

  static double _split(bool large) => large ? 0.7 : 0.64;
  static double _side(bool large) => large ? 14 : 18;

  /// Ukuran judul dalam piksel layar. Kata sepanjang "shuttlecock?" harus utuh
  /// di panelnya, jadi judul mengecil kalau huruf HP sangat besar. Dihitung
  /// dari kata itu juga saat tidak ada di judulnya, supaya semua kartu sama.
  static double _titleSize(
    BuildContext context,
    bool large,
    double width, [
    String text = '',
  ]) => ybFitSize(
    context,
    ['shuttlecock?', ...text.split(' ')],
    _titleStyle(large, width),
    width * _split(large) - _side(large) * 2,
    min: 14,
  );

  /// Lebar isi kartu, tanpa tepinya.
  final double width;

  /// Huruf besar butuh panel yang lebih lebar supaya kata panjang seperti
  /// "shuttlecock" tidak terpotong di tengah.
  final bool large;
  final double minHeight;

  double get split => _split(large);

  /// Ujung atas dan bawah sekat miringnya.
  double get top => width * (split + slant / 2);
  double get foot => width * (split - slant / 2);
  double get lean => top - foot;
  double get photoLeft => foot + gutter / 2;
}

/// Topik, pertanyaan, dan tombolnya di panel limau.
class FactQuestion extends StatelessWidget {
  const FactQuestion({super.key, required this.article, required this.shape});

  final Article article;
  final FactCardShape shape;

  @override
  Widget build(BuildContext context) {
    final a = article;
    final large = shape.large;
    final side = FactCardShape._side(large);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: shape.minHeight),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          side,
          FactCardShape._pad,
          shape.width * (1 - shape.split) + side,
          FactCardShape._pad,
        ),
        // Topik di atas dan tombol di bawah, supaya letaknya sama di semua
        // kartu walau panjang judulnya berbeda.
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: FactCardShape._buttonGap),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _LimeTopic(a.topic),
                  const SizedBox(height: FactCardShape._topicGap),
                  Text(
                    a.title,
                    style: FactCardShape._titleStyle(large, shape.width)
                        .copyWith(
                          fontSize: FactCardShape._titleSize(
                            context,
                            large,
                            shape.width,
                            a.title,
                          ),
                        ),
                    textScaler: TextScaler.noScaling,
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: large ? 12 : 16,
                vertical: FactCardShape._buttonPad,
              ),
              decoration: BoxDecoration(
                color: YbColors.night,
                borderRadius: BorderRadius.circular(YbRadius.pill),
              ),
              child: Text(
                a.isQuestion ? 'Lihat jawaban' : 'Baca faktanya',
                style: YbText.body(
                  size: 14,
                  weight: FontWeight.w700,
                  color: YbColors.onNight,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Topik di atas pertanyaan.
class _LimeTopic extends StatelessWidget {
  const _LimeTopic(this.topic);

  final ArticleTopic topic;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(topic.icon, size: 15, color: YbColors.onAccent),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          topic.label,
          style: YbText.body(
            size: 12,
            weight: FontWeight.w700,
            color: YbColors.onAccent,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}

/// Foto artikelnya, atau ikon topiknya di atas net kalau belum ada foto.
class FactCardPhoto extends StatelessWidget {
  const FactCardPhoto({super.key, required this.article});

  final Article article;

  @override
  Widget build(BuildContext context) {
    final icon = Stack(
      fit: StackFit.expand,
      children: [
        YbNetPattern(color: YbColors.onNight.withValues(alpha: 0.07)),
        Center(
          child: Icon(article.topic.icon, size: 44, color: YbColors.accent),
        ),
      ],
    );
    return article.cardPhoto == null
        ? icon
        : YbPhoto(path: article.cardPhoto, fallback: icon);
  }
}

/// Memotong sisi kiri miring, sejajar sekat di [YbPanelPainter].
class FactSlant extends CustomClipper<Path> {
  const FactSlant(this.lean);

  /// Selisih tepi kiri di atas dan di bawah.
  final double lean;

  @override
  Path getClip(Size size) => Path()
    ..moveTo(lean, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(FactSlant old) => old.lean != lean;
}
