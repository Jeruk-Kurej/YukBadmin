import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/comic.dart';
import '../../../core/widgets/mascot.dart';
import '../../../core/widgets/photo.dart' show YbPhoto, ZoomablePhoto;
import '../../../core/widgets/yb_widgets.dart';
import '../data/content_models.dart';

/// Foto atau ilustrasi yang memenuhi kotaknya (tekan untuk melihat utuh).
/// Tanpa gambar: ikon topik besar di latar lembut.
class _Illustration extends StatelessWidget {
  const _Illustration({
    required this.path,
    required this.topic,
    this.iconSize = 48,
  });

  final String? path;
  final ArticleTopic topic;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final icon = Center(
      child: Icon(topic.icon, size: iconSize, color: YbColors.primary),
    );
    return ColoredBox(
      color: YbColors.primarySoft,
      child: path == null || path!.isEmpty
          ? icon
          : YbPhoto(path: path, fallback: icon),
    );
  }
}

/// Kartu Tahukah Kamu?: ilustrasi di atas, lalu topik dan judul.
class FactCard extends StatelessWidget {
  const FactCard({super.key, required this.article, this.width});

  final Article article;

  /// Lebar tetap di baris yang digeser; null berarti selebar induknya.
  final double? width;

  @override
  Widget build(BuildContext context) {
    final a = article;
    final card = Semantics(
      button: true,
      label: 'Tahukah kamu: ${a.title}',
      excludeSemantics: true,
      onTap: () => context.push('/artikel/${a.id}'),
      // Kartu bertepi tegas dengan bayangan padat kecil dan garis di bawah
      // ilustrasi, seperti kartu catatan yang ditempel. Isinya tidak berubah.
      child: Material(
        color: YbColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(YbRadius.lg),
          side: BorderSide(color: YbDepth.popEdge, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/artikel/${a.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 132,
                foregroundDecoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: YbDepth.popEdge, width: 1.5),
                  ),
                ),
                child: _Illustration(path: a.coverPath, topic: a.topic),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.topic.label,
                      style: YbText.body(
                        size: 12,
                        weight: FontWeight.w700,
                        color: YbColors.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      a.title,
                      style: YbText.display(size: 16),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      a.items.isNotEmpty
                          ? '${a.items.length} jenis • ${articleDate(a.publishedAt)}'
                          : articleDate(a.publishedAt),
                      style: YbText.body(size: 12, color: YbColors.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return width == null ? card : SizedBox(width: width, child: card);
  }
}

/// Kartu tanya di Beranda: satu pertanyaan di panel limau, maskot menunjuknya
/// dari panel biru malam. Jawabannya ada di artikel.
class FactQuizCard extends StatelessWidget {
  const FactQuizCard({super.key, required this.article});

  final Article article;

  static const _split = 0.64;

  @override
  Widget build(BuildContext context) {
    final a = article;
    void open() => context.push('/artikel/${a.id}');
    return Semantics(
      button: true,
      label: 'Tahukah kamu: ${a.title}',
      excludeSemantics: true,
      onTap: open,
      child: YbComicCard(
        onTap: open,
        child: LayoutBuilder(
          builder: (context, box) {
            final right = box.maxWidth * (1 - _split);
            final mascot = (right * 1.04 / mascotAspect).clamp(90.0, 190.0);
            return CustomPaint(
              painter: const YbPanelPainter(split: _split, slant: 0.06),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Positioned(
                    right: (right - mascot * mascotAspect) / 2 - 2,
                    bottom: 6,
                    child: Mascot(
                      pose: MascotPose.jelasin,
                      height: mascot,
                      flip: true,
                      enter: false,
                      float: true,
                      outline: true,
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: mascot + 18),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(18, 18, right + 20, 18),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            a.title,
                            style: YbText.display(
                              size: 20,
                              color: YbColors.onAccent,
                            ),
                            maxLines: 6,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: YbColors.night,
                              borderRadius: BorderRadius.circular(
                                YbRadius.pill,
                              ),
                            ),
                            child: Text(
                              a.isQuestion ? 'Lihat jawaban' : 'Baca faktanya',
                              style: YbText.body(
                                size: 14,
                                weight: FontWeight.w700,
                                color: YbColors.onNight,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Sampul di Detail; tekan untuk memperbesar.
class FactCover extends StatelessWidget {
  const FactCover({super.key, required this.article});

  final Article article;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(YbRadius.lg),
      child: SizedBox(
        height: 220,
        child: ZoomablePhoto(
          paths: [article.coverPath],
          label: 'Perbesar gambar ${article.title}',
          child: _Illustration(
            path: article.coverPath,
            topic: article.topic,
            iconSize: 72,
          ),
        ),
      ),
    );
  }
}

/// Bagian "Macam-macam ..." di Detail. Tidak tampil kalau daftarnya kosong.
class FactItemsSection extends StatelessWidget {
  const FactItemsSection({super.key, required this.article});

  final Article article;

  @override
  Widget build(BuildContext context) {
    final a = article;
    if (a.items.isEmpty) return const SizedBox.shrink();
    final title = a.itemsTitle?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title == null || title.isEmpty ? 'Macam-macam' : title,
            style: YbText.display(size: 20),
          ),
        ),
        const SizedBox(height: 10),
        YbGroup(
          children: [
            for (final item in a.items) FactItemRow(item: item, topic: a.topic),
          ],
        ),
      ],
    );
  }
}

/// Satu jenis: gambar kecil (tekan untuk memperbesar), nama, keterangan.
class FactItemRow extends StatelessWidget {
  const FactItemRow({super.key, required this.item, required this.topic});

  final ArticleItem item;
  final ArticleTopic topic;

  @override
  Widget build(BuildContext context) {
    final description = item.description?.trim();
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(YbRadius.md),
            child: SizedBox(
              width: 72,
              height: 72,
              child: ZoomablePhoto(
                paths: [item.imagePath],
                label: 'Perbesar gambar ${item.name}',
                child: _Illustration(
                  path: item.imagePath,
                  topic: topic,
                  iconSize: 28,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: YbText.body(size: 15, weight: FontWeight.w700),
                ),
                if (description != null && description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: YbText.body(size: 14, color: YbColors.muted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
