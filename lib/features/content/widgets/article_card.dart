import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/auto_carousel.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/content_models.dart';
import '../state/content_providers.dart';
import 'fact_card.dart';
import 'legend_card.dart';

/// Kartu artikel. Tips Legenda memakai kartu pemain ([LegendTipCard]),
/// Tahukah Kamu? memakai [FactCard]. Tips tanpa nama legenda memakai kartu
/// biasa: topik, judul, ringkasan, lalu penulisnya.
class ArticleCard extends StatelessWidget {
  const ArticleCard({
    super.key,
    required this.article,
    required this.width,
    this.height = 330,
    this.alone = false,
  });

  final Article article;
  final double width;

  /// Lihat [LegendTipCard.height] dan [LegendTipCard.alone].
  final double height;
  final bool alone;

  @override
  Widget build(BuildContext context) {
    final a = article;
    if (a.isLegend) {
      return LegendTipCard(
        article: a,
        width: width,
        height: height,
        alone: alone,
      );
    }
    if (a.kind == ArticleKind.edukasi) {
      return FactCard(article: a, width: width);
    }
    final card = YbCard(
      onTap: () => context.push('/artikel/${a.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(a.topic.icon, size: 16, color: YbColors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  a.topic.label,
                  style: YbText.body(
                    size: 13,
                    weight: FontWeight.w600,
                    color: YbColors.primary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            a.title,
            style: YbText.display(size: 17),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Text(
            a.summary,
            style: YbText.body(size: 14, color: YbColors.muted),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          // Kartu sebaris sama tinggi, jadi penulisnya rata bawah.
          const Spacer(),
          const SizedBox(height: 12),
          Text(
            a.hasSource ? 'Sumber: ${a.sourceName}' : a.author,
            style: YbText.body(size: 12, color: YbColors.muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
    return SizedBox(width: width, child: card);
  }
}

/// Seksi Beranda untuk satu jenis artikel: judul dengan "Lihat semua", lalu
/// kartunya, yang bisa digeser dan bergeser sendiri. Tidak tampil kalau belum
/// ada isinya.
class ArticleCarouselSection extends ConsumerWidget {
  const ArticleCarouselSection({super.key, required this.kind, this.topics});

  final ArticleKind kind;

  /// Kalau diisi, hanya artikel dengan topik ini yang tampil.
  final Set<ArticleTopic>? topics;

  static const _max = 6;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = (ref.watch(visibleArticlesProvider(kind)).value ?? const [])
        .where((a) => topics == null || topics!.contains(a.topic))
        .toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: YbSectionTitle(
            kind.label,
            action: 'Lihat semua',
            onAction: () => context.push('/artikel?jenis=${kind.name}'),
          ),
        ),
        const SizedBox(height: 10),
        if (kind == ArticleKind.edukasi)
          _FactCarousel(list.take(_max).toList())
        else
          _TipCarousel(list.take(_max).toList()),
      ],
    );
  }
}

/// Kartu legenda yang digeser. Lebih ramping dan tinggi dari [FactCard].
class _TipCarousel extends StatelessWidget {
  const _TipCarousel(this.articles);

  final List<Article> articles;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.2;
    return YbAutoCarousel(
      itemCount: articles.length,
      itemWidth: (viewport) =>
          (viewport * 0.78).clamp(220.0, large ? 320.0 : 304.0),
      itemBuilder: (_, i, width, _) =>
          ArticleCard(article: articles[i], width: width),
    );
  }
}

/// Kartu Tahukah Kamu? yang digeser. Sisanya ada di "Lihat semua".
class _FactCarousel extends StatelessWidget {
  const _FactCarousel(this.articles);

  final List<Article> articles;

  /// Bagian kartu berikutnya yang mengintip.
  static const _peek = 26.0;

  @override
  Widget build(BuildContext context) => YbAutoCarousel(
    itemCount: articles.length,
    // Tempat untuk bayangan padat kartunya.
    bottomRoom: 6,
    itemWidth: (viewport) => articles.length == 1
        ? viewport - YbAutoCarousel.inset * 2 - FactCardShape.shadow
        : viewport - YbAutoCarousel.inset - 12 - _peek,
    itemBuilder: (_, i, width, _) =>
        FactCard(article: articles[i], width: width),
  );
}
