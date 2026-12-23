import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../content/data/content_models.dart';
import '../../content/state/content_providers.dart';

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

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Konten',
        back: false,
        trailing: YbNightPill(
          icon: Icons.add_rounded,
          label: 'Tulis',
          onPressed: () =>
              context.push('/admin/konten/baru?jenis=${_kind.name}'),
        ),
        bottom: articles.hasValue
            ? Text(
                '${count(ArticleKind.tips)} tips legenda · '
                '${count(ArticleKind.edukasi)} Tahukah Kamu?',
              )
            : null,
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
          children: [
            YbSegmented<ArticleKind>(
              options: [for (final k in ArticleKind.values) (k, k.label, null)],
              selected: _kind,
              onChanged: (k) => setState(() => _kind = k),
            ),
            const SizedBox(height: 16),
            if (articles.isLoading && !articles.hasValue)
              const YbListSkeleton(itemHeight: 88)
            else if (articles.hasError && !articles.hasValue)
              YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.cloud_off_outlined,
                title: 'Konten gagal dimuat',
                message: 'Periksa koneksi internet, lalu coba lagi.',
                actionLabel: 'Coba lagi',
                onAction: () => ref.invalidate(articlesProvider),
              )
            else if (shown.isEmpty)
              YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.article_outlined,
                title: 'Belum ada ${_kind.phrase}',
                message:
                    'Tulis yang pertama. Pemain akan melihatnya di Beranda.',
                actionLabel: 'Tulis ${_kind.phrase}',
                onAction: () =>
                    context.push('/admin/konten/baru?jenis=${_kind.name}'),
              )
            else
              YbPagedGroup(
                // Ganti jenis mulai lagi dari halaman pertama.
                key: ValueKey(_kind),
                items: shown,
                itemBuilder: (a) => YbListRow(
                  icon: a.topic.icon,
                  title: a.title,
                  subtitle: '${a.topic.label} · ${articleDate(a.publishedAt)}',
                  trailing: a.hidden
                      ? const YbTag('Diturunkan', tone: YbTagTone.neutral)
                      : null,
                  chevron: true,
                  onTap: () => context.push('/admin/konten/${a.id}'),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'Konten yang diturunkan tidak tampil ke pemain, tetapi tetap '
              'tersimpan dan bisa ditayangkan lagi.',
              style: YbText.body(size: 13, color: YbColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
