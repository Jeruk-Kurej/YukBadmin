import 'package:flutter/material.dart';

import 'platform.dart';
import 'theme.dart';

/// Ukuran pegangan slider gaya iOS 26: kapsul putih lebih lebar daripada
/// tingginya, sedikit membesar saat digeser.
const _thumbSize = Size(38, 24);
const _grow = 0.12;

void _paintCapsule(Canvas canvas, Offset center, double activation) {
  final scale = 1 + _grow * activation;
  final rect = Rect.fromCenter(
    center: center,
    width: _thumbSize.width * scale,
    height: _thumbSize.height * scale,
  );
  final rrect = RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2));
  // Bayangan lembut biru malam, sama dengan kedalaman kartu.
  canvas.drawRRect(
    rrect.shift(const Offset(0, 2)),
    Paint()
      ..color = YbColors.night.withValues(alpha: 0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
  );
  canvas.drawRRect(rrect, Paint()..color = YbSliderColors.thumb);
  canvas.drawRRect(
    rrect,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5
      ..color = YbColors.night.withValues(alpha: 0.08),
  );
}

/// Warna slider yang tidak ikut tema gelap: kenop tetap putih seperti
/// `CupertinoSwitch`.
abstract final class YbSliderColors {
  static const thumb = Color(0xFFFFFFFF);

  /// Jalur yang belum terisi: abu kontrol yang tipis, terlihat di atas krem
  /// maupun kartu putih.
  static Color get track => YbColors.control.withValues(alpha: 0.25);
}

/// Pegangan kapsul untuk [Slider].
class YbCapsuleThumb extends SliderComponentShape {
  const YbCapsuleThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => _thumbSize;

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) => _paintCapsule(context.canvas, center, activationAnimation.value);
}

/// Pegangan kapsul untuk [RangeSlider].
class YbCapsuleRangeThumb extends RangeSliderThumbShape {
  const YbCapsuleRangeThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => _thumbSize;

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    bool isDiscrete = false,
    bool isEnabled = false,
    bool? isOnTop,
    TextDirection? textDirection,
    required SliderThemeData sliderTheme,
    Thumb? thumb,
    bool? isPressed,
  }) => _paintCapsule(context.canvas, center, activationAnimation.value);
}

/// Tema slider gaya iOS: jalur 6 pt membulat, tanpa titik langkah, tanpa
/// riak, dan tanpa label melayang (nilainya sudah tertulis di samping
/// judul). Area sentuh tetap 44 pt lewat overlay transparan.
///
/// Di Android pegangannya bulat biru di jalur yang tipis, seperti di desain.
SliderThemeData ybSliderTheme() => ybIos ? _iosSlider() : _materialSlider();

SliderThemeData _materialSlider() => SliderThemeData(
  trackHeight: 5,
  activeTrackColor: YbColors.primary,
  inactiveTrackColor: YbSliderColors.track,
  disabledActiveTrackColor: YbColors.primary.withValues(alpha: 0.4),
  disabledInactiveTrackColor: YbSliderColors.track,
  thumbColor: YbColors.primary,
  thumbShape: const RoundSliderThumbShape(
    enabledThumbRadius: 11.5,
    elevation: 0,
  ),
  rangeThumbShape: const RoundRangeSliderThumbShape(
    enabledThumbRadius: 11.5,
    elevation: 0,
  ),
  trackShape: const RoundedRectSliderTrackShape(),
  rangeTrackShape: const RoundedRectRangeSliderTrackShape(),
  tickMarkShape: SliderTickMarkShape.noTickMark,
  rangeTickMarkShape: const RoundRangeSliderTickMarkShape(tickMarkRadius: 0),
  // Nilainya sudah tertulis di samping judul.
  showValueIndicator: ShowValueIndicator.never,
);

SliderThemeData _iosSlider() => SliderThemeData(
  trackHeight: 6,
  activeTrackColor: YbColors.primary,
  inactiveTrackColor: YbSliderColors.track,
  disabledActiveTrackColor: YbColors.primary.withValues(alpha: 0.4),
  disabledInactiveTrackColor: YbSliderColors.track,
  thumbColor: YbSliderColors.thumb,
  overlayColor: Colors.transparent,
  overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
  thumbShape: const YbCapsuleThumb(),
  rangeThumbShape: const YbCapsuleRangeThumb(),
  trackShape: const RoundedRectSliderTrackShape(),
  rangeTrackShape: const RoundedRectRangeSliderTrackShape(),
  tickMarkShape: SliderTickMarkShape.noTickMark,
  rangeTickMarkShape: const RoundRangeSliderTickMarkShape(tickMarkRadius: 0),
  showValueIndicator: ShowValueIndicator.never,
);
