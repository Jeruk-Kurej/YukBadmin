import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart'
    show YbCollapsingTitle, YbNightHeader, YbNightLayout;
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/pages/manage_widgets.dart' show PageHeader;
import '../data/content_models.dart';
import '../state/content_providers.dart';
import '../widgets/article_body.dart';
import '../widgets/article_card.dart';
import '../widgets/fact_card.dart';
import '../widgets/legend_card.dart';

/// Semua Tips atau Edukasi yang tayang, bisa disaring per topik.
class ArticleListPage extends ConsumerStatefulWidget {
  const ArticleListPage({super.key, required this.kind});

  final ArticleKind kind;

  @override
  ConsumerState<ArticleListPage> createState() => _ArticleListPageState();
}

class _ArticleListPageState extends ConsumerState<ArticleListPage> {
  ArticleTopic? _topic;

  @override
  Widget build(BuildContext context) {
    final articles = ref.watch(visibleArticlesProvider(widget.kind));
    final shown = (articles.value ?? const <Article>[])
        .where((a) => _topic == null || a.topic == _topic)
        .toList();

    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: widget.kind.label,
          bottom: Text(switch (widget.kind) {
            ArticleKind.tips =>
              'Pesan para legenda, diringkas untuk latihanmu.',
            ArticleKind.edukasi => 'Fakta singkat seputar badminton.',
          }),
        ),
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (i, t) in <ArticleTopic?>[
                      null,
                      ...ArticleTopic.of(widget.kind),
                    ].indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      YbChoiceChip(
                        label: t?.label ?? 'Semua',
                        icon: t?.icon ?? Icons.apps_rounded,
                        selected: _topic == t,
                        onTap: () => setState(() => _topic = t),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (articles.isLoading && !articles.hasValue)
                const YbListSkeleton(itemHeight: 96)
              else if (articles.hasError && !articles.hasValue)
                YbEmptyState(
                  icon: Icons.cloud_off_outlined,
                  title: '${widget.kind.label} gagal dimuat',
                  message: 'Periksa koneksi internet, lalu coba lagi.',
                  actionLabel: 'Coba lagi',
                  onAction: () => ref.invalidate(articlesProvider),
                )
              else if (shown.isEmpty)
                YbEmptyState(
                  icon: Icons.article_outlined,
                  title: _topic == null
                      ? 'Belum ada ${widget.kind.phrase}'
                      : 'Belum ada artikel ${_topic!.label.toLowerCase()}',
                  message: _topic == null
                      ? 'Tim YukBadmin sedang menyiapkannya. Cek lagi nanti.'
                      : 'Pilih topik lain atau lihat semua.',
                  actionLabel: _topic == null ? null : 'Lihat semua',
                  onAction: _topic == null
                      ? null
                      : () => setState(() => _topic = null),
                )
              else
                _ArticleGrid(articles: shown),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tips Legenda: kartu yang sama dengan di Beranda, disusun dua kolom.
/// Tahukah Kamu?: satu kartu tanya pembuka, lalu kartu berfoto sebahasa.
class _ArticleGrid extends StatelessWidget {
  const _ArticleGrid({required this.articles});

  final List<Article> articles;

  static const _gap = 12.0;

  /// Lebar kolom terkecil yang masih nyaman dibaca. Kartu Tahukah Kamu?
  /// melebar, jadi baru dua kolom di tablet.
  static const _minTip = 150.0;
  static const _minFact = 300.0;

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.2;
    final facts = articles.first.kind == ArticleKind.edukasi;
    return LayoutBuilder(
      builder: (context, constraints) {
        final full = constraints.maxWidth;
        final half = (full - _gap) / 2;
        final twoColumns = !largeText && half >= (facts ? _minFact : _minTip);
        final columns = twoColumns ? 2 : 1;
        final width = twoColumns ? half : full;
        final rest = facts ? articles.skip(1).toList() : articles;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (facts) ...[
              // Maskot hanya di kartu pembuka. Sisa 3 untuk bayangannya.
              FactQuizCard(
                article: articles.first,
                width: full - 3,
                showTopic: true,
              ),
              if (rest.isNotEmpty) const SizedBox(height: _gap + 5),
            ],
            for (var i = 0; i < rest.length; i += columns) ...[
              if (i > 0) const SizedBox(height: _gap),
              // Kartu sebaris sama tinggi.
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = 0; j < columns; j++) ...[
                      if (j > 0) const SizedBox(width: _gap),
                      if (i + j < rest.length)
                        ArticleCard(article: rest[i + j], width: width)
                      else
                        SizedBox(width: width),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Isi satu artikel, dengan kartu sumber kalau ada.
class ArticleDetailPage extends ConsumerWidget {
  const ArticleDetailPage({super.key, required this.articleId});

  final String articleId;

  /// Topik edukasi yang punya kategori di Perlengkapan.
  static const _gearTopics = {
    ArticleTopic.raket,
    ArticleTopic.sepatu,
    ArticleTopic.senar,
    ArticleTopic.grip,
  };

  Future<void> _openSource(BuildContext context, String url) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView);
    } catch (_) {
      ok = false;
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tautan sumber tidak bisa dibuka.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(articleByIdProvider(articleId));
    final article = async.value;

    Widget body;
    if (async.isLoading && !async.hasValue) {
      body = const Center(child: YbLoading());
    } else if (async.hasError && !async.hasValue) {
      body = YbEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Artikel gagal dimuat',
        message: 'Periksa koneksi internet, lalu coba lagi.',
        actionLabel: 'Coba lagi',
        onAction: () => ref.invalidate(articlesProvider),
      );
    } else if (article == null || article.hidden) {
      body = const YbEmptyState(
        icon: Icons.article_outlined,
        title: 'Artikel ini sudah tidak tersedia',
        message: 'Mungkin sudah diturunkan tim YukBadmin. Lihat artikel lain.',
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (article.isLegend) ...[
            LegendHero(article: article),
            const SizedBox(height: 16),
          ] else if (article.kind == ArticleKind.edukasi &&
              article.hasCover) ...[
            FactCover(article: article),
            const SizedBox(height: 16),
          ],
          YbTag(article.topic.label, icon: article.topic.icon),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text(article.title, style: YbText.hero(size: 28)),
          ),
          const SizedBox(height: 8),
          Text(
            '${article.author} · ${articleDate(article.publishedAt)}',
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
          const SizedBox(height: 20),
          ArticleBody(article.body),
          if (article.items.isNotEmpty) ...[
            const SizedBox(height: 24),
            FactItemsSection(article: article),
          ],
          // Kredit foto Tahukah Kamu? (foto legenda punya kreditnya sendiri).
          if (!article.isLegend &&
              (article.photoCredit?.trim().isNotEmpty ?? false)) ...[
            const SizedBox(height: 12),
            Text(
              article.photoCredit!.trim(),
              style: YbText.body(size: 12, color: YbColors.muted),
            ),
          ],
          if (article.hasSource) ...[
            const SizedBox(height: 24),
            YbGroup(
              children: [
                YbListRow(
                  icon: Icons.link_rounded,
                  title: 'Sumber',
                  subtitle: article.sourceName,
                  trailing: Icon(
                    Icons.open_in_new_rounded,
                    size: 20,
                    color: YbColors.muted,
                  ),
                  onTap: () => _openSource(context, article.sourceUrl!),
                ),
              ],
            ),
          ],
          if (_gearTopics.contains(article.topic)) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => context.go('/perlengkapan'),
                icon: const Icon(Icons.storefront_outlined),
                label: Text(
                  'Lihat ${article.topic.label.toLowerCase()} di Perlengkapan',
                ),
              ),
            ),
          ],
        ],
      );
    }

    return Scaffold(
      body: YbCollapsingTitle(
        title: article?.kind.label ?? 'Artikel',
        back: true,
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              PageHeader(title: article?.kind.label ?? 'Artikel'),
              const SizedBox(height: 16),
              body,
            ],
          ),
        ),
      ),
    );
  }
}
