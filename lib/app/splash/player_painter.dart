import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'player_pose.dart';
import 'player_sprites.dart';

/// Menggambar karakter pada [pose] di [canvas], dalam koordinat bingkai
/// (288 × 336). Pemanggil mengatur penskalaan dan penempatan.
void paintPlayer(
  Canvas canvas,
  PlayerSprites sprites,
  PlayerPose pose, {
  Color shadowColor = const Color(0x22000000),
}) {
  if (pose.opacity <= 0) return;
  // Bayangan lantai: tetap di tanah, tidak ikut terangkat.
  final shadowW = 120 * pose.shadow;
  canvas.drawOval(
    Rect.fromCenter(
      center: Offset(150 + pose.dx, playerGroundY + 4),
      width: shadowW,
      height: 16 * pose.shadow + 4,
    ),
    Paint()
      ..color = shadowColor.withValues(alpha: shadowColor.a * pose.opacity),
  );

  final base = pose.frame.floor().clamp(0, smashFrameCount - 1);
  final next = (base + 1).clamp(0, smashFrameCount - 1);
  final mix = (pose.frame - base).clamp(0.0, 1.0);
  final at = Offset(pose.dx, -pose.lift);
  final paint = Paint()..filterQuality = FilterQuality.medium;
  paint.color = const Color(0xFFFFFFFF).withValues(alpha: pose.opacity);
  canvas.drawImage(sprites[base], at, paint);
  if (mix > 0 && next != base) {
    paint.color = const Color(0xFFFFFFFF).withValues(alpha: pose.opacity * mix);
    canvas.drawImage(sprites[next], at, paint);
  }
}

/// Penskalaan bingkai ke layar: karakter selebar 0,62 lebar layar, tidak lebih
/// tinggi dari 0,4 tinggi layar, dengan lantai di 0,72 tinggi.
class PlayerPlacement {
  PlayerPlacement(Size size) {
    scale = (0.62 * size.width / smashFrameSize.width).clamp(
      0.0,
      0.4 * size.height / smashFrameSize.height,
    );
    ground = Offset(size.width / 2, size.height * 0.72);
  }

  late final double scale;
  late final Offset ground;

  /// Titik bingkai [p] di layar (tengah bingkai di tengah layar).
  Offset toScreen(Offset p) =>
      ground +
      Offset(p.dx - smashFrameSize.width / 2, p.dy - playerGroundY) * scale;

  Matrix4 get matrix => Matrix4.identity()
    ..translateByDouble(ground.dx, ground.dy, 0, 1)
    ..scaleByDouble(scale, scale, 1, 1)
    ..translateByDouble(-smashFrameSize.width / 2, -playerGroundY, 0, 1);
}

class PlayerPainter extends CustomPainter {
  PlayerPainter({required this.sprites, required this.pose, this.shadowColor});

  final PlayerSprites sprites;
  final PlayerPose pose;
  final Color? shadowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final place = PlayerPlacement(size);
    canvas.save();
    canvas.transform(place.matrix.storage);
    paintPlayer(
      canvas,
      sprites,
      pose,
      shadowColor: shadowColor ?? const Color(0x22000000),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(PlayerPainter old) =>
      old.pose != pose || old.sprites != sprites;
}

/// Gambar sementara untuk uji: karakter pada [pose] di atas latar putih.
Future<ui.Image> renderPlayer(PlayerSprites sprites, PlayerPose pose) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Offset.zero & smashFrameSize,
    Paint()..color = const Color(0xFFFFFFFF),
  );
  paintPlayer(canvas, sprites, pose);
  return recorder.endRecording().toImage(
    smashFrameSize.width.toInt(),
    smashFrameSize.height.toInt(),
  );
}
