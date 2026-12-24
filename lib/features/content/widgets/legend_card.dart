import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show ybFitLines, ybFitSize;
import '../../../core/widgets/photo.dart' show YbPhoto, ZoomablePhoto;
import '../../../core/widgets/yb_brand.dart' show YbNightBar, YbSheetHeader;
import '../../manage/data/manage_models.dart' show initialsOf;
import '../data/content_models.dart';
import 'fact_detail.dart' show NightFade;

/// Foto wajah legenda. Tanpa foto: inisial besar di latar gelap, supaya
/// kartu tetap terasa seperti kartu pemain.
class LegendPortrait extends StatelessWidget {
  const LegendPortrait({super.key, required this.article, this.initialsSize});

  final Article article;
  final double? initialsSize;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: YbBrand.nightRaised,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              initialsOf(article.personName ?? article.title),
              style: YbText.hero(
                size: initialsSize ?? 64,
                color: YbColors.accent,
              ),
            ),
          ),
        ),
      ),
    );
    return YbPhoto(
      path: article.photoPath,
      alignment: Alignment.topCenter,
      fallback: fallback,
    );
  }
}

/// Pesan singkat untuk kartu: judul tanpa "Nama: " di depannya, diawali
/// huruf besar.
String legendQuote(Article a) {
  final t = a.title.contains(': ')
      ? a.title.substring(a.title.indexOf(': ') + 2)
      : a.title;
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}

/// Prestasi untuk kartu: paling banyak dua yang pertama kalau tertulis
/// sebagai daftar. Selengkapnya ada di artikelnya.
String legendFeats(String? role) => (role ?? '')
    .split(RegExp(r'\s*[;,•·\n]\s*'))
    .where((f) => f.trim().isNotEmpty)
    .take(2)
    .join(', ');

/// Teks yang selalu memakai ruang dua baris, walau isinya hanya satu atau
/// kosong. Kalau huruf HP dibesarkan dan tidak muat, hurufnya mengecil lagi,
/// paling kecil ukuran aslinya. Selebihnya dipotong dengan titik-titik.
class _TwoLines extends StatelessWidget {
  const _TwoLines(this.text, {required this.style, required this.width});

  final String text;
  final TextStyle style;
  final double width;

