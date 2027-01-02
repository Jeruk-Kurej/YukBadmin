import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/data/load_state.dart';
import '../../../core/widgets/court_scene.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/mascot.dart' show MascotPose;
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/photo.dart' show YbPhoto;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../content/data/content_models.dart';
import '../../content/state/content_providers.dart';
import '../../content/widgets/legend_card.dart'
    show LegendPortrait, legendQuote;

/// Tab Konten mode Admin: semua Tips dan Edukasi, termasuk yang diturunkan.
class AdminContentPage extends ConsumerStatefulWidget {
  const AdminContentPage({super.key});

  @override
  ConsumerState<AdminContentPage> createState() => _AdminContentPageState();
}

class _AdminContentPageState extends ConsumerState<AdminContentPage> {
  ArticleKind _kind = ArticleKind.tips;

  @override
  Widget build(BuildContext context) {
    final articles = ref.watch(articlesProvider);
    final all = articles.value ?? const <Article>[];
    final shown = all.where((a) => a.kind == _kind).toList()
      ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
    int count(ArticleKind k) => all.where((a) => a.kind == k).length;
    void write() => context.push('/admin/konten/baru?jenis=${_kind.name}');

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Konten',
        back: false,
        flush: true,
        trailing: YbNightPill(
          icon: Icons.add_rounded,
          label: 'Tulis',
          onPressed: write,
        ),
        bottom: YbNightSegmented<ArticleKind>(
          options: [
            for (final k in ArticleKind.values)
              (k, articles.hasValue ? '${k.label} ${count(k)}' : k.label),
          ],
          selected: _kind,
          onChanged: (k) => setState(() => _kind = k),
        ),
      ),
      body: loadFailed(articles) && !articles.hasValue
          ? YbOffline(
              title: 'Konten gagal dimuat',
              onRetry: () => ref.invalidate(articlesProvider),
            )
          : articles.hasValue && shown.isEmpty
          ? YbCourtEmpty(
              title: 'Belum ada ${_kind.phrase}',
              message: 'Tulis yang pertama. Pemain akan melihatnya di Beranda.',
              pose: MascotPose.jelasin,
              actionLabel: 'Tulis ${_kind.phrase}',
              onAction: write,
            )
          : ListView(
              padding: EdgeInsets.fromLTRB(20, 10, 20, ybScrollBottom(context)),
              children: [
                if (!articles.hasValue)
                  const YbListSkeleton(itemHeight: 88)
                else ...[
                  YbPagedGroup(
                    // Ganti jenis mulai lagi dari halaman pertama.
                    key: ValueKey(_kind),
                    flat: true,
                    items: shown,
                    itemBuilder: (a) => _ContentRow(a),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Konten yang diturunkan bisa ditayangkan lagi.',
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                ],
              ],
            ),
    );
  }
}

/// Satu artikel: fotonya, judulnya, lalu legendanya dan topiknya.
class _ContentRow extends StatelessWidget {
  const _ContentRow(this.article);

  final Article article;

  @override
  Widget build(BuildContext context) {
    final a = article;
    final tips = a.kind == ArticleKind.tips;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => context.push('/admin/konten/${a.id}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 56,
                    height: 66,
                    child: tips && a.isLegend
                        ? LegendPortrait(article: a, initialsSize: 24)
                        : YbPhoto(
                            path: tips ? a.photoPath : a.cardPhoto,
                            fallback: ColoredBox(
                              color: YbColors.primarySoft,
                              child: Icon(
                                a.topic.icon,
                                color: YbColors.primary,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    YbFitText(
                      // Namanya sudah ada di baris bawahnya.
                      tips && a.isLegend ? legendQuote(a) : a.title,
                      style: YbText.display(size: 16, height: 1.25),
                      minSize: 12,
                      maxLines: 3,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tips && a.isLegend
                          ? '${a.personName} · ${a.topic.label}'
                          : a.topic.label,
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                    if (a.hidden)
                      const YbStatusText('Diturunkan', tone: YbTagTone.error),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: YbColors.control,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
