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

/// Lama animasi pembuka penuh.
const splashDuration = Duration(milliseconds: 2400);

/// Pembuka "smash": kok di tengah (sama dengan layar pembuka bawaan), pemain
/// berjersey limau melompat dan men-smash kok, kok melesat ke kanan seperti
/// meteor berapi, lalu layar terbakar seperti kertas dari tepi kanan dan
/// membuka app. Kalau pengguna mengurangi animasi di pengaturan HP, pembuka
/// hanya memudar.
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
    duration: splashDuration,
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
            final t = reduced ? 1.0 : _interval(_c.value, _burnStart, 1.0);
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
const _impact = 0.42;

/// Saat kok keluar dari tepi kanan layar.
const _exit = 0.54;

/// Saat tepi kanan mulai terbakar, dan saat seluruh layar habis terbakar.
const _burnStart = 0.53;
const _burnEnd = 0.98;

/// Titik kok di layar, relatif terhadap tengah, pada waktu [t].
Offset _shuttleOffset(double t, Size size) {
  if (t <= _impact) {
    // Melayang pelan sebelum dipukul.
    return Offset(0, -4 * math.sin(t / _impact * math.pi));
  }
  final f = Curves.easeInQuad.transform(_interval(t, _impact, _exit));
  return _flightEnd(size) * f;
}

/// Titik kok keluar layar, sedikit di luar tepi kanan.
Offset _flightEnd(Size size) => Offset(size.width / 2 + 70, size.height * 0.16);

/// Tinggi titik kok menghantam tepi kanan, tempat api mulai membakar.
double _impactY(Size size) {
  final end = _flightEnd(size);
  return size.height / 2 + end.dy * (size.width / 2) / end.dx;
}

/// Posisi garis bakar (x) pada ketinggian [y] saat pembakaran sudah [p]
/// (0 = belum terbakar, 1 = habis). Garisnya bergerigi seperti kertas yang
/// terbakar, dan tepi dekat titik hantaman kok terbakar lebih dulu.
/// [flicker] menggerakkan gerigi kecil supaya apinya tampak hidup.
@visibleForTesting
double burnFrontX({
  required double y,
  required double p,
  required Size size,
  required double impactY,
  double flicker = 0,
}) {
  const margin = 40.0;
  const bulge = 170.0;
  final w = size.width;
  // Lekukan di dekat titik hantaman tumbuh cepat di awal.
  final grow = Curves.easeOutCubic.transform((p * 4).clamp(0.0, 1.0));
  final d = (y - impactY) / (size.height * 0.3);
  final near = math.exp(-d * d);
  final jagged =
      14 * math.sin(y * 0.045 + 1.3) +
      9 * math.sin(y * 0.11 + 0.4) +
      3 * math.sin(y * 0.23 + 2.1) +
      1.5 * math.sin(y * 0.5 + flicker);
  return w +
      margin -
      p * (w + 2 * margin + bulge) -
      bulge * near * grow +
      jagged * grow;
}

