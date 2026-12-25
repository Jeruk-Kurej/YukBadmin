import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/comic.dart' show YbCornerDots;
import '../../../core/widgets/fit_text.dart' show YbFitText;
import '../data/article_text.dart' show ArticleQuote;
import '../data/content_models.dart';

/// Ucapan asli legenda, ditutup namanya saja. Fotonya sudah besar di kepala
/// halaman, dan sumbernya ada di tautan di bawah artikel. Bentuknya kartu
/// sorotan tanpa ekor balon, karena tidak ada gambar orang yang sedang bicara
/// di dekatnya.
class LegendQuote extends StatelessWidget {
  const LegendQuote({super.key, required this.article, required this.quote});

  final Article article;
  final ArticleQuote quote;

  @override
  Widget build(BuildContext context) => Container(
    decoration: YbDepth.pop(YbPalette.light.accent),
    // Tepinya digambar di dalam kotak, jadi titiknya dipotong sedikit lebih
    // kecil supaya tidak menutupinya.
    padding: const EdgeInsets.all(1.5),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(YbRadius.lg - 1.5),
      child: CustomPaint(
        painter: const YbCornerDots(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Mark(),
              YbFitText(
                '${quote.text}”',
                semanticsLabel: '“${quote.text}”',
                style: YbText.display(
                  size: 23,
                  color: YbColors.onAccent,
                  height: 1.25,
                ),
                minSize: 23,
                maxLines: 20,
              ),
              if (article.isLegend) ...[
                const SizedBox(height: 14),
                Text(
                  article.personName!,
                  textAlign: TextAlign.end,
                  style: YbText.display(
                    size: 17,
                    color: YbColors.onAccent,
                    height: 1.2,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Tanda kutip besar pembuka. Hiasan saja: pembaca layar sudah membacanya
/// bersama kalimatnya.
class _Mark extends StatelessWidget {
  const _Mark();

  static const _size = 84.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SelectionContainer.disabled(
      child: SizedBox(
        height: 32,
        child: OverflowBox(
          alignment: Alignment.topLeft,
          maxHeight: _size * 1.2,
          child: Transform.translate(
            offset: const Offset(-2, -12),
            child: Text(
              '“',
              textScaler: TextScaler.noScaling,
              style: YbText.display(size: _size, color: YbColors.night),
            ),
          ),
        ),
      ),
    ),
  );
}
