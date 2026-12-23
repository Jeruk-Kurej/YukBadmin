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

/// Huruf besar butuh panel pertanyaan yang lebih lebar supaya kata panjang
/// seperti "shuttlecock" tidak terpotong di tengah.
bool _largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.2;

/// Topik di atas pertanyaan, di panel limau.
class _LimeTopic extends StatelessWidget {
  const _LimeTopic(this.topic, {this.items = 0});

  final ArticleTopic topic;

  /// Jumlah jenis yang dibahas, ditulis di belakang topiknya.
  final int items;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(topic.icon, size: 15, color: YbColors.onAccent),
      const SizedBox(width: 6),
      Flexible(
        child: Text(
          items == 0 ? topic.label : '${topic.label} · $items jenis',
          style: YbText.body(
            size: 12,
            weight: FontWeight.w700,
            color: YbColors.onAccent,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );
}

/// Kartu tanya: satu pertanyaan di panel limau, maskot menunjuknya dari panel
/// biru malam. Jawabannya ada di artikel.
class FactQuizCard extends StatelessWidget {
  const FactQuizCard({
    super.key,
    required this.article,
    required this.width,
    this.pose = MascotPose.jelasin,
    this.active = true,
    this.showTopic = false,
  });

  final Article article;
  final double width;
  final MascotPose pose;

  /// Kartu ini sedang di depan. Maskot kartu lain diam.
  final bool active;
  final bool showTopic;

  @override
  Widget build(BuildContext context) {
    final a = article;
    final large = _largeText(context);
    final split = large ? 0.7 : 0.64;
    // Tepi kartu 1,5 di kiri dan kanan.
    final right = (width - 3) * (1 - split);
    final mascot = (right * 1.04 / mascotAspect).clamp(90.0, 190.0);
    void open() => context.push('/artikel/${a.id}');
    return SizedBox(
      width: width,
      child: Semantics(
        button: true,
        label: 'Tahukah kamu: ${a.title}',
        excludeSemantics: true,
        onTap: open,
        child: YbComicCard(
          onTap: open,
          child: CustomPaint(
            painter: YbPanelPainter(split: split, slant: 0.06),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Positioned(
                  right: (right - mascot * mascotAspect) / 2 - 2,
                  bottom: 6,
                  child: Mascot(
                    pose: pose,
                    height: mascot,
                    flip: true,
                    active: active,
                    enter: false,
                    float: true,
                    outline: true,
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: mascot + 18),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      large ? 14 : 18,
                      18,
                      right + (large ? 14 : 18),
                      18,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (showTopic) ...[
                          _LimeTopic(a.topic),
                          const SizedBox(height: 6),
                        ],
                        Text(
                          a.title,
                          style: YbText.display(
                            size: large ? 17 : 20,
                            color: YbColors.onAccent,
                          ),
                          maxLines: 6,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: large ? 12 : 16,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: YbColors.night,
                            borderRadius: BorderRadius.circular(YbRadius.pill),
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
          ),
        ),
      ),
    );
  }
}

/// Kartu di halaman daftar: saudara [FactQuizCard] yang lebih tenang.
/// Pertanyaannya di panel limau, foto artikelnya di balik sekat miring. Tanpa
/// foto, ikon topiknya di biru malam.
class FactListCard extends StatelessWidget {
  const FactListCard({super.key, required this.article, required this.width});

  final Article article;
  final double width;

  static const _slant = 0.06;
  static const _gutter = 5.0;

  @override
  Widget build(BuildContext context) {
    final a = article;
    final large = _largeText(context);
    final split = large ? 0.7 : 0.64;
    final right = width * (1 - split);
    final photoLeft = width * (split - _slant / 2) + _gutter / 2;
    void open() => context.push('/artikel/${a.id}');
    final icon = Stack(
      fit: StackFit.expand,
      children: [
        YbNetPattern(color: YbColors.onNight.withValues(alpha: 0.07)),
        Center(child: Icon(a.topic.icon, size: 44, color: YbColors.accent)),
      ],
    );
    return SizedBox(
      width: width,
      child: Semantics(
        button: true,
        label: 'Tahukah kamu: ${a.title}. Topik ${a.topic.label}',
        excludeSemantics: true,
        onTap: open,
        child: Material(
          color: YbColors.accent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(YbRadius.lg),
            side: BorderSide(color: YbDepth.popEdge, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: CustomPaint(
            painter: YbPanelPainter(
              split: split,
              slant: _slant,
              gutter: _gutter,
              dotsFrom: 0.8,
            ),
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                Positioned(
                  left: photoLeft,
                  right: 0,
                  top: 0,
                  bottom: 0,
                  child: ClipPath(
                    clipper: _SlantClipper(width * _slant),
                    child: a.hasCover
                        ? YbPhoto(path: a.coverPath, fallback: icon)
                        : icon,
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 128),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, 14, right + 16, 20),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _LimeTopic(a.topic, items: large ? 0 : a.items.length),
                        const SizedBox(height: 6),
                        Text(
                          a.title,
                          style: YbText.display(
                            size: 17,
                            color: YbColors.onAccent,
                          ),
                          maxLines: 6,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(onTap: open),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Memotong sisi kiri miring, sejajar sekat di [YbPanelPainter].
class _SlantClipper extends CustomClipper<Path> {
  const _SlantClipper(this.lean);

  /// Selisih tepi kiri di atas dan di bawah.
  final double lean;

  @override
  Path getClip(Size size) => Path()
    ..moveTo(lean, 0)
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_SlantClipper old) => old.lean != lean;
}

/// Fakta pendek di bawah kartu tanya: susunannya sama (pertanyaan di kiri,
/// biru malam di kanan), tetapi kecil, tanpa maskot, dan tanpa bayangan.
class FactMiniCard extends StatelessWidget {
  const FactMiniCard({super.key, required this.article});

  final Article article;

  static const _panel = 58.0;
  static const _lean = 12.0;
  static const _strip = 5.0;

  @override
  Widget build(BuildContext context) {
    final a = article;
    void open() => context.push('/artikel/${a.id}');
    Widget panel(double width, Color color, [Widget? child]) => Positioned(
      right: 0,
      top: 0,
      bottom: 0,
      width: width,
      child: ClipPath(
        clipper: const _SlantClipper(_lean),
        child: ColoredBox(color: color, child: child),
      ),
    );
    return Semantics(
      button: true,
      label: 'Tahukah kamu: ${a.title}',
      excludeSemantics: true,
      onTap: open,
      child: Material(
        color: YbColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(YbRadius.md),
          side: BorderSide(color: YbDepth.popEdge, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: open,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              // Sekatnya limau, karena putih tidak terlihat di kartu putih.
              panel(_panel + _strip, YbColors.accent),
              panel(
                _panel,
                YbColors.night,
                Padding(
                  padding: const EdgeInsets.only(left: _lean / 2),
                  child: Icon(a.topic.icon, size: 22, color: YbColors.accent),
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 62),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    16,
                    12,
                    _panel + _strip + 12,
                    12,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    heightFactor: 1,
                    child: Text(
                      a.title,
                      style: YbText.display(size: 15, height: 1.25),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ],
          ),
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
