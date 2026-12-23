import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/content_models.dart';
import '../state/content_providers.dart';
import 'fact_card.dart';
import 'legend_card.dart';

/// Kartu artikel: topik, judul, ringkasan, lalu sumber atau penulis.
/// Seluruh kartu ditekan untuk membuka artikel. Tips dari legenda memakai
/// kartu berfoto ([LegendTipCard] atau [LegendTipRow]).
class ArticleCard extends StatelessWidget {
  const ArticleCard({super.key, required this.article, this.width});

  final Article article;

  /// Lebar tetap untuk baris yang digeser. Null berarti selebar induknya.
  final double? width;

  @override
  Widget build(BuildContext context) {
    final a = article;
    if (a.isLegend) {
      return width == null
          ? LegendTipRow(article: a)
          : LegendTipCard(article: a, width: width!);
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
          // Di baris yang digeser, kartu sama tinggi dan penulis rata bawah.
          if (width != null) const Spacer(),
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
    return width == null ? card : SizedBox(width: width, child: card);
  }
}

/// Seksi Beranda untuk satu jenis artikel: judul dengan "Lihat semua", lalu
/// kartu pemain yang digeser (Tips Legenda) atau satu kartu tanya dan dua baris
/// pendek (Tahukah Kamu?). Tidak tampil kalau belum ada isinya.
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
    final shown = list.take(_max).toList();
    // Kartu legenda lebih ramping dan tinggi, seperti kartu pemain.
    final screen = MediaQuery.sizeOf(context).width;
    final cardWidth = (screen * 0.56).clamp(190.0, 230.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: YbSectionTitle(
            kind.label,
            action: 'Lihat semua',
            onAction: () => context.push('/artikel?jenis=${kind.name}'),
          ),
        ),
        const SizedBox(height: 10),
        if (kind == ArticleKind.edukasi)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 19, 0),
            child: _FactGroup(list),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, a) in shown.indexed) ...[
                    if (i > 0) const SizedBox(width: 12),
                    ArticleCard(article: a, width: cardWidth),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Kartu tanya untuk satu fakta, lalu dua fakta lain sebagai baris pendek.
class _FactGroup extends StatelessWidget {
  const _FactGroup(this.articles);

  final List<Article> articles;

  @override
  Widget build(BuildContext context) {
    // Yang judulnya pertanyaan lebih cocok jadi kartu tanya.
    final quiz =
        articles.where((a) => a.isQuestion).firstOrNull ?? articles.first;
    final rest = articles.where((a) => a.id != quiz.id).take(2).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FactQuizCard(article: quiz),
        if (rest.isNotEmpty) ...[
          const SizedBox(height: 17),
          YbGroup(
            children: [
              for (final a in rest)
                YbListRow(
                  icon: a.topic.icon,
                  title: a.title,
                  onTap: () => context.push('/artikel/${a.id}'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
