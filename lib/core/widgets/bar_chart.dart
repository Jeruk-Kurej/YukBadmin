import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../../app/theme.dart';
import 'fit_text.dart';
import 'motion.dart';

/// Satu deret grafik: nama dan warnanya ([YbChart]).
typedef ChartSeries = ({String name, Color color});

/// Satu kolom waktu di [YbBarChart].
class ChartColumn {
  const ChartColumn({
    required this.label,
    required this.values,
    this.expected = const [],
    required this.spoken,
  });

  /// Di bawah kolomnya, misalnya "Des".
  final String label;

  /// Yang sudah terjadi, satu angka per deret.
  final List<int> values;

  /// Perkiraan yang ditumpuk di atas [values], satu angka per deret.
  final List<int> expected;

  /// Isi kolom ini untuk pembaca layar, lengkap dengan angkanya.
  final String spoken;

  int expectedOf(int series) => series < expected.length ? expected[series] : 0;
  int totalOf(int series) => values[series] + expectedOf(series);
}

/// Grafik batang per waktu. Batang penuh sudah terjadi, batang bertepi
/// putus-putus perkiraan. Ditekan atau digeser untuk memilih satu kolom;
/// angka kolom yang dipilih ditulis oleh halamannya, jadi grafik ini tidak
/// pernah jadi satu-satunya cara membaca nilainya.
class YbBarChart extends StatelessWidget {
  const YbBarChart({
    super.key,
    required this.label,
    required this.series,
    required this.columns,
    required this.selected,
    required this.onSelect,
    this.plotHeight = 150,
  });

  /// Nama grafik untuk pembaca layar.
  final String label;
  final List<ChartSeries> series;
  final List<ChartColumn> columns;
  final int selected;
  final ValueChanged<int> onSelect;
  final double plotHeight;

