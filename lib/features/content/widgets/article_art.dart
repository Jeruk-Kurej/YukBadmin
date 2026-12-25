import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/photo.dart'
    show PhotoPlace, YbPhoto, ZoomablePhoto;
import '../../../core/widgets/yb_widgets.dart' show YbNetPattern;
import '../data/content_models.dart' show ArticleTopic, articleArtName;
import '../data/fact_gallery.dart';

/// Ada gambar yang dipasang di [path].
bool hasArticlePicture(String? path) => path != null && path.isNotEmpty;

/// Gambar sebuah poin atau jenis: gambar dari galeri, atau unggahan admin yang
/// bisa diperbesar.
class ArticlePicture extends ConsumerWidget {
  const ArticlePicture({
    super.key,
    required this.path,
    required this.name,
    required this.topic,
    required this.width,
    this.aspect = tip,
  });

  /// Bentuk gambar di Tips Legenda dan di Tahukah Kamu?.
  static const tip = 1.0;
  static const fact = 150 / 112;

  final String path;

  /// Poin atau jenis yang digambarkan.
  final String name;
  final ArticleTopic topic;
  final double width;
  final double aspect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final height = width / aspect;
    if (articleArtName(path) case final art?) {
      // Hanya menemani tulisannya, jadi tidak dibacakan pembaca layar.
      return ExcludeSemantics(
        child: SizedBox(
          width: width,
          height: height,
          child: YbPhoto(
            path: ref.watch(factGalleryProvider).url(art),
            fit: BoxFit.contain,
            thumb: true,
            fallback: ClipRRect(
              borderRadius: BorderRadius.circular(YbRadius.md),
              child: TopicTile(topic: topic, size: math.min(36, width * 0.34)),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(YbRadius.md),
        child: ZoomablePhoto(
          paths: [path],
          label: 'Perbesar gambar $name',
          place: const PhotoPlace(corner: YbRadius.md),
          child: YbPhoto(
            path: path,
            thumb: width <= 120,
            fallback: TopicTile(topic: topic, size: math.min(36, width * 0.34)),
          ),
        ),
      ),
    );
  }
}

/// Ikon topik di atas net, untuk foto yang tidak ada atau gagal dimuat.
class TopicTile extends StatelessWidget {
  const TopicTile({super.key, required this.topic, required this.size});

  final ArticleTopic topic;
  final double size;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: YbBrand.nightRaised,
    child: Stack(
      fit: StackFit.expand,
      children: [
        YbNetPattern(color: YbColors.onNight.withValues(alpha: 0.07)),
        Center(
          child: Icon(topic.icon, size: size, color: YbColors.accent),
        ),
      ],
    ),
  );
}
