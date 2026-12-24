import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/platform.dart' show ybMinTap;
import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show YbFitLabel;
import '../../../core/widgets/yb_brand.dart'
    show
        YbCollapsingTitle,
        YbNightBar,
        YbNightHeader,
        YbNightLayout,
        YbSheetHeader;
import '../../../core/widgets/yb_widgets.dart';
import '../data/content_models.dart';
import '../state/content_providers.dart';
import '../widgets/article_body.dart';
import '../widgets/article_card.dart';
import '../widgets/fact_card.dart';
import '../widgets/fact_detail.dart';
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
            padding: EdgeInsets.fromLTRB(16, 20, 16, ybScrollBottom(context)),
            children: [
              // Chip digeser sampai tepi layar, tidak terpotong di tengah.
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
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

/// Isi satu artikel: kepala yang meneruskan kartunya, lalu bacaannya.
class ArticleDetailPage extends ConsumerWidget {
  const ArticleDetailPage({super.key, required this.articleId});

  final String articleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(articleByIdProvider(articleId));
    final article = async.value;
    final title = article?.kind.label ?? 'Artikel';

    final Widget header;
    final Widget body;
    if (article != null && !article.hidden) {
      header = article.kind == ArticleKind.edukasi
          ? FactHeader(article: article)
          : LegendHero(article: article);
      body = _ArticleContent(article: article);
    } else {
      header = YbSheetHeader(child: YbNightBar(title: title));
      body = async.isLoading && !async.hasValue
          ? const Center(child: YbLoading())
          : async.hasError && !async.hasValue
          ? YbEmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Artikel gagal dimuat',
              message: 'Periksa koneksi internet, lalu coba lagi.',
              actionLabel: 'Coba lagi',
              onAction: () => ref.invalidate(articlesProvider),
            )
          : const YbEmptyState(
              icon: Icons.article_outlined,
              title: 'Artikel ini sudah tidak tersedia',
              message:
                  'Mungkin sudah diturunkan tim YukBadmin. Lihat artikel lain.',
            );
    }

    return Scaffold(
      body: YbCollapsingTitle(
        title: title,
        back: true,
        child: ListView(
          padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
          children: [
            header,
            SafeArea(
              top: false,
              bottom: false,
              minimum: const EdgeInsets.symmetric(horizontal: 16),
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: body,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bacaannya, dari baris penulis sampai sumbernya.
class _ArticleContent extends StatelessWidget {
  const _ArticleContent({required this.article});

  final Article article;

  /// Topik edukasi yang punya kategori di Perlengkapan.
  static const _gearTopics = {
    ArticleTopic.raket,
    ArticleTopic.sepatu,
    ArticleTopic.senar,
    ArticleTopic.grip,
  };

  Future<void> _openSource(BuildContext context) async {
    var ok = false;
    try {
      ok = await launchUrl(
        Uri.parse(article.sourceUrl!),
        mode: LaunchMode.inAppBrowserView,
      );
    } catch (_) {
      ok = false;
    }
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tautan sumber tidak bisa dibuka.')),
      );
    }
  }

  /// Daftar jenis menggantikan daftar poin yang isinya sama.
  Widget? _merged(ArticleBullets list) {
    final items = mergeFactItems(article.items, list);
    return items == null ? null : FactItems(items: items, topic: article.topic);
  }

  @override
  Widget build(BuildContext context) {
    final a = article;
    final tips = a.kind == ArticleKind.tips;
    final merged = parseArticleBody(a.body)
        .whereType<ArticleBullets>()
        .any((l) => _merged(l) != null);
    // Foto legenda dan gambar artikel sama-sama wajib menyebut asalnya.
    final credit = a.isLegend && !a.hasPhoto ? '' : a.photoCredit?.trim() ?? '';
    final small = YbText.body(size: 13, color: YbColors.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(a.topic.icon, size: 16, color: YbColors.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${a.topic.label} · ${a.author} · ${articleDate(a.publishedAt)}',
                style: small,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        ArticleBody(a.body, practice: tips, replace: tips ? null : _merged),
        if (a.items.isNotEmpty && !merged) ...[
          const SizedBox(height: 28),
          FactItems(
            items: factItems(a.items),
            topic: a.topic,
            title: a.itemsTitle ?? 'Macam-macam',
          ),
        ],
        if (credit.isNotEmpty || a.hasSource) ...[
          const SizedBox(height: 24),
          Divider(height: 1, thickness: 1, color: YbColors.line),
          if (credit.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(credit, style: small),
            ),
          if (a.hasSource)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _openSource(context),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size(48, ybMinTap),
                  alignment: Alignment.centerLeft,
                ),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: YbFitLabel('Sumber: ${a.sourceName}'),
              ),
            ),
        ],
        if (_gearTopics.contains(a.topic)) ...[
          SizedBox(height: a.hasSource ? 8 : 24),
          OutlinedButton.icon(
            onPressed: () => context.go('/perlengkapan'),
            icon: const Icon(Icons.storefront_outlined),
            label: YbFitLabel(
              'Lihat ${a.topic.label.toLowerCase()} di Perlengkapan',
            ),
          ),
        ],
      ],
    );
  }
}
