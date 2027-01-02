import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show YbFitLabel;
import '../../../core/widgets/yb_widgets.dart';
import '../../content/data/content_models.dart';
import '../../content/pages/article_pages.dart' show ArticleView;
import '../../content/state/content_providers.dart';
import '../../content/widgets/article_card.dart';
import '../../manage/pages/manage_widgets.dart'
    show BottomActionBar, YbGlassBottomLayout;

/// Tulisan yang belum disimpan, seperti nanti di HP pemain: kartunya di Beranda,
/// lalu artikelnya. Mengembalikan true kalau admin langsung menyimpannya.
class ArticlePreviewPage extends ConsumerStatefulWidget {
  const ArticlePreviewPage({
    super.key,
    required this.article,
    required this.saveLabel,
  });

  final Article article;
  final String saveLabel;

  @override
  ConsumerState<ArticlePreviewPage> createState() => _ArticlePreviewPageState();
}

class _ArticlePreviewPageState extends ConsumerState<ArticlePreviewPage> {
  bool _card = true;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: YbColors.primarySoft,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 21,
                        color: YbColors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'Pratinjau. ',
                                style: YbText.body(
                                  size: 13,
                                  weight: FontWeight.w700,
                                ),
                              ),
                              const TextSpan(
                                text: 'Begini tampilannya di HP pemain.',
                              ),
                            ],
                          ),
                          style: YbText.body(size: 13),
                        ),
                      ),
                    ],
                  ),
                  YbSegmented<bool>(
                    options: const [
                      (true, 'Kartu di Beranda', null),
                      (false, 'Artikel', null),
                    ],
                    selected: _card,
                    onChanged: (v) => setState(() => _card = v),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          // Status bar sudah dilewati pita di atas.
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: YbGlassBottomLayout(
              body: Builder(
                builder: (context) => HeroMode(
                  enabled: false,
                  child: _card
                      ? _cards(context)
                      : ArticleView(article: widget.article, preview: true),
                ),
              ),
              bar: BottomActionBar(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const YbFitLabel('Ubah lagi'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      child: YbFitLabel(widget.saveLabel),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  /// Kartunya di baris Beranda, dengan kartu lain di sampingnya.
  Widget _cards(BuildContext context) {
    final a = widget.article;
    final tips = a.kind == ArticleKind.tips;
    final others =
        (ref.watch(visibleArticlesProvider(a.kind)).value ?? const <Article>[])
            .where((o) => o.id != a.id)
            .take(3);
    final screen = MediaQuery.sizeOf(context).width;
    final width = tips ? (screen * 0.78).clamp(220.0, 304.0) : screen - 64;
    return ListView(
      padding: EdgeInsets.only(top: 26, bottom: ybScrollBottom(context)),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          // Hanya gambaran, jadi tidak bisa ditekan.
          child: AbsorbPointer(
            child: YbSectionTitle(
              a.kind.label,
              action: 'Lihat semua',
              onAction: () {},
            ),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: AbsorbPointer(
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  for (final o in [a, ...others])
                    ArticleCard(article: o, width: width),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Text(
            tips && a.isLegend
                ? 'Foto, nama, dan judul tampil di kartu ini.'
                : tips
                ? 'Judul dan ringkasan tampil di kartu ini.'
                : 'Sampul dan judul tampil di kartu ini.',
            style: YbText.body(size: 14, color: YbColors.muted),
          ),
        ),
      ],
    );
  }
}
