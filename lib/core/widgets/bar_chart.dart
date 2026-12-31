import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:flutter/foundation.dart' show listEquals;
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
    this.note,
    required this.values,
    this.expected = const [],
    required this.spoken,
  });

  /// Di bawah kolomnya, misalnya "Des".
  final String label;

  /// Baris kedua di bawah [label], diisi saat berganti saja: "2026".
  final String? note;

  /// Yang sudah terjadi, satu angka per deret.
  final List<int> values;

  /// Perkiraan yang ditumpuk di atas [values], satu angka per deret.
  final List<int> expected;

  /// Isi kolom ini untuk pembaca layar, lengkap dengan angkanya.
  final String spoken;

  int expectedOf(int series) => series < expected.length ? expected[series] : 0;
  int totalOf(int series) => values[series] + expectedOf(series);
}

/// Angka di garis bantu: bulat, mulai dari nol, paling banyak empat garis.
List<int> chartTicks(int top) {
  if (top <= 0) return const [0, 1];
  var unit = 1;
  while (true) {
    for (final step in [unit, unit * 2, unit * 5]) {
      if (step * 3 >= top) {
        return [for (var v = 0; v < top + step; v += step) v];
      }
    }
    unit *= 10;
  }
}

/// "50 rb", "1,5 jt": rupiah ringkas untuk garis bantu grafik.
String compactRupiah(int amount) {
  String cut(double v) => v
      .toStringAsFixed(2)
      .replaceFirst(RegExp(r'\.?0+$'), '')
      .replaceFirst('.', ',');
  return switch (amount) {
    < 1000 => '$amount',
    < 1000000 => '${cut(amount / 1000)} rb',
    < 1000000000 => '${cut(amount / 1000000)} jt',
    _ => '${cut(amount / 1000000000)} M',
  };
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
    required this.tickText,
    this.average,
    this.plotHeight = 132,
  });

  /// Nama grafik untuk pembaca layar.
  final String label;
  final List<ChartSeries> series;
  final List<ChartColumn> columns;
  final int selected;
  final ValueChanged<int> onSelect;

  /// Tulisan angka di garis bantu.
  final String Function(int value) tickText;

  /// Garis rata-rata: tulisannya dan angkanya.
  final (String, int)? average;
  final double plotHeight;

  static const _barWidth = 22.0;

  @override
  Widget build(BuildContext context) {
    final hasExpected = columns.any((c) => c.expected.any((v) => v > 0));
    final keys = [
      if (series.length > 1 || hasExpected || average != null)
        for (final s in series) (s.name, _Swatch.solid, s.color),
      if (hasExpected) ('Perkiraan', _Swatch.expected, YbColors.muted),
      if (average case (final text, _)?) (text, _Swatch.line, YbColors.muted),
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
                for (final (text, swatch, color) in keys)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CustomPaint(
                        size: const Size(14, 14),
                        painter: _SwatchPainter(swatch, color),
                      ),
                      const SizedBox(width: 6),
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
    final scaler = MediaQuery.textScalerOf(context);
    final top = [
      average?.$2 ?? 0,
      for (final c in columns)
        for (var i = 0; i < series.length; i++) c.totalOf(i),
    ].fold(0, math.max);
    final ticks = chartTicks(top);
    final tickStyle = YbText.body(
      size: 12,
      color: YbColors.muted,
    ).copyWith(height: 1.2);
    final tickSize = scaler.scale(12);
    final gutter =
        // Spasi yang tidak putus: "50 rb" diukur utuh.
        ybWordWidth(context, [
          for (final t in ticks) tickText(t).replaceAll(' ', '\u00A0'),
        ], tickStyle) +
        8;
    final cell = (box.maxWidth - gutter) / columns.length;
    final labelStyle = YbText.body(
      size: 13,
      weight: FontWeight.w700,
      color: YbColors.ink,
    ).copyWith(height: 1.2);
    // Semua nama bulan sama besar, sekecil yang paling panjang.
    final labelSize = ybFitSize(
      context,
      [for (final c in columns) c.label, for (final c in columns) ?c.note],
      labelStyle,
      cell - 2,
      min: 9,
    );
    final hasNote = columns.any((c) => c.note != null);
    final height =
        tickSize * 0.6 +
        plotHeight +
        8 +
        labelSize * 1.2 * (hasNote ? 2 : 1) +
        6;
    void pick(double dx) {
      final i = ((dx - gutter) / cell).floor().clamp(0, columns.length - 1);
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
            size: Size(box.maxWidth, height),
            painter: _BarPainter(
              series: series,
              columns: columns,
              selected: selected,
              ticks: ticks,
              tickText: [for (final t in ticks) tickText(t)],
              average: average?.$2,
              gutter: gutter,
              plotTop: tickSize * 0.6,
              plotHeight: plotHeight,
              tickStyle: tickStyle.copyWith(fontSize: tickSize),
              labelStyle: labelStyle.copyWith(fontSize: labelSize),
              muted: YbColors.muted,
              line: YbColors.line,
              base: YbColors.control,
              band: YbColors.primarySoft,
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
  final r = rounded ? math.min(4.0, rect.width / 2) : 0.0;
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

void _paintExpected(Canvas canvas, Rect rect, Color color) {
  canvas
    ..drawPath(_bar(rect), Paint()..color = color.withValues(alpha: 0.16))
    ..drawPath(
      _dashed(_bar(rect.deflate(0.75))),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color,
    );
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.series,
    required this.columns,
    required this.selected,
    required this.ticks,
    required this.tickText,
    required this.average,
    required this.gutter,
    required this.plotTop,
    required this.plotHeight,
    required this.tickStyle,
    required this.labelStyle,
    required this.muted,
    required this.line,
    required this.base,
    required this.band,
    required this.grow,
  });

  final List<ChartSeries> series;
  final List<ChartColumn> columns;
  final int selected;
  final List<int> ticks;
  final List<String> tickText;
  final int? average;
  final double gutter;
  final double plotTop;
  final double plotHeight;
  final TextStyle tickStyle;
  final TextStyle labelStyle;
  final Color muted;
  final Color line;
  final Color base;
  final Color band;

  /// 0 sampai 1, tinggi batang saat baru muncul.
  final double grow;

  @override
  void paint(Canvas canvas, Size size) {
    final bottom = plotTop + plotHeight;
    final cell = (size.width - gutter) / columns.length;
    double y(num value) => bottom - plotHeight * value / ticks.last;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(
          gutter + cell * selected,
          0,
          gutter + cell * (selected + 1),
          size.height,
        ),
        const Radius.circular(8),
      ),
      Paint()..color = band,
    );

    for (final (i, tick) in ticks.indexed) {
      final at = y(tick);
      canvas.drawLine(
        Offset(gutter, at),
        Offset(size.width, at),
        Paint()
          ..strokeWidth = 1
          ..color = i == 0 ? base : line,
      );
      _text(
        canvas,
        tickText[i],
        tickStyle,
        (painter) =>
            Offset(gutter - 8 - painter.width, at - painter.height / 2),
      );
    }

    final count = series.length;
    const gap = 2.0;
    final group = math.min(
      cell - 6,
      count * YbBarChart._barWidth + (count - 1) * gap,
    );
    final width = (group - gap * (count - 1)) / count;
    for (final (c, column) in columns.indexed) {
      final left = gutter + cell * c + (cell - group) / 2;
      for (final (s, item) in series.indexed) {
        final value = column.values[s] * grow;
        final expected = column.expectedOf(s) * grow;
        final x = left + s * (width + gap);
        final top = y(value);
        if (value > 0) {
          canvas.drawPath(
            _bar(
              Rect.fromLTRB(x, top, x + width, bottom),
              rounded: expected <= 0,
            ),
            Paint()..color = item.color,
          );
        }
        if (expected > 0) {
          // Jarak tipis supaya perkiraan tidak menyatu dengan yang terjadi.
          final from = value > 0 ? top - gap : bottom;
          final to = math.min(y(value + expected), from - 3);
          _paintExpected(
            canvas,
            Rect.fromLTRB(x, to, x + width, from),
            item.color,
          );
        }
      }
      final style = labelStyle.copyWith(color: c == selected ? null : muted);
      double center(TextPainter p) => gutter + cell * (c + 0.5) - p.width / 2;
      _text(canvas, column.label, style, (p) => Offset(center(p), bottom + 8));
      if (column.note case final note?) {
        _text(
          canvas,
          note,
          style.copyWith(fontWeight: FontWeight.w500),
          (p) => Offset(center(p), bottom + 8 + p.height),
        );
      }
    }

    if (average case final average?) {
      final at = y(average);
      canvas.drawPath(
        _dashed(
          Path()
            ..moveTo(gutter, at)
            ..lineTo(size.width, at),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = muted,
      );
    }
  }

  void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    Offset Function(TextPainter painter) at,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter
      ..paint(canvas, at(painter))
      ..dispose();
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      grow != old.grow ||
      selected != old.selected ||
      columns != old.columns ||
      band != old.band ||
      gutter != old.gutter ||
      labelStyle != old.labelStyle ||
      average != old.average ||
      !listEquals(ticks, old.ticks);
}

enum _Swatch { solid, expected, line }

class _SwatchPainter extends CustomPainter {
  const _SwatchPainter(this.kind, this.color);

  final _Swatch kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    switch (kind) {
      case _Swatch.solid:
        canvas.drawRRect(
          RRect.fromRectAndRadius(box.deflate(1), const Radius.circular(3)),
          Paint()..color = color,
        );
      case _Swatch.expected:
        _paintExpected(canvas, box.deflate(1), color);
      case _Swatch.line:
        canvas.drawPath(
          _dashed(
            Path()
              ..moveTo(0, size.height / 2)
              ..lineTo(size.width, size.height / 2),
          ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = color,
        );
    }
  }

  @override
  bool shouldRepaint(_SwatchPainter old) =>
      kind != old.kind || color != old.color;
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

  /// Bawaan [YbChart.first].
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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
              const SizedBox(height: 8),
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: ratio.clamp(0, 1),
                  minHeight: 6,
                  color: color ?? YbChart.first,
                  backgroundColor: YbColors.line,
                  borderRadius: BorderRadius.circular(YbRadius.pill),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