/// Angka acak tetap 0..1 untuk partikel ke-[i]; hasilnya sama di setiap
/// bingkai supaya partikel tidak melompat-lompat.
double _rand(int i, int salt) {
  final v = math.sin(i * 12.9898 + salt * 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

/// Logo kok yang dipukul: berputar sampai kepalanya di depan, lalu melesat.
class _FlyingLogo extends StatelessWidget {
  const _FlyingLogo({required this.t});

  final double t;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final turn = Curves.easeOutCubic.transform(_interval(t, _impact, 0.48));
    final shrink = 1 - 0.4 * _interval(t, _impact, _exit);
    // Kepala kok di logo menghadap kiri (sekitar 159°); diputar sampai
    // menghadap arah terbangnya.
    final flight = _flightEnd(size);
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

  /// Kemajuan pembakaran 0..1.
  double get _burn =>
      Curves.easeInCubic.transform(_interval(t, _burnStart, _burnEnd));

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final burnRaw = _interval(t, _burnStart, _burnEnd);
    final front = _frontPoints(size);
    final paper = _paperPath(size, front);

    // Bagian layar yang belum terbakar: latar, pemain, dan kilatan.
    canvas.save();
    if (burnRaw > 0) canvas.clipPath(paper);
    canvas.drawRect(Offset.zero & size, Paint()..color = night);
    _paintPlayer(canvas, c);
    _paintImpact(canvas, c);
    if (burnRaw > 0) _paintCharredEdge(canvas, front);
    canvas.restore();

    if (burnRaw > 0) _paintFlame(canvas, front);
    _paintMeteor(canvas, size, c);
    if (burnRaw > 0) _paintEmbers(canvas, size, burnRaw);
  }

  /// Titik-titik garis bakar dari atas ke bawah layar.
  List<Offset> _frontPoints(Size size) {
    final impactY = _impactY(size);
    final p = _burn;
    final flicker = t * 90;
    return [
      for (var y = -8.0; y <= size.height + 8; y += 6)
        Offset(
          burnFrontX(
            y: y,
            p: p,
            size: size,
            impactY: impactY,
            flicker: flicker,
          ),
          y,
        ),
    ];
  }

  /// Bentuk "kertas" yang tersisa: semua yang di kiri garis bakar.
  Path _paperPath(Size size, List<Offset> front) {
    final path = Path()..moveTo(-1000, front.first.dy);
    for (final p in front) {
      path.lineTo(p.dx, p.dy);
    }
    return path
      ..lineTo(-1000, front.last.dy)
      ..close();
  }

  Path _frontPath(List<Offset> front) {
    final path = Path()..moveTo(front.first.dx, front.first.dy);
    for (final p in front.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    return path;
  }

  /// Pinggiran kertas yang hangus, tepat di dalam garis bakar.
  void _paintCharredEdge(Canvas canvas, List<Offset> front) {
    final edge = _frontPath(front);
    canvas.drawPath(
      edge,
      Paint()
        ..color = YbBrand.char.withValues(alpha: 0.85)
        ..strokeWidth = 34
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(
      edge,
      Paint()
        ..color = YbBrand.char
        ..strokeWidth = 12
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Bara menyala di sepanjang garis bakar.
  void _paintFlame(Canvas canvas, List<Offset> front) {
    final edge = _frontPath(front);
    final glow = 0.85 + 0.15 * math.sin(t * 120);
    canvas.drawPath(
      edge,
      Paint()
        ..color = YbBrand.fireRed.withValues(alpha: 0.55 * glow)
        ..strokeWidth = 18
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawPath(
      edge,
      Paint()
        ..color = YbBrand.fireOrange.withValues(alpha: glow)
        ..strokeWidth = 6
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    canvas.drawPath(
      edge,
      Paint()
        ..color = YbBrand.fireYellow
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Bara kecil dan serpihan kertas hangus yang terlepas dari garis bakar
  /// lalu melayang naik.
  void _paintEmbers(Canvas canvas, Size size, double burnRaw) {
    final impactY = _impactY(size);
    double frontAt(double y, double raw) => burnFrontX(
      y: y,
      p: Curves.easeInCubic.transform(raw),
      size: size,
      impactY: impactY,
    );

    // Bara: titik menyala yang naik lalu padam.
    const embers = 80;
    const emberLife = 0.2;
    for (var i = 0; i < embers; i++) {
      final born = (i / embers) * 0.85;
      final age = (burnRaw - born) / emberLife;
      if (age <= 0 || age >= 1) continue;
      // Bara pertama menyembur dari titik hantaman kok.
      final y0 = i < 18
          ? impactY + (_rand(i, 1) - 0.5) * size.height * 0.3
          : _rand(i, 1) * size.height;
      final x0 = math.min(frontAt(y0, born), size.width - 2);
      final drift = (_rand(i, 2) - 0.3) * 70;
      final rise = 60 + _rand(i, 3) * 110;
      final sway = math.sin(age * 6 + i) * 6;
      final pos = Offset(x0 + drift * age + sway, y0 - rise * age);
      final heat = 1 - age;
      final color = Color.lerp(
        YbBrand.fireRed,
        Color.lerp(YbBrand.fireOrange, YbBrand.fireYellow, heat)!,
        heat,
      )!;
      final r = 1.2 + _rand(i, 4) * 2.4;
      canvas.drawCircle(
        pos,
        r * 2.6,
        Paint()
          ..color = color.withValues(alpha: 0.35 * heat)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawCircle(pos, r, Paint()..color = color.withValues(alpha: heat));
    }

    // Serpihan kertas: potongan hangus berpinggiran menyala yang berputar.
    const flakes = 28;
    const flakeLife = 0.3;
    for (var i = 0; i < flakes; i++) {
      final born = (i / flakes) * 0.8;
      final age = (burnRaw - born) / flakeLife;
      if (age <= 0 || age >= 1) continue;
      final y0 = i < 6
          ? impactY + (_rand(i, 5) - 0.5) * size.height * 0.25
          : _rand(i, 5) * size.height;
      final x0 = math.min(frontAt(y0, born), size.width - 4);
      final pos = Offset(
        x0 + (12 + _rand(i, 6) * 50) * age,
        y0 - (40 + _rand(i, 7) * 90) * age,
      );
      final s = 4 + _rand(i, 8) * 6;
      final fade = 1 - age;
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(age * (3 + _rand(i, 9) * 5) + i);
      final flake = Path()
        ..moveTo(-s, -s * 0.4)
        ..lineTo(s * 0.2, -s * 0.7)
        ..lineTo(s, s * 0.1)
        ..lineTo(-s * 0.1, s * 0.6)
        ..close();
      canvas.drawPath(
        flake,
        Paint()..color = YbBrand.ash.withValues(alpha: 0.9 * fade),
      );
      canvas.drawPath(
        flake,
        Paint()
          ..color = YbBrand.fireOrange.withValues(alpha: fade)
          ..strokeWidth = 1.2
          ..style = PaintingStyle.stroke,
      );
      canvas.restore();
    }
  }

  /// Pemain bergaya ilustrasi datar: masuk dari kiri bawah, melompat,
  /// mengayun raket lewat atas kepala, lalu mengikuti ayunan setelah memukul.
  void _paintPlayer(Canvas canvas, Offset c) {
    final enter = Curves.easeOutCubic.transform(_interval(t, 0.04, 0.24));
    if (enter <= 0) return;

    // Lompatan memuncak tepat saat memukul.
    const peak = 30.0;
    final jump = math.sin(_interval(t, 0.2, 0.64) * math.pi) * peak;
    final air = jump / peak;
    final slide = Offset(-70 * (1 - enter), 40 * (1 - enter));

    // Sudut ayunan (derajat, searah jarum jam dari kanan): dari belakang
    // kepala, lewat atas, mengenai kok, lalu ikut ke depan bawah.
    const contact = -50.0;
    const windUp = -150.0;
    const follow = 40.0;
    final double swing;
    if (t < 0.28) {
      swing = windUp;
    } else if (t < _impact) {
      final f = Curves.easeInQuad.transform(_interval(t, 0.28, _impact));
      swing = windUp + (contact - windUp) * f;
    } else {
      final f = Curves.easeOutCubic.transform(_interval(t, _impact, 0.58));
      swing = contact + (follow - contact) * f;
    }
    final a = swing * math.pi / 180;
    final dir = Offset(math.cos(a), math.sin(a));
    final perp = Offset(-dir.dy, dir.dx);

    // Bahu raket ditempatkan supaya kepala raket (108 px dari bahu) tepat
    // di kok saat memukul.
    const reach = 108.0;
    final contactDir = Offset(
      math.cos(contact * math.pi / 180),
      math.sin(contact * math.pi / 180),
    );
    final back = c - contactDir * reach + slide + Offset(0, peak - jump);
    final mid = back + const Offset(16, -2);
    final front = mid + const Offset(14, 2);

    canvas.saveLayer(
      null,
      Paint()..color = Colors.white.withValues(alpha: enter),
    );

    Paint fill(Color color) => Paint()..color = color;
    Paint limb(Color color, double width) => Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    Path line(List<Offset> pts) {
      final p = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final q in pts.skip(1)) {
        p.lineTo(q.dx, q.dy);
      }
      return p;
    }

    final jersey = lime;
    final jerseyShade = YbBrand.featherLime;
    const shorts = YbBrand.featherBlue;
    const skin = YbBrand.skin;
    const skinShade = YbBrand.skinShade;

    // Kaki: menekuk lebih dalam saat di udara.
    final backHip = mid + const Offset(-9, 70);
    final frontHip = mid + const Offset(9, 70);
    final backKnee = backHip + Offset(-14 - 8 * air, 28);
    final backAnkle = backHip + Offset(-22 - 18 * air, 56 - 8 * air);
    final frontKnee = frontHip + Offset(12 + 8 * air, 26 - 4 * air);
    final frontAnkle = frontHip + Offset(6 + 2 * air, 56 - 6 * air);
    void leg(Offset hip, Offset knee, Offset ankle, Color tone) {
      canvas.drawPath(line([hip, knee, ankle]), limb(tone, 12));
      // Kaus kaki putih dan sepatu.
      canvas.drawLine(Offset.lerp(knee, ankle, 0.7)!, ankle, limb(ink, 12));
      canvas.save();
      canvas.translate(ankle.dx + 6, ankle.dy + 3);
      canvas.rotate(0.15 - 0.25 * air);
      final shoe = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-12, -6, 24, 11),
        const Radius.circular(6),
      );
      canvas.drawRRect(shoe, fill(ink));
      canvas.drawRect(const Rect.fromLTWH(-12, 2, 24, 3), fill(shorts));
      canvas.restore();
    }

    leg(backHip, backKnee, backAnkle, skinShade);

    // Lengan raket dan raketnya, di belakang badan.
    final hand = back + dir * 54;
    final elbow = back + dir * 27 + perp * 4;
    final headCenter = hand + dir * 54;
    canvas.drawLine(hand - dir * 4, hand + dir * 14, limb(shorts, 6));
    canvas.drawLine(hand + dir * 14, hand + dir * 34, limb(ink, 2.5));
    canvas.save();
    canvas.translate(headCenter.dx, headCenter.dy);
    canvas.rotate(a);
    final oval = Rect.fromCenter(center: Offset.zero, width: 44, height: 32);
    canvas.save();
    canvas.clipPath(Path()..addOval(oval));
    canvas.drawRect(oval, fill(ink.withValues(alpha: 0.14)));
    final string = limb(ink.withValues(alpha: 0.45), 1);
    for (var i = -2; i <= 2; i++) {
      canvas.drawLine(Offset(i * 8.0, -16), Offset(i * 8.0, 16), string);
      canvas.drawLine(Offset(-22, i * 6.0), Offset(22, i * 6.0), string);
    }
    canvas.restore();
    canvas.drawOval(oval, limb(YbBrand.featherBlueOnDark, 3.5));
    canvas.restore();
    canvas.drawPath(line([back, elbow, hand]), limb(skinShade, 10));
    canvas.drawCircle(hand, 6, fill(skinShade));
    // Lengan baju.
    canvas.drawLine(back, Offset.lerp(back, elbow, 0.55)!, limb(jersey, 16));

    // Bayangan gerak raket saat ayunan cepat.
    if (t > 0.34 && t < 0.48) {
      canvas.drawArc(
        Rect.fromCircle(center: back, radius: reach),
        a - 0.9,
        0.9,
        false,
        limb(lime.withValues(alpha: 0.22), 22),
      );
    }

    // Kaki depan, celana, dan jersey.
    leg(frontHip, frontKnee, frontAnkle, skin);
    canvas.drawPath(
      line([
        back + const Offset(-1, 48),
        front + const Offset(5, 48),
        front + const Offset(9, 74),
        mid + const Offset(1, 70),
        back + const Offset(-6, 76),
      ])..close(),
      fill(shorts),
    );
    final torso = line([
      back + const Offset(-7, -3),
      front + const Offset(7, -3),
      front + const Offset(5, 50),
      back + const Offset(-1, 52),
    ])..close();
    canvas.drawPath(torso, fill(jersey));
    canvas.drawPath(torso, limb(jersey, 8));
    // Sisi jersey yang lebih gelap memberi kesan bervolume.
    canvas.save();
    canvas.clipPath(torso);
    canvas.drawRect(
      Rect.fromLTRB(back.dx - 20, back.dy - 10, back.dx + 6, back.dy + 60),
      fill(jerseyShade),
    );
    canvas.restore();
    // Garis samping biru malam.
    canvas.drawLine(
      front + const Offset(3, 6),
      front + const Offset(2, 46),
      limb(shorts, 3.5),
    );

    // Leher, kerah, dan kepala menghadap kanan.
    final head = mid + const Offset(3, -26);
    canvas.drawLine(
      mid + const Offset(1, -2),
      head + const Offset(-1, 10),
      limb(skinShade, 10),
    );
    canvas.drawArc(
      Rect.fromCircle(center: mid + const Offset(1, -3), radius: 8),
      0,
      math.pi,
      false,
      limb(shorts, 3.5),
    );
    canvas.drawCircle(head, 15, fill(skin));
    canvas.drawCircle(head + const Offset(-4, 2), 4, fill(skinShade));
    // Rambut: tutup kepala dan jambul kecil.
    canvas.drawArc(
      Rect.fromCircle(center: head + const Offset(-1, -1), radius: 16),
      170 * math.pi / 180,
      170 * math.pi / 180,
      false,
      fill(YbBrand.hair),
    );
    canvas.save();
    canvas.translate(head.dx + 5, head.dy - 13);
    canvas.rotate(-0.3);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 18, height: 9),
      fill(YbBrand.hair),
    );
    canvas.restore();
    // Mata, alis, dan senyum tipis.
    canvas.drawCircle(head + const Offset(8, -1), 1.8, fill(YbColors.onAccent));
    canvas.drawLine(
      head + const Offset(5, -6),
      head + const Offset(11, -6),
      limb(YbBrand.hair, 2),
    );
    canvas.drawLine(
      head + const Offset(8, 7),
      head + const Offset(12, 6),
      limb(skinShade, 1.6),
    );

    // Lengan depan menunjuk kok untuk membidik, lalu turun setelah memukul.
    final point = 1 - _interval(t, _impact, 0.6);
    final frontElbow = front + Offset(18, -14 * point + 14 * (1 - point));
    final frontHand = front + Offset(30, -30 * point + 30 * (1 - point));
    canvas.drawPath(line([front, frontElbow, frontHand]), limb(skin, 10));
    canvas.drawCircle(frontHand, 5.5, fill(skin));
    canvas.drawLine(
      front,
      Offset.lerp(front, frontElbow, 0.55)!,
      limb(jersey, 16),
    );

    canvas.restore();
  }

  /// Kilatan dan garis kecepatan saat raket mengenai kok.
  void _paintImpact(Canvas canvas, Offset c) {
    final f = _interval(t, _impact, 0.56);
    if (f <= 0 || f >= 1) return;
    final fade = 1 - f;
    canvas.drawCircle(
      c,
      18 + 70 * Curves.easeOutCubic.transform(f),
      Paint()
        ..color = YbBrand.fireYellow.withValues(alpha: 0.7 * fade)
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

  /// Ekor api di belakang kok yang melesat, seperti meteor.
  void _paintMeteor(Canvas canvas, Size size, Offset c) {
    if (t <= _impact + 0.01) return;
    final fade = 1 - _interval(t, _exit + 0.02, _exit + 0.12);
    if (fade <= 0) return;
    final head = c + _shuttleOffset(t, size);
    final tail = c + _shuttleOffset(math.max(_impact, t - 0.08), size);
    final length = (head - tail).distance;
    if (length < 1) return;
    final along = (head - tail) / length;
    final side = Offset(-along.dy, along.dx);

    Paint stroke(Color color, double width, {double blur = 0}) {
      final p = Paint()
        ..shader = ui.Gradient.linear(tail, head, [
          color.withValues(alpha: 0),
          color.withValues(alpha: fade),
        ])
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round;
      if (blur > 0) p.maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
      return p;
    }

    // Dari luar ke dalam: merah, oranye, kuning, lalu inti putih panas.
    canvas.drawLine(tail, head, stroke(YbBrand.fireRed, 34, blur: 12));
    canvas.drawLine(tail, head, stroke(YbBrand.fireOrange, 18, blur: 4));
    canvas.drawLine(tail, head, stroke(YbBrand.fireYellow, 9));
    canvas.drawLine(
      Offset.lerp(tail, head, 0.45)!,
      head,
      stroke(YbBrand.fireCore, 4),
    );
    // Cahaya di sekitar kok.
    canvas.drawCircle(
      head,
      36,
      Paint()
        ..color = YbBrand.fireOrange.withValues(alpha: 0.45 * fade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );

    // Percikan yang tertinggal di sepanjang ekor dan berkedip tiap bingkai.
    final frame = (t * 60).floor();
    for (var k = 0; k < 16; k++) {
      final u = _rand(k, frame);
      final spread = (_rand(k, frame + 7) - 0.5) * (8 + 26 * (1 - u));
      final pos = Offset.lerp(tail, head, u)! + side * spread;
      final color = Color.lerp(YbBrand.fireRed, YbBrand.fireYellow, u)!;
      canvas.drawCircle(
        pos,
        1 + 2 * u,
        Paint()..color = color.withValues(alpha: fade * (0.4 + 0.6 * u)),
      );
    }
  }

  @override
  bool shouldRepaint(_SmashPainter old) =>
      old.t != t || old.night != night || old.lime != lime;
}
