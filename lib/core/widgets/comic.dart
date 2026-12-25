import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import 'idle_motion.dart';
import 'mascot.dart';
import 'yb_brand.dart' show paintShuttle;

/// Unsur komik YukBadmin. Semuanya turunan tiket sesi: limau dan biru malam,
/// tepi tegas, bayangan padat. Dipakai di kartu bergambar dan layar sambutan,
/// tidak di daftar, formulir, atau layar pengurus.

/// Putaran gerak yang berulang sebentar lalu beristirahat ([YbIdleMotion]).
/// Diam di tes ([mascotLoopProvider]) dan saat HP memakai "kurangi gerakan".
class YbLoop extends ConsumerStatefulWidget {
  const YbLoop({
    super.key,
    required this.duration,
    required this.builder,
    this.rest = 0,
  });

  final Duration duration;

  /// Posisi putaran (0–1) saat diam.
  final double rest;
  final Widget Function(BuildContext context, Animation<double> phase) builder;

  @override
  ConsumerState<YbLoop> createState() => _YbLoopState();
}

class _YbLoopState extends ConsumerState<YbLoop>
    with SingleTickerProviderStateMixin, YbIdleMotion {
  @override
  late final idle = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.rest,
  );

  @override
  double get idleRest => widget.rest;

  @override
  void dispose() {
    idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, idle);
}

/// Titik cetak di panel limau, membesar ke bawah seperti gradasi koran.
/// [from] adalah awalnya dari atas, bagian dari tinggi. [color] untuk panel
/// yang warnanya bukan limau.
void paintPrintDots(
  Canvas canvas,
  Size size, {
  required double from,
  Color color = YbBrand.limeDot,
}) {
  const gap = 12.0;
  const row = gap * 0.82;
  final start = size.height * from;
  // Tidak dibulatkan, supaya ukurannya tidak melompat selama panelnya berubah
  // tinggi.
  final rows = (size.height - start) / row;
  if (rows < 1) return;
  final paint = Paint()
    ..color = color
    ..strokeCap = StrokeCap.round;
  for (var r = 0; r <= rows; r++) {
    final radius = r / rows * gap * 0.42;
    if (radius <= 0.6) continue;
    // Satu baris sekali jalan. Satu per satu, satu kartu butuh 150 sampai 300
    // lingkaran, dan HP lama kewalahan.
    canvas.drawPoints(PointMode.points, [
      for (var x = r.isOdd ? gap / 2 - 4 : -4.0; x < size.width + gap; x += gap)
        Offset(x, start + r * row),
    ], paint..strokeWidth = radius * 2);
  }
}

/// Titik cetak di sudut kanan atas kartu limau, mengecil menjauhi sudutnya.
class YbCornerDots extends CustomPainter {
  const YbCornerDots();

  static const _reach = 104.0;

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 12.0;
    const row = gap * 0.82;
    final corner = Offset(size.width, 0);
    // Satu bentuk untuk semua titik, jadi digambar sekali jalan.
    final dots = Path();
    for (var r = 0; r * row < _reach; r++) {
      for (var x = r.isOdd ? 2.0 : 4 - gap / 2; x < _reach; x += gap) {
        final dot = corner + Offset(-x, r * row + 4);
        final radius = (1 - (dot - corner).distance / _reach) * gap * 0.44;
        if (radius > 0.7) {
          dots.addOval(Rect.fromCircle(center: dot, radius: radius));
        }
      }
    }
    canvas.drawPath(dots, Paint()..color = YbBrand.limeDot);
  }

  @override
  bool shouldRepaint(YbCornerDots old) => false;
}

/// Panel dua warna dengan sekat putih miring: limau bertitik cetak di kiri,
/// biru malam di kanan.
class YbPanelPainter extends CustomPainter {
  const YbPanelPainter({
    this.split = 0.55,
    this.slant = 0.05,
    this.band = 0,
    this.gutter = 5,
    this.bandColor,
    this.dotsFrom = 0.45,
  });

  /// Letak sekat di tengah tinggi panel, bagian dari lebar.
  final double split;

  /// Kemiringan sekat: selisih atas dan bawah, bagian dari lebar.
  final double slant;

  /// Tinggi pita polos di atas panel (Selamat datang), bagian dari tinggi.
  final double band;
  final double gutter;
  final Color? bandColor;

  /// Awal titik cetak dari atas, bagian dari tinggi. Diturunkan kalau teksnya
  /// sampai ke bawah panel.
  final double dotsFrom;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = YbColors.night);

    // Pita atas miring naik ke kanan.
    final yl = band * h;
    final yr = band == 0 ? 0.0 : yl - w * 0.068;
    double bandAt(double x) => yl + (yr - yl) * x / w;
    final top = Offset((split + slant / 2) * w, 0);
    final cut = Offset(top.dx, bandAt(top.dx));
    final foot = Offset((split - slant / 2) * w, h);

    final lime = Path()
      ..moveTo(0, yl)
      ..lineTo(cut.dx, cut.dy)
      ..lineTo(foot.dx, foot.dy)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(lime, Paint()..color = YbPalette.light.accent);
    canvas.save();
    canvas.clipPath(lime);
    paintPrintDots(canvas, Size(math.max(cut.dx, foot.dx), h), from: dotsFrom);
    canvas.restore();

    final line = Paint()
      ..color = YbColors.onNight
      ..strokeWidth = gutter;
    canvas.drawLine(cut, foot + (foot - cut) / h * 6, line);
    if (band > 0) {
      canvas.drawLine(
        Offset(-4, bandAt(-4)),
        Offset(w + 4, bandAt(w + 4)),
        line,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(YbPanelPainter old) =>
      old.split != split ||
      old.slant != slant ||
      old.band != band ||
      old.dotsFrom != dotsFrom;
}

/// Kok yang bergetar pelan dengan garis angin di sekelilingnya. Memenuhi
/// kotaknya; kok selalu utuh di dalam.
class YbFlyingShuttle extends StatelessWidget {
  const YbFlyingShuttle({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: YbLoop(
      duration: const Duration(milliseconds: 3200),
      rest: 0.3,
      builder: (_, phase) => RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _FlyingPainter(phase)),
      ),
    ),
  );
}

