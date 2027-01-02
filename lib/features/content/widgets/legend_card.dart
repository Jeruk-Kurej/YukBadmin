import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show ybFitLines, ybFitSize;
import '../../../core/widgets/photo.dart'
    show PhotoPlace, YbPhoto, ZoomablePhoto;
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/yb_brand.dart' show YbNightBar, YbSheetHeader;
import '../../../core/widgets/yb_widgets.dart' show YbBackButton;
import '../../manage/data/manage_models.dart' show initialsOf;
import '../data/content_models.dart';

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

/// Teks yang selalu memakai ruang [lines] baris, walau isinya lebih pendek atau
/// kosong. Kalau huruf HP dibesarkan dan tidak muat, hurufnya mengecil lagi,
/// paling kecil ukuran aslinya. Selebihnya dipotong dengan titik-titik.
class _Lines extends StatelessWidget {
  const _Lines(
    this.text, {
    required this.lines,
    required this.style,
    required this.width,
  });

  final String text;
  final int lines;
  final TextStyle style;
  final double width;

  @override
  Widget build(BuildContext context) {
    final size = ybFitLines(
      context,
      text,
      style,
      width,
      maxLines: lines,
      from: MediaQuery.textScalerOf(context).scale(style.fontSize!),
      min: style.fontSize!,
    );
    return Stack(
      children: [
        // Baris kosong menahan tingginya, supaya semua kartu sejajar.
        Text(List.filled(lines, ' ').join('\n'), style: style, maxLines: lines),
        Text(
          text,
          style: style.copyWith(fontSize: size),
          textScaler: TextScaler.noScaling,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

/// Kartu Tips Legenda: foto penuh, nama berhuruf papan skor limau, lalu
/// tipsnya.
class LegendTipCard extends StatelessWidget {
  const LegendTipCard({
    super.key,
    required this.article,
    required this.width,
    this.height = 330,
    this.alone = false,
  });

  final Article article;
  final double width;

  /// Tinggi terkecilnya. Huruf HP yang besar bisa menambahnya.
  final double height;

  /// Satu-satunya kartu di barisnya. Yang berdampingan memakai ruang tulisan
  /// yang sama banyak, supaya nama-namanya sejajar.
  final bool alone;

  /// Kolom sempit di halaman daftar: hurufnya sedikit lebih kecil dan judulnya
  /// boleh tiga baris.
  bool get _narrow => width < 200;

  static TextStyle _titleStyle(bool narrow) => YbText.display(
    size: narrow ? 15 : 17,
    color: YbColors.onNight,
    height: 1.22,
  );

  @override
  Widget build(BuildContext context) => YbSharedSource(
    builder: (context, tag) {
      void open() => context.push('/artikel/${article.id}', extra: tag);
      const edge = BorderSide.none;
      final radius = BorderRadius.circular(14);
      return SizedBox(
        width: width,
        child: Semantics(
          button: true,
          label: 'Tips ${article.personName}: ${article.title}',
          excludeSemantics: true,
          onTap: open,
          child: Material(
            color: YbColors.night,
            shape: RoundedRectangleBorder(borderRadius: radius, side: edge),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                YbShared(
                  tag: tag,
                  back: ColoredBox(color: YbColors.night),
                  radius: radius,
                  edge: edge,
                  // Tanpa foto, inisialnya tetap di atas teks.
                  picture: Padding(
                    padding: EdgeInsets.only(
                      bottom: article.hasPhoto ? 0 : 110,
                    ),
                    child: LegendPortrait(article: article),
                  ),
                  shades: [
                    BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.38, 0.82],
                        colors: [
                          YbColors.night.withValues(alpha: 0),
                          YbColors.night.withValues(alpha: 0.95),
                        ],
                      ),
                    ),
                  ],
                  over: _words(context),
                ),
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
      );
    },
  );

  Widget _words(BuildContext context) {
    final a = article;
    final text = width - 30;
    final feats = YbText.body(
      size: 12,
      color: YbColors.onNight.withValues(alpha: 0.85),
    );
    final roomy = text / MediaQuery.textScalerOf(context).scale(1) > 250;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Padding(
        // Ruang untuk wajah di atas teks.
        padding: EdgeInsets.fromLTRB(16, height * 0.42, 14, 15),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            YbSharedMark(
              child: LegendName(
                a.personName!,
                size: _narrow ? 22 : 34,
                width: text,
              ),
            ),
            const SizedBox(height: 4),
            if (alone)
              Text(
                legendQuote(a),
                style: _titleStyle(_narrow),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              )
            else
              _Lines(
                legendQuote(a),
                lines: _narrow ? 3 : 2,
                width: text,
                style: _titleStyle(_narrow),
              ),
            const SizedBox(height: 6),
            if (alone)
              Text(
                legendFeats(a.personRole),
                style: feats,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              )
            else
              _Lines(
                legendFeats(a.personRole),
                lines: roomy ? 1 : 2,
                width: text,
                style: feats,
              ),
          ],
        ),
      ),
    );
  }
}

/// Nama legenda dengan huruf papan skor limau. Nama yang panjang mengecil
/// dulu, baru dipotong; tinggi barisnya tetap.
class LegendName extends StatelessWidget {
  const LegendName(
    this.name, {
    super.key,
    required this.size,
    required this.width,
  });

