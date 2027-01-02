import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show YbFitText;
import '../data/article_text.dart' show ArticleQuote;
import '../data/content_models.dart';

/// Ucapan asli legenda di panel biru malam selebar layar, ditutup namanya
/// saja. Fotonya sudah besar di kepala halaman, dan sumbernya ada di tautan di
/// bawah artikel.
class LegendQuote extends StatelessWidget {
  const LegendQuote({super.key, required this.article, required this.quote});

  final Article article;
  final ArticleQuote quote;

  @override
  Widget build(BuildContext context) => Container(
    color: YbColors.night,
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YbFitText(
          '“${quote.text}”',
          style: YbText.display(size: 23, color: YbColors.onNight, height: 1.3),
          minSize: 23,
          maxLines: 20,
        ),
        if (article.isLegend) ...[
          const SizedBox(height: 12),
          Text(
            article.personName!,
            style: YbText.body(
              size: 15,
              weight: FontWeight.w600,
              color: YbColors.accent,
            ),
          ),
        ],
      ],
    ),
  );
}
