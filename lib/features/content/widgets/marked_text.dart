import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../data/article_text.dart' show markedParts;

/// Teks dengan bagian penting yang ditebalkan. Di isi artikel ditulis di
/// antara dua bintang: "siapkan **kepala dulu**".
class MarkedText extends StatelessWidget {
  const MarkedText(this.text, {super.key, required this.style});

  final String text;

  /// Gaya dari [YbText.body].
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final strong = YbText.body(
      size: style.fontSize!,
      weight: FontWeight.w700,
      color: style.color,
      height: style.height!,
    );
    return Text.rich(
      TextSpan(
        children: [
          for (final part in markedParts(text))
            TextSpan(text: part.text, style: part.marked ? strong : null),
        ],
      ),
      style: style,
    );
  }
}