  final String name;
  final double size;

  /// Ruang yang tersedia.
  final double width;

  @override
  Widget build(BuildContext context) {
    final style = YbText.score(size: size, color: YbColors.accent);
    return Stack(
      alignment: Alignment.centerLeft,
      children: [
        // Baris kosong menahan tingginya, supaya semua nama sejajar.
        Text(' ', style: style),
        Text(
          name,
          style: style.copyWith(
            fontSize: ybFitSize(context, [name], style, width, min: 15),
          ),
          textScaler: TextScaler.noScaling,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

/// Kepala Detail Tips Legenda: foto legendanya dari puncak layar, lalu nama,
/// pesan, dan prestasinya di tepi bawah foto. Tanpa foto: bilah judul biasa.
class LegendHero extends StatelessWidget {
  const LegendHero({super.key, required this.article, this.tag});

  final Article article;

  /// Penanda kartu yang dibuka (lihat [YbShared]).
  final String? tag;

  /// Tinggi fotonya di bawah status bar.
  static double photoHeight(BuildContext context) =>
      math.min(456, MediaQuery.sizeOf(context).height * 0.58);

  @override
  Widget build(BuildContext context) {
    final a = article;
    final role = a.personRole?.trim() ?? '';
    final height = photoHeight(context);
    return YbSheetHeader(
      tag: tag,
      coverHeight: height,
      cover: !a.hasPhoto
          ? null
          : ZoomablePhoto(
              paths: [a.photoPath],
              label: 'Perbesar foto ${a.personName ?? a.title}',
              place: const PhotoPlace(alignment: Alignment.topCenter),
              child: LegendPortrait(article: a, initialsSize: 96),
            ),
      padding: const EdgeInsets.fromLTRB(20, YbSheetHeader.topGap, 20, 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: a.hasPhoto ? height - YbSheetHeader.topGap - 20 : 0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (a.hasPhoto)
              const YbPhotoBack()
            else ...[
              YbNightBar(title: a.kind.label),
              const SizedBox(height: 20),
            ],
            // Menekan di antara tulisannya tetap memperbesar foto.
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Ruang untuk wajahnya kalau tulisannya panjang.
                if (a.hasPhoto) const SizedBox(height: 120),
                if (a.isLegend) ...[
                  YbSharedMark(
                    child: LegendName(
                      a.personName!,
                      size: 44,
                      width: MediaQuery.sizeOf(context).width - 40,
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
                Semantics(
                  header: true,
                  child: Text(
                    legendQuote(a),
                    style: YbText.display(
                      size: 27,
                      color: YbColors.onNight,
                      height: 1.12,
                    ),
                  ),
                ),
                if (a.isLegend && role.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    role,
                    style: YbText.body(size: 13, color: YbColors.onNight),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Tombol kembali bulat gelap di sudut foto kepala artikel.
class YbPhotoBack extends StatelessWidget {
  const YbPhotoBack({super.key});

  @override
  Widget build(BuildContext context) => const Align(
    alignment: Alignment.topLeft,
    child: SizedBox(height: 48, child: YbBackButton(onPhoto: true)),
  );
}