class _FlyingPainter extends CustomPainter {
  _FlyingPainter(this.phase) : super(repaint: phase);

  final Animation<double> phase;

  // Jarak ke samping, awal, panjang jalur, fase, putaran, tebal.
  static const _wind = [
    (-92.0, -78.0, 205.0, 0.0, 1, 4.0),
    (-90.0, -60.0, 205.0, 0.5, 1, 4.0),
    (-68.0, -90.0, 185.0, 0.3, 2, 3.0),
    (66.0, -88.0, 215.0, 0.25, 1, 4.0),
    (68.0, -70.0, 205.0, 0.75, 1, 4.0),
    (88.0, -50.0, 190.0, 0.05, 2, 3.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = phase.value;
    final w = math.min(size.width * 0.94, size.height * 0.78);
    final center = size.center(Offset.zero);
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(w / 166);
    canvas.rotate(-32 * math.pi / 180);
    for (final (side, from, length, shift, turns, thick) in _wind) {
      final z = (t * turns + shift) % 1;
      final a = from + length * math.max(0, z * 1.35 - 0.35);
      final b = from + length * math.min(1, z * 1.35);
      if (b - a < 3) continue;
      canvas.drawLine(
        Offset(a, side),
        Offset(b, side),
        Paint()
          ..color = YbBrand.featherBlueLightOnDark.withValues(
            alpha: 0.5 * math.pow(math.sin(math.pi * z), 0.7).toDouble(),
          )
          ..strokeWidth = thick
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();

    final drift = 2.2 * math.sin(2 * math.pi * t);
    canvas.translate(
      center.dx - w / 2 - drift * 0.85,
      center.dy - w * 0.425 + drift * 0.55,
    );
    paintShuttle(canvas, w, flutter: t);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FlyingPainter old) => old.phase != phase;
}

/// Adegan sambutan: maskot melompat di panel limau, kok melaju di panel biru
/// malam. Satu maskot dan satu kok, keduanya utuh di panel masing-masing.
class YbSmashScene extends StatelessWidget {
  const YbSmashScene({super.key, this.band = 0});

  /// Lihat [YbPanelPainter.band].
  final double band;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final h = box.maxHeight;
        const split = 0.51;
        const slant = 0.08;
        final top = band * h;
        final left = (split - slant / 2) * w;
        final mascot = math.min((h - top) * 0.88, left * 0.98 / mascotAspect);
        return CustomPaint(
          painter: YbPanelPainter(split: split, slant: slant, band: band),
          child: Stack(
            children: [
              Positioned(
                left: (left - mascot * mascotAspect) / 2 + w * 0.01,
                top: top + (h - top - mascot) * (band > 0 ? 0.3 : 0.5),
                child: Mascot(
                  pose: MascotPose.ajak,
                  height: mascot,
                  enter: false,
                  float: true,
                  outline: true,
                ),
              ),
              Positioned(
                left: (split + slant / 2) * w + 4,
                right: 4,
                top: top,
                bottom: band > 0 ? h * 0.06 : 0,
                child: const YbFlyingShuttle(),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Kartu komik: isi bertepi tegas dengan bayangan padat, sama seperti tiket.
class YbComicCard extends StatelessWidget {
  const YbComicCard({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Container(
    decoration: YbDepth.pop(YbColors.night),
    // Tepi 1,5 digambar di dalam kotak, jadi isinya dipotong sedikit lebih
    // kecil supaya tidak menutupinya.
    padding: const EdgeInsets.all(1.5),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(YbRadius.lg - 1.5),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? child
          : Stack(
              // Kartu yang disamakan tingginya dengan kartu lain ikut penuh.
              fit: StackFit.passthrough,
              children: [
                child,
                Positioned.fill(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(onTap: onTap),
                  ),
                ),
              ],
            ),
    ),
  );
}

/// Cap "LUNAS" seperti stempel di kuitansi. Muncul dengan sekali hentakan.
class YbStamp extends StatelessWidget {
  const YbStamp(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final color = YbColors.success;
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 1.4, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        builder: (_, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: Transform.rotate(
          angle: -0.1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(YbRadius.sm),
              border: Border.all(color: color, width: 2.5),
            ),
            child: Text(
              text.toUpperCase(),
              style: YbText.display(
                size: 16,
                color: color,
              ).copyWith(letterSpacing: 0.6),
            ),
          ),
        ),
      ),
    );
  }
}
