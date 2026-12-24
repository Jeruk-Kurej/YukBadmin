import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/widgets/idle_motion.dart' show YbCovered;
import '../core/widgets/yb_brand.dart' show YbLogoMark;
import 'splash/player_painter.dart';
import 'splash/player_pose.dart';
import 'splash/player_sprites.dart';
import 'splash/reveal_effect.dart';
import 'platform.dart';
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

/// Bila gambar karakter belum siap sampai selama ini, pembuka dilewati dan
/// app langsung dibuka.
const _loadTimeout = Duration(milliseconds: 1500);

/// Memberi tahu halaman di bawah pembuka kapan ia mulai terlihat, supaya gerak
/// masuknya tidak habis selagi masih tertutup.
class SplashGate extends InheritedWidget {
  const SplashGate({super.key, required this.open, required super.child});

  final bool open;

  /// True kalau tidak ada pembuka, atau pembukanya sudah setengah terbuka.
  static bool openOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SplashGate>()?.open ?? true;

  @override
  bool updateShouldNotify(SplashGate old) => old.open != open;
}

/// Pembuka "smash": kok di tengah (sama dengan layar bawaan HP), pemain
/// berikat kepala biru melompat masuk dan men-smash kok. Kok melesat lurus
/// menembus tepi kanan bawah, kaca retak dari titik keluarnya, lalu kepingan
/// terseret searah kok dan membuka app. Kalau pengguna mengurangi animasi di
/// pengaturan HP, pembuka hanya memudar.
class SmashSplash extends StatefulWidget {
  const SmashSplash({
    super.key,
    required this.child,
    this.loadSprites = _ready,
  });

  /// Isi app yang dibuka di akhir animasi.
  final Widget child;

  /// Cara membaca gambar karakter; tes memberi gambar yang sudah siap.
  final Future<PlayerSprites> Function() loadSprites;

  /// Gambar karakter sudah dibaca dan layar pertama sudah benar-benar tampil.
  /// Di HP lama layar pertama butuh waktu; kalau adegannya mulai sebelum itu,
  /// bagian awalnya terlewat dan terlihat meloncat.
  static Future<PlayerSprites> _ready() async {
    final sprites = await PlayerSprites.load();
    await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
    return sprites;
  }

  @override
  State<SmashSplash> createState() => _SmashSplashState();
}

