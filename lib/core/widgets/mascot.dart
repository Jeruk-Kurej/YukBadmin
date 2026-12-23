import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Pose maskot. Gambarnya dibuat oleh `tool/cut_mascot.py`.
enum MascotPose {
  /// Menunjuk ke kanan atas.
  tunjuk('tunjuk'),

  /// Menunjuk ke kanan bawah.
  tunjukBawah('tunjuk_bawah'),

  /// Telapak terbuka, menjelaskan.
  jelasin('jelasin'),

  /// Melompat mengajak.
  ajak('ajak'),

  /// Melambaikan tangan.
  sapa('sapa');

  const MascotPose(this._file);

  final String _file;

  String get asset => 'assets/mascot/$_file.webp';
}

/// Lebar dibanding tinggi gambar pose.
const mascotAspect = 528 / 660;

/// Gerak diam (bernapas) hanya menyala di app sungguhan (`main.dart`), supaya
/// tes bisa menunggu layar tenang.
final mascotLoopProvider = Provider<bool>((ref) => false);

/// Maskot pemandu: muncul dari bawah, mendorong tangannya dua kali ke arah
/// yang ditunjuk, lalu bernapas pelan. Bila animasi dikurangi, langsung diam.
class Mascot extends ConsumerStatefulWidget {
  const Mascot({
    super.key,
    required this.pose,
    required this.height,
    this.flip = false,
    this.active = true,
    this.playKey,
    this.enter = true,
    this.float = false,
    this.outline = false,
  });

  final MascotPose pose;
  final double height;

  /// Dicerminkan supaya menunjuk ke kiri.
  final bool flip;

  /// Sedang dilihat. Gerak muncul diulang tiap kali menjadi aktif lagi.
  final bool active;

  /// Bila berubah, dorongan tangan diulang.
  final Object? playKey;

  /// Gerak muncul dari bawah. Dimatikan kalau maskot bagian dari gambar yang
  /// sudah ada sejak layar dibuka.
  final bool enter;

  /// Melayang naik turun pelan, untuk maskot yang tidak berpijak.
  final bool float;

  /// Tepi putih seperti stiker, untuk latar limau atau biru malam.
  final bool outline;

  @override
  ConsumerState<Mascot> createState() => _MascotState();
}

class _MascotState extends ConsumerState<Mascot> with TickerProviderStateMixin {
  /// Bagian awal [_enter] untuk naik; sisanya untuk dorongan tangan.
  static const _riseEnd = 0.4;

  late final _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late final _idle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  var _started = false;

