import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/splash/player_painter.dart';
import 'package:yukbadmin/app/splash/player_pose.dart';
import 'package:yukbadmin/app/splash/player_sprites.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('12 bingkai terbaca dengan ukuran yang benar', (tester) async {
    final sprites = (await tester.runAsync(PlayerSprites.load))!;
    for (var i = 0; i < smashFrameCount; i++) {
      expect(sprites[i].width, smashFrameSize.width.toInt(), reason: 'bingkai ${i + 1}');
      expect(sprites[i].height, smashFrameSize.height.toInt());
    }
    sprites.dispose();
  });

  testWidgets('titik pukul ada di wajah raket pada bingkai 7', (tester) async {
    final sprites = (await tester.runAsync(PlayerSprites.load))!;
    final image = sprites[6];
    final data = (await tester.runAsync(
      () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
    ))!;
    int alphaAt(int x, int y) => data.getUint8((y * image.width + x) * 4 + 3);
    // Ada gambar di sekitar titik pukul, dan kok bawaan gambar sudah dibuang.
    var near = 0;
    for (var dy = -14; dy <= 14; dy++) {
      for (var dx = -14; dx <= 14; dx++) {
        if (alphaAt(racketContactPoint.dx.toInt() + dx, racketContactPoint.dy.toInt() + dy) > 0) near++;
      }
    }
    expect(near, greaterThan(20));
    expect(alphaAt(250, 10), 0);
    sprites.dispose();
  });

  testWidgets('semua bingkai tergambar tanpa galat', (tester) async {
    final sprites = (await tester.runAsync(PlayerSprites.load))!;
    for (var i = 0; i < smashFrameCount; i++) {
      await tester.runAsync(
        () => renderPlayer(sprites, PlayerPose(frame: i + 0.5, lift: 20)),
      );
    }
    sprites.dispose();
  });
}
