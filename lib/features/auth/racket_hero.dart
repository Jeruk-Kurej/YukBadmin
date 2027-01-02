import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/widgets/racket_paint.dart';

/// Bagian atas layar Masuk: kepala raket besar di ruang gelap yang memudar ke
/// biru malam, lalu nama app di kiri bawah. Gambarnya diam, jadi cukup
/// digambar sekali.
class RacketHero extends StatelessWidget {
  const RacketHero({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Stack(
      children: [
        const Positioned.fill(
          child: ExcludeSemantics(
            child: RepaintBoundary(
              child: CustomPaint(painter: YbRacketPainter(fade: true)),
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 22,
          child: Semantics(
            header: true,
            label: 'YukBadmin',
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Text(
                'Yuk\nBadmin',
                // Nama app bagian dari gambar, jadi ukurannya mengikuti
                // kotaknya, bukan ukuran teks HP.
                textScaler: TextScaler.noScaling,
                style: YbText.hero(
                  size: box.maxHeight < 380 ? 44 : 56,
                  color: YbColors.onNight,
                  height: 0.95,
                ).copyWith(letterSpacing: -1.6),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
