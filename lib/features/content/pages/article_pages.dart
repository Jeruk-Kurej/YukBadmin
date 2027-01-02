import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/platform.dart' show ybMinTap;
import '../../../app/theme.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/fit_text.dart' show YbFitLabel;
import '../../../core/widgets/mascot.dart' show MascotPose;
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/shared.dart' show YbShared;
import '../../../core/widgets/tab_back.dart' show YbFresh, YbFreshRow;
import '../../../core/widgets/yb_brand.dart'
    show YbCollapsingTitle, YbNightBar, YbNightSegmented, YbSheetHeader;
import '../../../core/widgets/yb_widgets.dart';
import '../data/article_text.dart' show ArticleBullets, parseArticleBody;
import '../data/content_models.dart';
import '../state/content_providers.dart';
import '../widgets/article_body.dart';
import '../widgets/article_card.dart';
import '../widgets/fact_card.dart' show FactCardShape;
import '../widgets/fact_detail.dart';
import '../widgets/fact_items.dart'
    show FactItems, FactNumber, factItems, mergeFactItems;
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
    final all = articles.value ?? const <Article>[];
    final shown = [
      for (final a in all)
        if (_topic == null || a.topic == _topic) a,
    ];
    final facts = widget.kind == ArticleKind.edukasi;

    return Scaffold(
      body: YbCollapsingTitle(
        title: widget.kind.label,
        back: true,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: YbSheetHeader(
                padding: const EdgeInsets.fromLTRB(
                  20,
                  YbSheetHeader.topGap,
                  20,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    YbNightBar(title: widget.kind.label),
                    YbNightSegmented<ArticleTopic?>(
                      options: [
                        (null, 'Semua'),
                        for (final t in ArticleTopic.of(widget.kind))
                          (t, t.label),
                      ],
                      selected: _topic,
                      onChanged: (t) => setState(() => _topic = t),
                    ),
                  ],
                ),
              ),
            ),
            if (articles.isLoading && !articles.hasValue)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: YbLoading()),
              )
            else if (articles.hasError && !articles.hasValue)
              SliverFillRemaining(
                hasScrollBody: false,
                child: YbOffline(
                  onRetry: () => ref.invalidate(articlesProvider),
                ),
              )
            else if (shown.isEmpty)
              SliverToBoxAdapter(
                child: YbCourtEmpty(
                  title: _topic == null
                      ? 'Belum ada ${widget.kind.phrase}'
                      : 'Belum ada artikel ${_topic!.label.toLowerCase()}',
                  message: _topic == null
                      ? 'Cek lagi nanti.'
                      : 'Pilih topik lain atau lihat semua.',
                  pose: MascotPose.jelasin,
                  actionLabel: _topic == null ? null : 'Lihat semua',
                  onAction: _topic == null
                      ? null
                      : () => setState(() => _topic = null),
                ),
              )
            else
              SliverSafeArea(
                top: false,
                bottom: false,
                sliver: SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    facts ? 20 : 18,
                    20,
                    ybScrollBottom(context),
                  ),
                  sliver: SliverToBoxAdapter(
                    child: YbFresh(
                      on: _topic,
                      child: YbFreshRow(
                        child: facts
                            ? _FactList(articles: shown)
                            : _TipList(articles: shown),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tahukah Kamu?: semua kartunya satu bentuk, melebar. Dua kolom di tablet.
class _FactList extends StatelessWidget {
  const _FactList({required this.articles});

  final List<Article> articles;

  static const _gap = 20.0;

  /// Lebar kolom terkecil yang masih nyaman dibaca.
  static const _min = 300.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final full = box.maxWidth - FactCardShape.shadow;
      final half = (full - _gap) / 2;
      final columns = half >= _min ? 2 : 1;
      return Wrap(
        spacing: _gap,
        runSpacing: _gap,
        children: [
          for (final a in articles)
            ArticleCard(article: a, width: columns == 2 ? half : full),
        ],
      );
    },
  );
}

/// Tips Legenda: satu kartu besar, dua berdampingan, lalu besar lagi. Di layar
/// sempit atau huruf besar semuanya selebar layar.
class _TipList extends StatelessWidget {
  const _TipList({required this.articles});

  final List<Article> articles;

  static const _gap = 14.0;

  /// Lebar kolom terkecil yang masih nyaman dibaca.
  static const _min = 150.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final full = box.maxWidth;
      final half = (full - _gap) / 2;
      final pairs = half / MediaQuery.textScalerOf(context).scale(1) >= _min;
      final rows = <Widget>[];
      for (var i = 0; i < articles.length;) {
        final a = articles[i];
        final next = i + 1 < articles.length ? articles[i + 1] : null;
        // Baris ke-2, ke-4, dan seterusnya berisi dua kartu. Yang tersisa
        // sendirian tetap selebar layar.
        if (pairs && rows.length.isOdd && next != null) {
          rows.add(
            // Kartu sebaris sama tinggi.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: _gap,
                children: [
                  ArticleCard(article: a, width: half, height: 290),
                  ArticleCard(article: next, width: half, height: 290),
                ],
              ),
            ),
          );
          i += 2;
        } else {
          rows.add(
            ArticleCard(
              article: a,
              width: full,
              height: rows.isEmpty ? 360 : 300,
              alone: true,
            ),
          );
          i++;
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: _gap,
        children: rows,
      );
    },
  );
}