class _SmashSplashState extends State<SmashSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: splashDuration,
  );
  final _glass = ShatteredScene();
  PlayerSprites? _sprites;
  Timer? _timeout;
  var _done = false;
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      // Tanpa adegan smash: langsung memudar ke app.
      _c.duration = const Duration(milliseconds: 350);
      _play();
      return;
    }
    _timeout = Timer(_loadTimeout, _skip);
    widget.loadSprites().then((sprites) {
      if (!mounted || _done) {
        sprites.dispose();
        return;
      }
      _timeout?.cancel();
      setState(() => _sprites = sprites);
      _play();
    }, onError: (Object _) => _skip());
  }

  void _play() {
    _c.forward().whenComplete(_finish);
  }

  void _skip() {
    if (!_c.isAnimating) _finish();
  }

  /// Membuka app dan melepas semua gambar pembuka dari memori.
  void _finish() {
    if (!mounted || _done) return;
    setState(() => _done = true);
    _glass.dispose();
    _sprites?.dispose();
    _sprites = null;
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _c.dispose();
    _sprites?.dispose();
    _glass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    // Susunannya tetap sama setelah pembuka selesai. Kalau app dipindah ke
    // tempat lain, semua isinya dibangun ulang tepat saat mulai terlihat.
    return Stack(
      fit: StackFit.expand,
      children: [
        // App sedikit membesar lalu "mendarat" saat terbuka.
        AnimatedBuilder(
          animation: _c,
          builder: (context, child) {
            final p = reduced || _done ? 1.0 : revealProgress(_c.value);
            return Transform.scale(
              scale: 1.04 - 0.04 * Curves.easeOutCubic.transform(p),
              // Selama adegan smash, app di bawahnya tidak digambar. Dibuka
              // sejak kaca mulai retak, supaya sudah siap saat pecah.
              child: YbCovered(
                covered:
                    !reduced && !_done && _c.value > 0 && _c.value < crackStart,
                child: SplashGate(open: p > 0.6, child: child!),
              ),
            );
          },
          child: RepaintBoundary(child: widget.child),
        ),
        // Selama animasi, ketukan tidak sampai ke app, dan ikon status bar
        // putih di atas latar biru malam.
        if (!_done)
          Positioned.fill(
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: ybOverlay(lightStatus: true, lightNav: true),
              child: AbsorbPointer(
                child: Semantics(
                  label: 'YukBadmin',
                  child: reduced
                      ? AnimatedBuilder(
                          animation: _c,
                          builder: (context, _) => Opacity(
                            opacity: 1 - _c.value,
                            child: const _StillLogo(),
                          ),
                        )
                      : AnimatedBuilder(
                          animation: _c,
                          builder: (context, _) => _Scene(
                            t: _c.value,
                            size: MediaQuery.sizeOf(context),
                            sprites: _sprites,
                            glass: _glass,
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

/// Posisi 0..1 di dalam rentang [a, b].
double _interval(double t, double a, double b) =>
    ((t - a) / (b - a)).clamp(0.0, 1.0);

/// Seluruh adegan pada saat [t]: latar, bidang terang, pemain, sapuan, kok.
class _Scene extends StatelessWidget {
  const _Scene({
    required this.t,
    required this.size,
    required this.sprites,
    required this.glass,
  });

  final double t;
  final Size size;
  final PlayerSprites? sprites;
  final ShatteredScene glass;

  @override
  Widget build(BuildContext context) {
    final contact = impactContact(size);
    final pos = shuttlePosition(t, size, contact);
    final center = size.center(Offset.zero);
    return Stack(
      fit: StackFit.expand,
      children: [
        // Latar dan pemain; setelah kok menghantam, pecah jadi kepingan kaca.
        CustomPaint(
          painter: _GlassPainter(
            t: t,
            sprites: sprites,
            glass: glass,
            pixelRatio: MediaQuery.devicePixelRatioOf(context),
          ),
        ),
        CustomPaint(
          painter: _EffectPainter(t: t, contact: contact),
        ),
        // Kok di atas semuanya; berhenti digambar setelah keluar layar.
        if (t < crackStart)
          Transform.translate(
            offset: pos - center,
            child: Center(
              child: Transform.rotate(
                angle: shuttleRotation(t, size, contact),
                child: Transform.scale(
                  scale: shuttleScale(t),
                  child: const SizedBox.square(
                    dimension: _logoBox,
                    child: Center(
                      child: YbLogoMark(width: _logoBox, onDark: true),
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

/// Latar biru malam dan pemain, dipecah jadi kepingan kaca sesudah hantaman.
class _GlassPainter extends CustomPainter {
  const _GlassPainter({
    required this.t,
    required this.sprites,
    required this.glass,
    required this.pixelRatio,
  });

  final double t;
  final PlayerSprites? sprites;
  final ShatteredScene glass;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    glass.paint(
      canvas,
      size,
      t,
      (c, s) {
        c.drawRect(Offset.zero & s, Paint()..color = YbColors.night);
        final sp = sprites;
        if (sp != null) {
          PlayerPainter(
            sprites: sp,
            pose: poseAt(t),
            shadowColor: Colors.white.withValues(alpha: 0.12),
          ).paint(c, s);
        }
      },
      white: Colors.white,
      pixelRatio: pixelRatio,
    );
  }

  @override
  bool shouldRepaint(_GlassPainter old) => old.t != t || old.sprites != sprites;
}

/// Kilatan saat kok dipukul, ekor kok yang melesat, dan garis cahaya sapuan.
class _EffectPainter extends CustomPainter {
  const _EffectPainter({required this.t, required this.contact});

  final double t;
  final Offset contact;

  @override
  void paint(Canvas canvas, Size size) {
    final lime = YbColors.accent;
    const white = Colors.white;
    final unit = PlayerPlacement(size).scale * 2.4;

    paintImpactBurst(
      canvas,
      contact,
      _interval(t, impactT, impactT + 0.07),
      lime: lime,
      white: white,
      unit: unit.clamp(0.6, 1.4),
    );

    // Jejak kok: garis putih tipis yang meruncing dan memudar ke belakang;
    // makin cepat kok bergerak, makin jelas jejaknya.
    if (t > 0.08 && t < crackStart + 0.01) {
      const steps = 18;
      var prev = shuttlePosition(t, size, contact);
      for (var i = 1; i <= steps; i++) {
        final u = i / steps;
        final p = shuttlePosition(math.max(0.0, t - u * 0.05), size, contact);
        final speed = ((prev - p).distance / 7).clamp(0.0, 1.0);
        canvas.drawLine(
          prev,
          p,
          Paint()
            ..color = white.withValues(alpha: 0.75 * (1 - u) * speed)
            ..strokeWidth = (5 * (1 - u) + 0.8) * unit.clamp(0.7, 1.2)
            ..strokeCap = StrokeCap.round,
        );
        prev = p;
      }
    }

    paintCracks(canvas, size, t, white: white, lime: lime);
  }

  @override
  bool shouldRepaint(_EffectPainter old) =>
      old.t != t || old.contact != contact;
}

/// Pembuka diam untuk pengguna yang mengurangi animasi.
class _StillLogo extends StatelessWidget {
  const _StillLogo();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: YbColors.night,
    child: const Center(
      child: SizedBox.square(
        dimension: _logoBox,
        child: Center(child: YbLogoMark(width: _logoBox, onDark: true)),
      ),
    ),
  );
}
