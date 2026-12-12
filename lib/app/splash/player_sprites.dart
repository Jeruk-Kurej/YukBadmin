import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// Jumlah bingkai gerakan smash, dan ukuran tiap bingkai (piksel).
const smashFrameCount = 12;
const smashFrameSize = Size(288, 336);

/// Bingkai gerakan smash pembuka, sudah di-decode dan siap digambar.
class PlayerSprites {
  PlayerSprites._(this._frames);

  final List<ui.Image> _frames;

  /// Membaca dan men-decode 12 bingkai dari [bundle] (bawaan: `rootBundle`).
  static Future<PlayerSprites> load([AssetBundle? bundle]) async {
    final source = bundle ?? rootBundle;
    final frames = <ui.Image>[];
    for (var i = 1; i <= smashFrameCount; i++) {
      final data = await source.load(
        'assets/splash/smash/f${i.toString().padLeft(2, '0')}.png',
      );
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      frames.add((await codec.getNextFrame()).image);
      codec.dispose();
    }
    return PlayerSprites._(frames);
  }

  /// Bingkai ke-[i] (mulai dari 0).
  ui.Image operator [](int i) => _frames[i];

  void dispose() {
    for (final image in _frames) {
      image.dispose();
    }
    _frames.clear();
  }
}
