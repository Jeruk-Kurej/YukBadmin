import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/auto_carousel.dart';
import '../../../core/widgets/mascot.dart' show MascotPose;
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
      return width == null
          ? LayoutBuilder(
              builder: (_, box) =>
                  FactListCard(article: a, width: box.maxWidth),
            )
          : FactListCard(article: a, width: width!);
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
/// kartu pemain (Tips Legenda) atau kartu tanya dan dua fakta pendek (Tahukah
/// Kamu?). Kartunya bisa digeser dan bergeser sendiri. Tidak tampil kalau
/// belum ada isinya.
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
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: YbSectionTitle(
            kind.label,
            action: 'Lihat semua',
            onAction: () => context.push('/artikel?jenis=${kind.name}'),
          ),
        ),
        const SizedBox(height: 10),
        if (kind == ArticleKind.edukasi)
          _FactGroup(list)
        else
          _TipCarousel(list.take(_max).toList()),
      ],
    );
  }
}

/// Kartu pemain yang digeser. Lebih ramping dan tinggi dari kartu tanya.
class _TipCarousel extends StatelessWidget {
  const _TipCarousel(this.articles);

  final List<Article> articles;

  @override
  Widget build(BuildContext context) {
    // Huruf besar butuh kartu lebih lebar supaya judulnya muat dua baris.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.2;
    return YbAutoCarousel(
      itemCount: articles.length,
      itemWidth: (viewport) =>
          (viewport * (large ? 0.7 : 0.56)).clamp(190.0, large ? 280.0 : 230.0),
      itemBuilder: (_, i, width, _) =>
          ArticleCard(article: articles[i], width: width),
    );
  }
}

/// Kartu tanya yang digeser, lalu dua fakta lain sebagai kartu pendek.
class _FactGroup extends StatelessWidget {
  const _FactGroup(this.articles);

  final List<Article> articles;

  static const _maxQuiz = 5;

  /// Pose berganti tiap kartu supaya tidak terasa mengulang. Melambai hanya
  /// untuk ajakan tur, yang bisa tampil di layar yang sama.
  static const _poses = [
    MascotPose.jelasin,
    MascotPose.tunjuk,
    MascotPose.ajak,
    MascotPose.tunjukBawah,
    MascotPose.tunjuk,
  ];

  /// Bagian kartu berikutnya yang mengintip.
  static const _peek = 26.0;

  @override
  Widget build(BuildContext context) {
    // Yang judulnya pertanyaan lebih cocok jadi kartu tanya.
    final sorted = [
      ...articles.where((a) => a.isQuestion),
      ...articles.where((a) => !a.isQuestion),
    ];
    final short = sorted.length >= 4 ? 2 : 0;
    final quiz = sorted.take((sorted.length - short).clamp(1, _maxQuiz));
    final rest = sorted.skip(quiz.length).take(short);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YbAutoCarousel(
          itemCount: quiz.length,
          // Ruang untuk bayangan padat kartu.
          bottomRoom: 6,
          itemWidth: (viewport) => quiz.length == 1
              ? viewport - YbAutoCarousel.inset * 2 - 3
              : viewport - YbAutoCarousel.inset - 12 - _peek,
          itemBuilder: (_, i, width, active) => FactQuizCard(
            article: quiz.elementAt(i),
            width: width,
            pose: _poses[i % _poses.length],
            active: active,
          ),
        ),
        for (final a in rest)
          Padding(
            padding: EdgeInsets.fromLTRB(16, a == rest.first ? 14 : 10, 16, 0),
            child: FactMiniCard(article: a),
          ),
      ],
    );
  }
}
