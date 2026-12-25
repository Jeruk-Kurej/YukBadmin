import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph, RenderProxyBox;

import '../../../app/theme.dart';
import '../data/article_text.dart' show markedParts;

/// Cara bagian penting ditonjolkan.
enum MarkLook {
  /// Tebal di atas goresan limau seperti stabilo, untuk teks di halaman.
  marker,

  /// Tebal berwarna limau, untuk teks di papan biru malam.
  lime,

  /// Tebal saja, untuk teks yang latarnya sudah berwarna.
  bold,
}

/// Teks dengan bagian penting yang ditonjolkan. Di isi artikel ditulis di
/// antara dua bintang: "siapkan **kepala dulu**".
class MarkedText extends StatelessWidget {
  const MarkedText(
    this.text, {
    super.key,
    required this.style,
    this.look = MarkLook.marker,
  });

  final String text;

  /// Gaya dari [YbText.body].
  final TextStyle style;
  final MarkLook look;

  @override
  Widget build(BuildContext context) {
    final parts = markedParts(text);
    final strong = YbText.body(
      size: style.fontSize!,
      weight: FontWeight.w800,
      color: look == MarkLook.lime ? YbColors.accent : style.color,
      height: style.height!,
    );
    final marks = <TextRange>[];
    var at = 0;
    for (final part in parts) {
      final end = at + part.text.length;
      if (part.marked) marks.add(TextRange(start: at, end: end));
      at = end;
    }
    final words = Text.rich(
      TextSpan(
        children: [
          for (final part in parts)
            TextSpan(text: part.text, style: part.marked ? strong : null),
        ],
      ),
      style: style,
    );
    if (look != MarkLook.marker || marks.isEmpty) return words;
    return _Marker(
      marks: marks,
      color: YbColors.isDark
          ? YbColors.accent.withValues(alpha: 0.32)
          : YbColors.accent,
      child: words,
    );
  }
}

/// Goresan stabilo di belakang bagian yang ditandai, mengikuti letak
/// kata-katanya walau pindah baris.
class _Marker extends SingleChildRenderObjectWidget {
  const _Marker({
    required this.marks,
    required this.color,
    required super.child,
  });

  final List<TextRange> marks;
  final Color color;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMarker(marks, color);

  @override
  void updateRenderObject(BuildContext context, _RenderMarker object) => object
    ..marks = marks
    ..color = color;
}

class _RenderMarker extends RenderProxyBox {
  _RenderMarker(this._marks, this._color);

  List<TextRange> _marks;
  set marks(List<TextRange> value) {
    _marks = value;
    markNeedsPaint();
  }

  Color _color;
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  /// Teksnya bisa terbungkus widget lain, misalnya saat teksnya bisa dipilih.
  static RenderParagraph? _paragraph(RenderObject? node) {
    if (node == null || node is RenderParagraph) {
      return node as RenderParagraph?;
    }
    RenderParagraph? found;
    node.visitChildren((c) => found ??= _paragraph(c));
    return found;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final text = _paragraph(child);
    if (text != null) {
      final at =
          offset +
          MatrixUtils.transformPoint(text.getTransformTo(this), Offset.zero);
      final paint = Paint()..color = _color;
      for (final mark in _marks) {
        final boxes = text.getBoxesForSelection(
          TextSelection(baseOffset: mark.start, extentOffset: mark.end),
        );
        for (final box in boxes) {
          final r = box.toRect();
          context.canvas.drawRRect(
            RRect.fromLTRBR(
              r.left - 2,
              r.top + r.height * 0.54,
              r.right + 2,
              r.bottom - r.height * 0.04,
              const Radius.circular(2),
            ).shift(at),
            paint,
          );
        }
      }
    }
    super.paint(context, offset);
  }
}
