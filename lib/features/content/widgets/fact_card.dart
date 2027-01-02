import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show YbFitLabel, ybFitSize;
import '../../../core/widgets/photo.dart' show YbPhoto;
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/content_models.dart';

/// Kartu Tahukah Kamu?, satu bentuk untuk Beranda, Perlengkapan, dan halaman
/// daftar: pertanyaannya di panel limau dengan ajakan melihat jawabannya, foto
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
              child: DecoratedBox(
                decoration: FactCardShape.card,
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(FactCardShape.radius),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    // Kartu yang disamakan tingginya ikut penuh.
                    fit: StackFit.passthrough,
                    children: [
                      Positioned(
                        left: shape.foot,
                        right: 0,
                        top: 0,
                        bottom: 0,
                        child: ClipPath(
                          clipper: FactSlant(shape.lean),
                          child: FactCardPhoto(article: a),
                        ),
                      ),
                      FactQuestion(article: a, shape: shape),
                      Positioned.fill(
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(onTap: open),
                        ),
                      ),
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
    final width = cardWidth;
    return FactCardShape._(
      width: width,
      large: large,
      // Muat judul empat baris, supaya semua kartu di daftar sama tinggi.
      minHeight: math.max(
        196,
        _pad * 2 +
            _titleSize(context, large, width) * _titleLine * 4 +
            _buttonGap +
            scaler.scale(14) * 1.4,
      ),
    );
  }

  static const radius = 14.0;

  /// Bayangan padatnya di kanan dan bawah.
  static const shadow = 4.0;

  /// Kartu limau dengan bayangan padat, tanpa garis tepi.
  static BoxDecoration get card => BoxDecoration(
    color: YbPalette.light.accent,
    borderRadius: BorderRadius.circular(radius),
    boxShadow: [
      BoxShadow(color: YbDepth.popEdge, offset: const Offset(shadow, shadow)),
    ],
  );

  static const _pad = 16.0;
  static const _buttonGap = 14.0;
  static const _titleLine = 1.16;

  static TextStyle _titleStyle(bool large, double width) => YbText.display(
    size: large || width < 300 ? 17 : 21,
    color: YbColors.onAccent,
    height: _titleLine,
  );

  /// Bagian lebar panel limau di tepi bawah. Huruf besar butuh panel yang
  /// lebih lebar.
  static double _split(bool large) => large ? 0.64 : 1.25 / 2.25;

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
    width * _split(large) - _pad - _right,
    min: 14,
  );

  /// Lebar isi kartu, tanpa tepinya.
  final double width;

  /// Huruf besar butuh panel yang lebih lebar supaya kata panjang seperti
  /// "shuttlecock" tidak terpotong di tengah.
  final bool large;
  final double minHeight;

  /// Jarak tulisan dari ujung bawah sekatnya.
  static const _right = 8.0;

  /// Ujung atas dan bawah sekat miringnya. Fotonya terpotong 17 persen.
  double get foot => width * _split(large);
  double get top => foot + (width - foot) * 0.17;
  double get lean => top - foot;
}

/// Pertanyaan dan ajakannya di panel limau.
class FactQuestion extends StatelessWidget {
  const FactQuestion({super.key, required this.article, required this.shape});

  final Article article;
  final FactCardShape shape;

  @override
  Widget build(BuildContext context) {
    final a = article;
    final large = shape.large;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: shape.minHeight),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          FactCardShape._pad,
          FactCardShape._pad,
          shape.width - shape.foot + FactCardShape._right,
          FactCardShape._pad,
        ),
        // Judul di atas dan ajakan di bawah, supaya letaknya sama di semua
        // kartu walau panjang judulnya berbeda.
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: FactCardShape._buttonGap),
              child: Text(
                a.title,
                style: FactCardShape._titleStyle(large, shape.width).copyWith(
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
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: YbFitLabel(
                    a.isQuestion ? 'Lihat jawabannya' : 'Baca faktanya',
                    style: YbText.body(
                      size: 14,
                      weight: FontWeight.w600,
                      color: YbColors.onAccent,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: YbColors.onAccent,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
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
        ColoredBox(color: YbColors.night),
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

/// Memotong sisi kiri fotonya miring.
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