  bool get _reduce => MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduce || !widget.enter) {
      _enter.value = 1;
    } else if (!_started) {
      widget.active ? _enter.forward(from: 0) : _enter.value = 1;
    }
    _started = true;
    _syncIdle();
  }

  @override
  void didUpdateWidget(Mascot old) {
    super.didUpdateWidget(old);
    if (!_reduce && widget.enter && widget.active) {
      if (!old.active) {
        _enter.forward(from: 0);
      } else if (old.playKey != widget.playKey) {
        _enter.forward(from: _riseEnd);
      }
    }
    _syncIdle();
  }

  void _syncIdle() {
    final run = !_reduce && widget.active && ref.read(mascotLoopProvider);
    if (!run) {
      _idle
        ..stop()
        ..value = 0;
    } else if (!_idle.isAnimating) {
      _idle.repeat();
    }
  }

  @override
  void dispose() {
    _enter.dispose();
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.height;
    final side = widget.flip ? -1.0 : 1.0;
    final up = widget.pose == MascotPose.tunjukBawah ? 1.0 : -1.0;
    final image = AnimatedSwitcher(
      duration: _reduce ? Duration.zero : const Duration(milliseconds: 220),
      child: Transform.flip(
        key: ValueKey((widget.pose, widget.flip)),
        flipX: widget.flip,
        child: MascotFigure(
          pose: widget.pose,
          height: height,
          outline: widget.outline,
          phase: _idle,
        ),
      ),
    );
    return AnimatedBuilder(
      animation: Listenable.merge([_enter, _idle]),
      child: image,
      builder: (context, child) {
        final t = _enter.value;
        final rise = const Interval(
          0,
          _riseEnd,
          curve: Curves.easeOutBack,
        ).transform(t);
        // Dua dorongan yang makin kecil.
        final u = const Interval(_riseEnd, 1).transform(t);
        final nudge = math.sin(u * 2 * math.pi).abs() * (1 - u * 0.5);
        final breath = math.sin(_idle.value * 2 * math.pi);
        final lift = widget.float ? height * 0.019 : 2;
        final wave = widget.pose == MascotPose.sapa;
        final push = wave ? Offset.zero : Offset(side, up) * (height * 0.04);
        return Opacity(
          opacity: (t / 0.2).clamp(0, 1),
          child: Transform.translate(
            offset:
                push * nudge +
                Offset(0, (1 - rise) * height * 0.4 - breath * lift),
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.identity()
                ..rotateZ(wave ? math.sin(u * 4 * math.pi) * (1 - u) * 0.08 : 0)
                ..scaleByDouble(1, widget.float ? 1 : 1 + breath * 0.01, 1, 1),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Bagian badan yang bergerak sendiri: potongan gambar (dalam piksel 528×660)
/// yang berayun di sekitar satu titik sendi.
class _Limb {
  const _Limb(this.shape, this.pivot, this.degrees, this.beats);

  final List<(double, double)> shape;
  final Offset pivot;

  /// Ayunan paling jauh ke tiap arah.
  final double degrees;

  /// Berapa kali berayun dalam satu putaran gerak.
  final int beats;
}

/// Potongan tangan per pose. Pose yang tidak ada di sini digambar utuh.
const _limbs = {
  MascotPose.ajak: [
    // Tangan yang melambai.
    _Limb(
      [
        (410, 90), (528, 90), (528, 240), (420, 240), (380, 256), //
        (374, 258), (374, 248), (371, 237), (366, 224), (357, 213),
        (362, 206), (410, 165),
      ],
      Offset(367, 234),
      5,
      2,
    ),
    // Tangan yang memegang raket.
    _Limb(
      [
        (184.5, 283), (222, 322), (222, 332), (203, 345), (190, 360), //
        (178, 400), (138, 440), (138, 600), (0, 600), (0, 283),
      ],
      Offset(203, 305),
      4.5,
      1,
    ),
  ],
  MascotPose.sapa: [
    _Limb(
      [
        (354, 250), (361.3, 246), (368.7, 243.3), (374.7, 223.3), //
        (374, 193.3), (374, 167.3), (398, 160), (418, 138.3), (528, 138.3),
        (528, 310), (370, 310), (366, 296), (354, 294),
      ],
      Offset(357, 272),
      8,
      2,
    ),
  ],
};

/// Badan pose [MascotPose.ajak] tanpa kedua tangan. Sendinya sengaja
/// bertumpuk sedikit dengan potongan tangan supaya tidak ada celah.
const _ajakBody = [
  (0.0, 0.0), (420.0, 0.0), (420.0, 150.0), (374.0, 195.0), //
  (367.0, 207.0), (363.0, 213.0), (370.0, 222.0), (376.0, 235.0),
  (379.5, 247.0), (380.0, 254.0), (380.0, 272.0), (420.0, 300.0),
  (528.0, 300.0), (528.0, 660.0), (138.0, 660.0), (138.0, 440.0),
  (178.0, 400.0), (190.0, 360.0), (203.0, 345.0), (222.0, 332.0),
  (221.0, 327.0), (181.0, 285.5), (170.0, 280.0), (0.0, 280.0),
];

Path _polygon(List<(double, double)> points) =>
    Path()..addPolygon([for (final (x, y) in points) Offset(x, y)], true);

/// Gambar maskot pada satu saat di putaran geraknya. Tangan berayun kecil
/// mengikuti [phase] (0–1); pada 0 gambarnya persis seperti aslinya.
class MascotFigure extends StatefulWidget {
  const MascotFigure({
    super.key,
    required this.pose,
    required this.height,
    required this.phase,
    this.outline = false,
  });

  final MascotPose pose;
  final double height;
  final Animation<double> phase;
  final bool outline;

  @override
  State<MascotFigure> createState() => _MascotFigureState();
}

class _MascotFigureState extends State<MascotFigure> {
  ImageStream? _stream;
  ui.Image? _image;
  late final _listener = ImageStreamListener(
    (info, _) => setState(() {
      _image?.dispose();
      _image = info.image.clone();
      info.dispose();
    }),
    // Gambar gagal dibaca: tempatnya tetap ada, tanpa maskot.
    onError: (_, _) {},
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(MascotFigure old) {
    super.didUpdateWidget(old);
    if (old.pose != widget.pose) _load();
  }

  void _load() {
    final next = AssetImage(widget.pose.asset)
        .resolve(createLocalImageConfiguration(context));
    if (next.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = next..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size(widget.height * mascotAspect, widget.height),
        painter: _FigurePainter(
          image: _image,
          pose: widget.pose,
          phase: widget.phase,
          outline: widget.outline,
        ),
      ),
    ),
  );
}

class _FigurePainter extends CustomPainter {
  _FigurePainter({
    required this.image,
    required this.pose,
    required this.phase,
    required this.outline,
  }) : super(repaint: phase);

  final ui.Image? image;
  final MascotPose pose;
  final Animation<double> phase;
  final bool outline;

  static const _full = Rect.fromLTWH(0, 0, 528, 660);
  static final _ink = Paint()..filterQuality = FilterQuality.medium;
  static final _white = Paint()
    ..filterQuality = FilterQuality.low
    ..colorFilter = const ColorFilter.mode(Colors.white, BlendMode.srcIn);

  @override
  void paint(Canvas canvas, Size size) {
    final image = this.image;
    if (image == null) return;
    final source = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    canvas.scale(size.width / _full.width, size.height / _full.height);
    final limbs = _limbs[pose] ?? const <_Limb>[];
    var body = Path()..addRect(_full);
    if (pose == MascotPose.ajak) {
      body = _polygon(_ajakBody);
    } else {
      for (final l in limbs) {
        body = Path.combine(PathOperation.difference, body, _polygon(l.shape));
      }
    }

    void part(Path clip, Paint paint, Offset shift) {
      canvas.save();
      canvas.translate(shift.dx, shift.dy);
      canvas.clipPath(clip);
      canvas.drawImageRect(image, source, _full, paint);
      canvas.restore();
    }

    void whole(Paint paint, Offset shift) {
      // Tangan di belakang badan.
      for (final l in limbs) {
        final angle = l.degrees * math.sin(2 * math.pi * l.beats * phase.value);
        canvas.save();
        canvas.translate(l.pivot.dx, l.pivot.dy);
        canvas.rotate(angle * math.pi / 180);
        canvas.translate(-l.pivot.dx, -l.pivot.dy);
        part(_polygon(l.shape), paint, shift);
        canvas.restore();
      }
      part(body, paint, shift);
    }

    if (outline) {
      const r = 8.0;
      for (var i = 0; i < 12; i++) {
        whole(_white, Offset.fromDirection(i * math.pi / 6, r));
      }
    }
    whole(_ink, Offset.zero);
  }

  @override
  bool shouldRepaint(_FigurePainter old) =>
      old.image != image ||
      old.pose != pose ||
      old.outline != outline ||
      old.phase != phase;
}