  @override
  Widget build(BuildContext context) {
    final size = ybFitLines(
      context,
      text,
      style,
      width,
      maxLines: 2,
      from: MediaQuery.textScalerOf(context).scale(style.fontSize!),
      min: style.fontSize!,
    );
    return Stack(
      children: [
        // Dua baris kosong menahan tingginya, supaya semua kartu sejajar.
        Text(' \n ', style: style, maxLines: 2),
        Text(
          text,
          style: style.copyWith(fontSize: size),
          textScaler: TextScaler.noScaling,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

/// Kartu Tips Legenda di baris Beranda, seperti kartu pemain: foto penuh,
/// nama di pita limau miring, lalu tipsnya. Ruang teksnya tetap, jadi pita
/// nama semua kartu sejajar.
class LegendTipCard extends StatelessWidget {
  const LegendTipCard({super.key, required this.article, required this.width});

  final Article article;
  final double width;

  /// Kolom sempit di halaman daftar: hurufnya sedikit lebih kecil supaya
  /// judulnya tetap muat di dua baris.
  bool get _narrow => width < 180;

  @override
  Widget build(BuildContext context) {
    final a = article;
    final right = _narrow ? 8.0 : 14.0;
    return SizedBox(
      width: width,
      child: Semantics(
        button: true,
        label: 'Tips ${a.personName}: ${a.title}',
        excludeSemantics: true,
        onTap: () => context.push('/artikel/${a.id}'),
        child: Material(
          color: YbColors.night,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(YbRadius.lg),
            side: BorderSide(color: YbDepth.popEdge, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push('/artikel/${a.id}'),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 308),
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  // Tanpa foto, inisialnya tetap di atas teks.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    bottom: a.hasPhoto ? 0 : 120,
                    child: LegendPortrait(article: a),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.3, 0.62, 1],
                          colors: [
                            YbColors.night.withValues(alpha: 0),
                            YbColors.night.withValues(alpha: 0.86),
                            YbColors.night,
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    top: 12,
                    child: _TopicPill(topic: a.topic),
                  ),
                  Padding(
                    // Ruang untuk wajah di atas teks.
                    padding: const EdgeInsets.only(top: 148, bottom: 16),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _NameRibbon(
                          a.personName!,
                          size: _narrow ? 14 : 17,
                          width: width,
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(14, 10, right, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _TwoLines(
                                legendQuote(a),
                                width: width - 14 - right,
                                style: YbText.display(
                                  size: _narrow ? 13 : 16,
                                  color: YbColors.onNight,
                                ),
                              ),
                              const SizedBox(height: 6),
                              _TwoLines(
                                legendFeats(a.personRole),
                                width: width - 14 - right,
                                style: YbText.body(
                                  size: 12,
                                  color: YbColors.onNight.withValues(
                                    alpha: 0.78,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Nama legenda di pita limau yang ujungnya miring. Nama yang panjang
/// hurufnya mengecil dulu, baru dipotong; tinggi pitanya tetap.
class _NameRibbon extends StatelessWidget {
  const _NameRibbon(this.name, {required this.size, required this.width});

  static const _padding = EdgeInsets.fromLTRB(14, 5, 26, 6);

  final String name;
  final double size;

  /// Batas terpanjang pita ini.
  final double width;

  @override
  Widget build(BuildContext context) {
    final style = YbText.display(size: size, color: YbColors.onAccent);
    return ClipPath(
      clipper: const _RibbonClipper(),
      child: Container(
        color: YbColors.accent,
        padding: _padding,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            // Baris kosong menahan tingginya, supaya semua pita sejajar.
            Text(' ', style: style),
            Text(
              name,
              style: style.copyWith(
                fontSize: ybFitSize(
                  context,
                  [name],
                  style,
                  width - _padding.horizontal,
                  min: 12,
                ),
              ),
              textScaler: TextScaler.noScaling,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _RibbonClipper extends CustomClipper<Path> {
  const _RibbonClipper();

  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width - 14, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_RibbonClipper old) => false;
}

/// Baris Tips Legenda di halaman daftar: foto kecil di kiri.
class LegendTipRow extends StatelessWidget {
  const LegendTipRow({super.key, required this.article});

  final Article article;

  @override
  Widget build(BuildContext context) {
    final a = article;
    final soft = YbColors.onNight.withValues(alpha: 0.75);
    return Semantics(
      button: true,
      label: 'Tips ${a.personName}: ${a.title}',
      excludeSemantics: true,
      onTap: () => context.push('/artikel/${a.id}'),
      child: Material(
        color: YbColors.night,
        borderRadius: BorderRadius.circular(YbRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/artikel/${a.id}'),
          // Tinggi kartu mengikuti teks (minimal 124); foto mengisi sisi
          // kiri setinggi kartu. Tanpa IntrinsicHeight, karena foto yang
          // memenuhi ruang tidak punya tinggi bawaan.
          child: Stack(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 124),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(96 + 14, 14, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _TopicPill(topic: a.topic),
                      const SizedBox(height: 8),
                      Text(
                        a.title,
                        style: YbText.display(
                          size: 16,
                          color: YbColors.onNight,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        [a.personName, a.personRole].nonNulls.join(' · '),
                        style: YbText.body(size: 12, color: soft),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 96,
                child: LegendPortrait(article: a, initialsSize: 36),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kepala Detail Tips Legenda: foto legendanya di puncak layar (kalau ada),
/// nama di pita limau yang menempel di tepi layar, lalu pesan dan prestasinya.
/// Pita yang sama dengan kartunya, jadi terasa sebagai kartu yang dibuka.
class LegendHero extends StatelessWidget {
  const LegendHero({super.key, required this.article});

  final Article article;

  static const _photo = 320.0;

  @override
  Widget build(BuildContext context) {
    final a = article;
    final role = a.personRole?.trim() ?? '';
    return YbSheetHeader(
      padding: const EdgeInsets.fromLTRB(0, YbSheetHeader.topGap, 0, 20),
      coverHeight: _photo,
      cover: !a.hasPhoto
          ? null
          : ZoomablePhoto(
              paths: [a.photoPath],
              label: 'Perbesar foto ${a.personName ?? a.title}',
              child: Stack(
                fit: StackFit.expand,
                children: [
                  LegendPortrait(article: a, initialsSize: 96),
                  const NightFade(),
                ],
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: YbNightBar(title: a.kind.label),
          ),
          SizedBox(height: a.hasPhoto ? _photo - 126 : 20),
          if (a.isLegend) ...[
            // Panjangnya mengikuti nama, paling jauh menyisakan tepi kanan.
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: _NameRibbon(
                a.personName!,
                size: 20,
                width: MediaQuery.sizeOf(context).width - 16,
              ),
            ),
            const SizedBox(height: 14),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    legendQuote(a),
                    style: YbText.hero(size: 28, color: YbColors.onNight),
                  ),
                ),
                if (a.isLegend && role.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    role,
                    style: YbText.body(
                      size: 14,
                      color: YbColors.onNight.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TopicPill extends StatelessWidget {
  const _TopicPill({required this.topic});

  final ArticleTopic topic;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: YbColors.night.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(YbRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(topic.icon, size: 13, color: YbColors.accent),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              topic.label,
              style: YbText.body(
                size: 12,
                weight: FontWeight.w700,
                color: YbColors.onNight,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