  @override
  Widget build(BuildContext context) {
    final hasExpected = columns.any((c) => c.expected.any((v) => v > 0));
    final keys = [
      if (series.length > 1 || hasExpected)
        for (final s in series) (s.name, s.color, false),
      if (hasExpected) ('Perkiraan', YbColors.muted, true),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (keys.isNotEmpty) ...[
          ExcludeSemantics(
            child: Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                for (final (text, color, expected) in keys)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CustomPaint(
                        size: const Size(11, 11),
                        painter: _SwatchPainter(color, expected),
                      ),
                      const SizedBox(width: 5),
                      Flexible(child: Text(text, style: YbText.body(size: 13))),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        LayoutBuilder(builder: _plot),
      ],
    );
  }

  Widget _plot(BuildContext context, BoxConstraints box) {
    final cell = (box.maxWidth + _BarPainter.gap) / columns.length;
    final labelStyle = YbText.body(
      size: 12,
      weight: FontWeight.w700,
      color: YbColors.ink,
    ).copyWith(height: 1.2);
    // Semua nama bulan sama besar, sekecil yang paling panjang. Spasi yang
    // tidak putus: "27 Des" diukur utuh.
    final labelSize = ybFitSize(
      context,
      [for (final c in columns) c.label.replaceAll(' ', '\u00A0')],
      labelStyle,
      cell - 2,
      min: 9,
    );
    void pick(double dx) {
      final i = (dx / cell).floor().clamp(0, columns.length - 1);
      if (i == selected) return;
      HapticFeedback.selectionClick();
      onSelect(i);
    }

    final next = selected + 1 < columns.length ? selected + 1 : null;
    final previous = selected > 0 ? selected - 1 : null;
    return Semantics(
      slider: true,
      label: label,
      value: columns[selected].spoken,
      increasedValue: next == null ? null : columns[next].spoken,
      decreasedValue: previous == null ? null : columns[previous].spoken,
      onIncrease: next == null ? null : () => onSelect(next),
      onDecrease: previous == null ? null : () => onSelect(previous),
      child: GestureDetector(
        key: const Key('grafik-batang'),
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => pick(d.localPosition.dx),
        onHorizontalDragUpdate: (d) => pick(d.localPosition.dx),
        // Batangnya tumbuh sekali saat halaman dibuka, lalu diam.
        child: TweenAnimationBuilder(
          tween: Tween<double>(begin: 0, end: 1),
          duration: YbMotion.of(context, const Duration(milliseconds: 420)),
          curve: YbMotion.curve,
          builder: (context, grow, _) => CustomPaint(
            size: Size(box.maxWidth, plotHeight + 6 + labelSize * 1.2 + 2),
            painter: _BarPainter(
              series: series,
              columns: columns,
              selected: selected,
              plotHeight: plotHeight,
              labelStyle: labelStyle.copyWith(fontSize: labelSize),
              muted: YbColors.muted,
              base: YbColors.control,
              grow: grow,
            ),
          ),
        ),
      ),
    );
  }
}

/// Batang yang ujung atasnya membulat dan dasarnya rata.
Path _bar(Rect rect, {bool rounded = true}) {
  final r = rounded ? math.min(3.0, rect.width / 2) : 0.0;
  final radius = Radius.circular(math.min(r, rect.height));
  return Path()..addRRect(
    RRect.fromRectAndCorners(rect, topLeft: radius, topRight: radius),
  );
}

/// Tepi putus-putus: hanya untuk perkiraan dan garis rata-rata.
Path _dashed(Path path, {double dash = 4, double gap = 3}) {
  final out = Path();
  for (final PathMetric metric in path.computeMetrics()) {
    for (var at = 0.0; at < metric.length; at += dash + gap) {
      out.addPath(
        metric.extractPath(at, math.min(at + dash, metric.length)),
        Offset.zero,
      );
    }
  }
  return out;
}

void _paintExpected(Canvas canvas, Rect rect, Color color) => canvas.drawPath(
  _dashed(_bar(rect.deflate(0.75))),
  Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = color,
);

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.series,
    required this.columns,
    required this.selected,
    required this.plotHeight,
    required this.labelStyle,
    required this.muted,
    required this.base,
    required this.grow,
  });

  /// Jarak antar kolom.
  static const gap = 10.0;

  final List<ChartSeries> series;
  final List<ChartColumn> columns;
  final int selected;
  final double plotHeight;
  final TextStyle labelStyle;
  final Color muted;
  final Color base;

  /// 0 sampai 1, tinggi batang saat baru muncul.
  final double grow;

  @override
  void paint(Canvas canvas, Size size) {
    final top = [
      1,
      for (final c in columns)
        for (var i = 0; i < series.length; i++) c.totalOf(i),
    ].reduce(math.max);
    final cell = (size.width + gap) / columns.length;
    double y(num value) => plotHeight - plotHeight * value / top;
    final count = series.length;
    const between = 3.0;
    final width = math.min(
      count == 1 ? 26.0 : 15.0,
      (cell - gap - between * (count - 1)) / count,
    );
    final group = width * count + between * (count - 1);
    for (final (c, column) in columns.indexed) {
      final start = cell * c;
      final left = start + (cell - gap - group) / 2;
      for (final (s, item) in series.indexed) {
        final value = column.values[s] * grow;
        final expected = column.expectedOf(s) * grow;
        final x = left + s * (width + between);
        final at = y(value);
        if (value > 0) {
          canvas.drawPath(
            _bar(
              Rect.fromLTRB(
                x,
                math.min(at, plotHeight - 2),
                x + width,
                plotHeight,
              ),
              rounded: expected <= 0,
            ),
            Paint()..color = item.color,
          );
        }
        if (expected > 0) {
          // Jarak tipis supaya perkiraan tidak menyatu dengan yang terjadi.
          final from = value > 0 ? at - 2 : plotHeight;
          _paintExpected(
            canvas,
            Rect.fromLTRB(
              x,
              math.min(y(value + expected), from - 3),
              x + width,
              from,
            ),
            item.color,
          );
        }
      }
      canvas.drawLine(
        Offset(start, plotHeight),
        Offset(start + cell - gap, plotHeight),
        Paint()
          ..strokeWidth = 1.5
          ..color = base,
      );
      final painter = TextPainter(
        text: TextSpan(
          text: column.label,
          style: c == selected
              ? labelStyle
              : labelStyle.copyWith(color: muted, fontWeight: FontWeight.w500),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      painter
        ..paint(
          canvas,
          Offset(start + (cell - gap - painter.width) / 2, plotHeight + 6),
        )
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      grow != old.grow ||
      selected != old.selected ||
      columns != old.columns ||
      base != old.base ||
      labelStyle != old.labelStyle;
}

class _SwatchPainter extends CustomPainter {
  const _SwatchPainter(this.color, this.expected);

  final Color color;
  final bool expected;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(expected ? 0.75 : 0),
      const Radius.circular(2),
    );
    if (expected) {
      canvas.drawPath(
        _dashed(Path()..addRRect(box), dash: 3, gap: 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = color,
      );
    } else {
      canvas.drawRRect(box, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_SwatchPainter old) =>
      expected != old.expected || color != old.color;
}

/// Baris daftar dengan batang tipis yang panjangnya sebanding dengan nilainya,
/// misalnya pengeluaran per jenis. Nilainya di kanan, atau di bawah kalau
/// namanya jadi terjepit.
class YbMeterRow extends StatelessWidget {
  const YbMeterRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.ratio,
    this.color,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final String value;

  /// 0 sampai 1.
  final double ratio;

  /// Bawaan hijau.
  final Color? color;
  final VoidCallback? onTap;

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    final nameStyle = YbText.body(weight: FontWeight.w600);
    final valueStyle = YbText.score(size: 20);
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: nameStyle),
        if (subtitle case final subtitle?)
          Text(subtitle, style: YbText.body(size: 13, color: YbColors.muted)),
      ],
    );
    final number = Text(value, style: valueStyle, softWrap: false);
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, box) {
                  final beside =
                      ybWordWidth(context, [title], nameStyle) +
                          _gap +
                          ybWordWidth(context, [
                            value.replaceAll(' ', '\u00A0'),
                          ], valueStyle) <=
                      box.maxWidth;
                  return beside
                      ? Row(
                          spacing: _gap,
                          children: [
                            Expanded(child: name),
                            number,
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [name, number],
                        );
                },
              ),
              const SizedBox(height: 4),
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: ratio.clamp(0, 1),
                  minHeight: 6,
                  color: color ?? YbColors.success,
                  backgroundColor: YbColors.line,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
