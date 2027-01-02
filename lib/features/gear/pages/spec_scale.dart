import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart' show YbCard;

/// Semua nilai sebuah spesifikasi, sejajar, dengan yang dimiliki produknya
/// ditandai. Pemain langsung melihat letaknya di antara pilihan lain.
class SpecScale extends StatelessWidget {
  const SpecScale({super.key, required this.options, required this.chosen});

  final List<String> options;
  final int? chosen;

  /// Dua kata yang sama panjang, supaya "Ringan di kepala" turun di "di".
  static String _lines(String text) => text.replaceFirst(' di ', '\ndi ');

  @override
  Widget build(BuildContext context) {
    // Lebih dari empat (ukuran sepatu) turun baris, tidak dipaksa sejajar.
    if (options.length > 4) {
      return Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final (i, text) in options.indexed)
            SizedBox(width: 48, child: _box(text, i == chosen)),
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          for (final (i, text) in options.indexed)
            Expanded(child: _box(_lines(text), i == chosen)),
        ],
      ),
    );
  }

  Widget _box(String text, bool on) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: on ? YbBrand.chipNight : YbColors.quiet,
      borderRadius: BorderRadius.circular(8),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: YbText.body(
          size: 13,
          height: 1.15,
          weight: on ? FontWeight.w700 : FontWeight.w500,
          color: on ? YbColors.accent : YbColors.muted,
        ),
      ),
    ),
  );
}

/// Satu baris spesifikasi di [SpecCard].
class SpecLine {
  const SpecLine({
    required this.label,
    this.options = const [],
    this.chosen,
    this.fits,
    this.note,
  });

  final String label;
  final List<String> options;
  final int? chosen;

  /// Cocok dengan jawaban pemain atau tidak. Null di halaman produk.
  final bool? fits;
  final String? note;
}

/// Kartu spesifikasi, satu [SpecScale] per baris.
class SpecCard extends StatelessWidget {
  const SpecCard(this.lines, {super.key});

  final List<SpecLine> lines;

  @override
  Widget build(BuildContext context) => YbCard(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, line) in lines.indexed) ...[
          if (i > 0) Divider(height: 1, color: YbColors.line),
          _Line(line),
        ],
      ],
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.line);

  final SpecLine line;

  @override
  Widget build(BuildContext context) {
    final fits = line.fits;
    final value = switch (line.chosen) {
      final i? when i >= 0 && i < line.options.length => line.options[i],
      _ => null,
    };
    final tone = fits ?? true ? YbColors.success : YbColors.warning;
    return Semantics(
      container: true,
      label: [
        value == null ? line.label : '${line.label}: $value',
        if (fits != null) fits ? 'cocok' : 'kurang cocok',
        ?line.note,
      ].join('. '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    line.label,
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                ),
                if (fits != null) ...[
                  Icon(
                    fits ? Icons.check_rounded : Icons.remove_rounded,
                    size: 17,
                    color: tone,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    fits ? 'Cocok' : 'Kurang cocok',
                    style: YbText.body(
                      size: 13,
                      weight: FontWeight.w600,
                      color: tone,
                    ),
                  ),
                ],
              ],
            ),
            if (line.options.isNotEmpty) ...[
              const SizedBox(height: 8),
              SpecScale(options: line.options, chosen: line.chosen),
            ],
            if (line.note case final note?) ...[
              const SizedBox(height: 7),
              Text(note, style: YbText.body(size: 14)),
            ],
          ],
        ),
      ),
    );
  }
}