/// Isi satu artikel: kepala yang meneruskan kartunya, lalu bacaannya.
class ArticleDetailPage extends ConsumerWidget {
  const ArticleDetailPage({super.key, required this.articleId, this.heroTag});

  final String articleId;

  /// Penanda kartu yang dibuka (lihat [YbShared]).
  final String? heroTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(articleByIdProvider(articleId));
    final article = async.value;
    final title = article?.kind.label ?? 'Artikel';

    if (article == null || article.hidden) {
      return Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            YbSheetHeader(child: YbNightBar(title: title)),
            Expanded(
              child: async.isLoading && !async.hasValue
                  ? const Center(child: YbLoading())
                  : async.hasError && !async.hasValue
                  ? YbOffline(onRetry: () => ref.invalidate(articlesProvider))
                  : const YbCourtEmpty(
                      title: 'Artikel ini sudah tidak tersedia',
                      message: 'Mungkin sudah diturunkan tim YukBadmin.',
                      pose: MascotPose.jelasin,
                    ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: YbCollapsingTitle(
        title: title,
        back: true,
        child: ArticleView(article: article, heroTag: heroTag),
      ),
    );
  }
}

/// Satu artikel utuh yang bisa digulir: kepalanya, lalu bacaannya. Dipakai
/// halaman artikel dan pratinjaunya di mode Admin.
class ArticleView extends StatelessWidget {
  const ArticleView({
    super.key,
    required this.article,
    this.heroTag,
    this.preview = false,
  });

  final Article article;
  final String? heroTag;

  /// Pratinjau: tautan di bacaannya tidak membuka halaman lain, supaya tulisan
  /// yang belum disimpan tidak tertinggal.
  final bool preview;

  @override
  Widget build(BuildContext context) => ListView(
    padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
    children: [
      article.kind == ArticleKind.edukasi
          ? FactHeader(article: article, tag: heroTag)
          : LegendHero(article: article, tag: heroTag),
      AbsorbPointer(
        absorbing: preview,
        child: SafeArea(
          top: false,
          bottom: false,
          child: _ArticleContent(article: article),
        ),
      ),
    ],
  );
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
    return items == null
        ? null
        : FactItems(
            items: items,
            topic: article.topic,
            title: article.itemsTitle,
          );
  }

  @override
  Widget build(BuildContext context) {
    final a = article;
    final tips = a.kind == ArticleKind.tips;
    final merged =
        !tips &&
        parseArticleBody(a.body)
            .whereType<ArticleBullets>()
            .any((l) => _merged(l) != null);
    // Foto legenda dan gambar artikel sama-sama wajib menyebut asalnya.
    final credit = a.isLegend && !a.hasPhoto ? '' : a.photoCredit?.trim() ?? '';
    final small = YbText.body(size: 13, color: YbColors.muted);
    final big = tips ? null : FactNumber.of(a);
    // Poin Tips Legenda tampil di papannya, di dalam isi artikel.
    final kinds = tips || a.items.isEmpty || merged || (big?.covers(a) ?? false)
        ? null
        : FactItems(
            items: factItems(a.items),
            topic: a.topic,
            title: a.itemsTitle,
          );
    Widget inset(List<Widget> children) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Gambar perbandingannya dulu, baru penjelasannya.
        ?kinds,
        const SizedBox(height: 20),
        if (big != null && big.rest.isNotEmpty) ...[
          inset([
            SelectableText(big.rest, style: YbText.body(size: 16, height: 1.5)),
          ]),
          if (a.body.trim().isNotEmpty) const SizedBox(height: 22),
        ],
        ArticleBody(
          a.body,
          legend: tips ? a : null,
          replace: tips ? null : _merged,
        ),
        SizedBox(height: a.hasSource ? 8 : 16),
        inset([
          if (a.hasSource)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _openSource(context),
                // Sudut tombolnya memotong huruf pertama.
                clipBehavior: Clip.none,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  minimumSize: Size(48, ybMinTap),
                  // Bidang sentuhnya tetap tinggi, tulisannya dekat dengan
                  // baris di bawahnya.
                  alignment: Alignment.bottomLeft,
                ),
                child: _SourceName(a.sourceName!),
              ),
            ),
          if (tips) ...[
            Text(
              '${a.topic.label} · ${a.author} · ${articleDate(a.publishedAt)}',
              style: small,
            ),
          ],
          if (credit.isNotEmpty) ...[
            // Di bawah tautan sumber, jaraknya sudah dari bidang sentuhnya.
            if (tips || !a.hasSource) const SizedBox(height: 4),
            Text(credit, style: small),
          ],
          if (_gearTopics.contains(a.topic)) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => context.go('/perlengkapan'),
              icon: const Icon(Icons.storefront_outlined),
              label: YbFitLabel(
                'Lihat ${a.topic.label.toLowerCase()} di Perlengkapan',
              ),
            ),
          ],
        ]),
      ],
    );
  }
}

/// "Sumber: CNN Indonesia" di bawah artikel. Hanya namanya yang biru.
class _SourceName extends StatelessWidget {
  const _SourceName(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      style: YbText.body(size: 15),
      children: [
        const TextSpan(text: 'Sumber: '),
        TextSpan(
          text: name,
          style: YbText.body(
            size: 15,
            weight: FontWeight.w600,
            color: YbColors.primary,
          ),
        ),
      ],
    ),
    semanticsLabel: 'Sumber: $name',
  );
}
