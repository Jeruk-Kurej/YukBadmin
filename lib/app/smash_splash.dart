import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/widgets/yb_brand.dart' show YbLogoMark;
import 'theme.dart';

/// Animasi pembuka hanya di app sungguhan (diisi `main`); tes langsung
/// melihat isi app.
final splashEnabledProvider = Provider<bool>((ref) => false);

/// Lebar kotak logo di layar pembuka bawaan HP (launch_logo 96 dp). Logo di
/// animasi digambar di posisi dan ukuran yang sama supaya perpindahannya
/// tidak terlihat.
const _logoBox = 96.0;

/// Pembuka "smash": kok di tengah (sama dengan layar pembuka bawaan), pemain
/// melompat dan men-smash kok, kok melesat ke kanan bawah, lalu lingkaran
/// dari titik jatuhnya membuka app. Kalau pengguna mengurangi animasi di
/// pengaturan HP, pembuka hanya memudar.
class SmashSplash extends StatefulWidget {
  const SmashSplash({super.key, required this.child});

  /// Isi app yang dibuka di akhir animasi.
  final Widget child;

  @override
  State<SmashSplash> createState() => _SmashSplashState();
}

class _SmashSplashState extends State<SmashSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );
  var _done = false;
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      // Tanpa adegan smash: langsung ke bagian membuka app.
      _c.duration = const Duration(milliseconds: 350);
    }
    _c.forward().whenComplete(() {
      if (mounted) setState(() => _done = true);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        // App sedikit membesar lalu "mendarat" saat terbuka.
        AnimatedBuilder(
          animation: _c,
          builder: (context, child) {
            final t = reduced ? 1.0 : _interval(_c.value, 0.62, 1.0);
            return Transform.scale(
              scale: 1.04 - 0.04 * Curves.easeOutCubic.transform(t),
              child: child,
            );
          },
          child: widget.child,
        ),
        // Selama animasi, ketukan tidak sampai ke app, dan ikon status bar
        // putih di atas latar biru malam.
        Positioned.fill(
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: AbsorbPointer(
              child: Semantics(
                label: 'YukBadmin',
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (context, _) => reduced
                      ? Opacity(
                          opacity: 1 - _c.value,
                          child: _StillLogo(color: YbColors.night),
                        )
                      : CustomPaint(
                          painter: _SmashPainter(
                            t: _c.value,
                            night: YbColors.night,
                            ink: YbColors.onNight,
                            lime: YbColors.accent,
                          ),
                          child: _FlyingLogo(t: _c.value),
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Posisi 0..1 di dalam rentang [a, b] animasi.
double _interval(double t, double a, double b) =>
    ((t - a) / (b - a)).clamp(0.0, 1.0);

/// Saat raket mengenai kok.
const _impact = 0.46;

/// Titik kok di layar, relatif terhadap tengah, pada waktu [t].
Offset _shuttleOffset(double t, Size size) {
  if (t <= _impact) {
    // Melayang pelan sebelum dipukul.
    return Offset(0, -4 * math.sin(t / _impact * math.pi));
  }
  final f = Curves.easeInQuad.transform(_interval(t, _impact, 0.64));
  return Offset(size.width * 0.62, size.height * 0.5) * f;
}

/// Logo kok yang dipukul: berputar sampai kepalanya di depan, lalu melesat.
class _FlyingLogo extends StatelessWidget {
  const _FlyingLogo({required this.t});

  final double t;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final turn = Curves.easeOutCubic.transform(_interval(t, _impact, 0.52));
    final shrink = 1 - 0.35 * _interval(t, _impact, 0.64);
    // Kepala kok di logo menghadap kiri (sekitar 159°); diputar sampai
    // menghadap arah terbangnya.
    final flight = _shuttleOffset(1, size);
    final target = math.atan2(flight.dy, flight.dx) - 159 * math.pi / 180;
    final angle = target * turn;
    return Center(
      child: Transform.translate(
        offset: _shuttleOffset(t, size),
        child: Transform.rotate(
          angle: angle,
          child: Transform.scale(
            scale: shrink,
            child: const SizedBox.square(
              dimension: _logoBox,
              child: Center(child: YbLogoMark(width: _logoBox, onDark: true)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pembuka diam untuk pengguna yang mengurangi animasi.
class _StillLogo extends StatelessWidget {
  const _StillLogo({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: color,
    child: const Center(
      child: SizedBox.square(
        dimension: _logoBox,
        child: Center(child: YbLogoMark(width: _logoBox, onDark: true)),
      ),
    ),
  );
}

class _SmashPainter extends CustomPainter {
  _SmashPainter({
    required this.t,
    required this.night,
    required this.ink,
    required this.lime,
  });

  final double t;
  final Color night;
  final Color ink;
  final Color lime;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    _paintBackground(canvas, size, c);
    _paintPlayer(canvas, c);
    _paintImpact(canvas, c);
    _paintTrail(canvas, size, c);
  }

  /// Latar biru malam dengan lubang lingkaran yang membesar dari titik
  /// jatuhnya kok, memperlihatkan app di bawahnya.
  void _paintBackground(Canvas canvas, Size size, Offset c) {
    final reveal = Curves.easeInOutCubic.transform(_interval(t, 0.58, 0.97));
    final full = Offset.zero & size;
    if (reveal <= 0) {
      canvas.drawRect(full, Paint()..color = night);
      return;
    }
    final from = c + _shuttleOffset(0.58, size);
    final focus = Offset(
      from.dx.clamp(0, size.width),
      from.dy.clamp(0, size.height),
    );
    final far = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ].map((p) => (p - focus).distance).reduce(math.max);
    final hole = Path()
      ..addOval(Rect.fromCircle(center: focus, radius: far * reveal));
    canvas.drawPath(
      Path.combine(PathOperation.difference, Path()..addRect(full), hole),
      Paint()..color = night,
    );
  }

  /// Pemain garis: masuk dari kiri bawah, melompat, mengayun raket lewat
  /// atas kepala, lalu mengikuti ayunan setelah memukul.
  void _paintPlayer(Canvas canvas, Offset c) {
    final enter = Curves.easeOutCubic.transform(_interval(t, 0.06, 0.32));
    final leave = _interval(t, 0.58, 0.7);
    final opacity = (enter * (1 - leave)).clamp(0.0, 1.0);
    if (opacity <= 0) return;

    // Lompatan: naik saat ancang-ancang, turun setelah memukul.
    final jump = math.sin(_interval(t, 0.22, 0.62) * math.pi) * 26;
    final slide = Offset(-70 * (1 - enter), 40 * (1 - enter));
    // Bahu ditempatkan supaya kepala raket tepat di kok saat memukul.
    final shoulder = c + const Offset(-88, 34) + slide - Offset(0, jump);

    // Sudut ayunan (derajat, searah jarum jam dari kanan): dari belakang
    // kepala, lewat atas, mengenai kok, lalu ikut ke depan bawah.
    final contact = math.atan2(-34, 88) * 180 / math.pi;
    const windUp = -125.0;
    final double swing;
    if (t < 0.3) {
      swing = windUp;
    } else if (t < _impact) {
      final f = Curves.easeInQuad.transform(_interval(t, 0.3, _impact));
      swing = windUp + (contact - windUp) * f;
    } else {
      final f = Curves.easeOutCubic.transform(_interval(t, _impact, 0.6));
      swing = contact + (55 - contact) * f;
    }
    final a = swing * math.pi / 180;
    final dir = Offset(math.cos(a), math.sin(a));

    // Pemain dipudarkan sebagai satu lapisan supaya sambungan garisnya
    // tidak tampak belang.
    canvas.saveLayer(
      null,
      Paint()..color = Colors.white.withValues(alpha: opacity),
    );
    final body = Paint()
      ..color = ink.withValues(alpha: 0.92)
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    final head = shoulder + const Offset(-5, -26);
    final hip = shoulder + const Offset(-17, 50);
    canvas.drawCircle(head, 11, Paint()..color = body.color);
    canvas.drawLine(shoulder, hip, body);
    // Kaki menekuk di udara.
    canvas.drawPath(
      Path()
        ..moveTo(hip.dx, hip.dy)
        ..lineTo(hip.dx - 24, hip.dy + 27)
        ..lineTo(hip.dx - 12, hip.dy + 56),
      body,
    );
    canvas.drawPath(
      Path()
        ..moveTo(hip.dx, hip.dy)
        ..lineTo(hip.dx + 15, hip.dy + 24)
        ..lineTo(hip.dx + 29, hip.dy + 46),
      body,
    );
    // Tangan kiri menunjuk kok untuk membidik.
    canvas.drawPath(
      Path()
        ..moveTo(shoulder.dx, shoulder.dy)
        ..lineTo(shoulder.dx + 19, shoulder.dy - 26)
        ..lineTo(shoulder.dx + 37, shoulder.dy - 39),
      body,
    );

    // Lengan raket dan raketnya.
    final hand = shoulder + dir * 40;
    canvas.drawLine(shoulder, hand, body);
    final throat = hand + dir * 30;
    canvas.drawLine(
      hand,
      throat,
      Paint()
        ..color = ink.withValues(alpha: 0.92)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    final headCenter = throat + dir * 24;
    canvas.save();
    canvas.translate(headCenter.dx, headCenter.dy);
    canvas.rotate(a);
    final oval = Rect.fromCenter(center: Offset.zero, width: 46, height: 34);
    canvas.drawOval(oval, Paint()..color = lime.withValues(alpha: 0.18));
    canvas.drawOval(
      oval,
      Paint()
        ..color = lime
        ..strokeWidth = 3.5
        ..style = PaintingStyle.stroke,
    );
    canvas.restore();

    // Bayangan gerak raket saat ayunan cepat.
    if (t > 0.38 && t < 0.52) {
      final blur = Paint()
        ..color = lime.withValues(alpha: 0.22)
        ..strokeWidth = 20
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawArc(
        Rect.fromCircle(center: shoulder, radius: 94),
        a - 0.9,
        0.9,
        false,
        blur,
      );
    }
    canvas.restore();
  }

  /// Kilatan dan garis kecepatan saat raket mengenai kok.
  void _paintImpact(Canvas canvas, Offset c) {
    final f = _interval(t, _impact, 0.6);
    if (f <= 0 || f >= 1) return;
    final fade = 1 - f;
    canvas.drawCircle(
      c,
      18 + 70 * Curves.easeOutCubic.transform(f),
      Paint()
        ..color = lime.withValues(alpha: 0.7 * fade)
        ..strokeWidth = 4 * fade + 1
        ..style = PaintingStyle.stroke,
    );
    final ray = Paint()
      ..color = ink.withValues(alpha: 0.8 * fade)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + math.pi / 8;
      final d = Offset(math.cos(a), math.sin(a));
      final start = 40 + 40 * f;
      canvas.drawLine(c + d * start, c + d * (start + 22 * fade), ray);
    }
  }

  /// Jejak limau di belakang kok yang melesat.
  void _paintTrail(Canvas canvas, Size size, Offset c) {
    if (t <= _impact + 0.02) return;
    final fade = 1 - _interval(t, 0.62, 0.8);
    if (fade <= 0) return;
    final head = c + _shuttleOffset(t, size);
    final tail = c + _shuttleOffset(math.max(_impact, t - 0.06), size);
    if ((head - tail).distance < 1) return;
    canvas.drawLine(
      tail,
      head,
      Paint()
        ..shader = ui.Gradient.linear(tail, head, [
          lime.withValues(alpha: 0),
          lime.withValues(alpha: 0.85 * fade),
        ])
        ..strokeWidth = 10
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SmashPainter old) =>
      old.t != t || old.night != night || old.lime != lime;
}
