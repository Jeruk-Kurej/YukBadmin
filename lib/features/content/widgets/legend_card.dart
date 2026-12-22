import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/photo.dart' show YbPhoto, ZoomablePhoto;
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

/// Kartu Tips Legenda di baris Beranda: foto di atas, kutipan singkat,
/// lalu nama dan prestasi legenda.
class LegendTipCard extends StatelessWidget {
  const LegendTipCard({super.key, required this.article, required this.width});

  final Article article;
  final double width;

  @override
  Widget build(BuildContext context) {
    final a = article;
    final soft = YbColors.onNight.withValues(alpha: 0.75);
    return SizedBox(
      width: width,
      child: Semantics(
        button: true,
        label: 'Tips ${a.personName}: ${a.title}',
        excludeSemantics: true,
        onTap: () => context.push('/artikel/${a.id}'),
        // Poster bertepi limau. Isinya tidak berubah.
        child: Material(
          color: YbColors.night,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(YbRadius.lg),
            side: BorderSide(color: YbColors.accent, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push('/artikel/${a.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 168,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      LegendPortrait(article: a),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.45, 1],
                            colors: [
                              YbColors.night.withValues(alpha: 0),
                              YbColors.night,
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 12,
                        top: 12,
                        child: _TopicPill(topic: a.topic),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '“',
                          style: YbText.hero(
                            size: 34,
                            color: YbColors.accent,
                          ).copyWith(height: 0.9),
                        ),
                        Text(
                          legendQuote(a),
                          style: YbText.display(
                            size: 16,
                            color: YbColors.onNight,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const Spacer(),
                        const SizedBox(height: 12),
                        Text(
                          a.personName!,
                          style: YbText.body(
                            size: 14,
                            weight: FontWeight.w700,
                            color: YbColors.onNight,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (a.personRole != null)
                          Text(
                            a.personRole!,
                            style: YbText.body(size: 12, color: soft),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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

/// Foto besar di Detail tips legenda, dengan nama, prestasi, dan asal foto.
/// Tekan foto untuk melihatnya penuh.
class LegendHero extends StatelessWidget {
  const LegendHero({super.key, required this.article});

  final Article article;

  @override
  Widget build(BuildContext context) {
    final a = article;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(YbRadius.lg),
          child: SizedBox(
            height: 300,
            child: Stack(
              fit: StackFit.expand,
              children: [
                LegendPortrait(article: a, initialsSize: 96),
                IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.5, 1],
                        colors: [
                          YbColors.night.withValues(alpha: 0),
                          YbColors.night.withValues(alpha: 0.92),
                        ],
                      ),
                    ),
                  ),
                ),
                if (a.hasPhoto)
                  Positioned.fill(
                    child: ZoomablePhoto(
                      paths: [a.photoPath],
                      label: 'Perbesar foto ${a.personName}',
                      child: const SizedBox.expand(),
                    ),
                  ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: IgnorePointer(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.personName!,
                          style: YbText.hero(size: 30, color: YbColors.onNight),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (a.personRole != null)
                          Text(
                            a.personRole!,
                            style: YbText.body(
                              size: 14,
                              weight: FontWeight.w600,
                              color: YbColors.accent,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (a.hasPhoto && a.photoCredit != null) ...[
          const SizedBox(height: 6),
          Text(
            a.photoCredit!,
            style: YbText.body(size: 12, color: YbColors.muted),
            textAlign: TextAlign.end,
          ),
        ],
      ],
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
