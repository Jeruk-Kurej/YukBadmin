import 'dart:math' as math;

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
  });

  final MascotPose pose;
  final double height;

  /// Dicerminkan supaya menunjuk ke kiri.
  final bool flip;

  /// Sedang dilihat. Gerak muncul diulang tiap kali menjadi aktif lagi.
  final bool active;

  /// Bila berubah, dorongan tangan diulang.
  final Object? playKey;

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
    duration: const Duration(milliseconds: 2400),
  );
  var _started = false;

  bool get _reduce => MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduce) {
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
    if (!_reduce && widget.active) {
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
    final width = height * mascotAspect;
    final side = widget.flip ? -1.0 : 1.0;
    final up = widget.pose == MascotPose.tunjukBawah ? 1.0 : -1.0;
    final image = AnimatedSwitcher(
      duration: _reduce ? Duration.zero : const Duration(milliseconds: 220),
      child: Transform.flip(
        key: ValueKey((widget.pose, widget.flip)),
        flipX: widget.flip,
        child: Image.asset(
          widget.pose.asset,
          width: width,
          height: height,
          filterQuality: FilterQuality.medium,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => SizedBox(width: width, height: height),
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
        final wave = widget.pose == MascotPose.sapa;
        final push = wave ? Offset.zero : Offset(side, up) * (height * 0.04);
        return Opacity(
          opacity: (t / 0.2).clamp(0, 1),
          child: Transform.translate(
            offset:
                push * nudge +
                Offset(0, (1 - rise) * height * 0.4 - breath * 2),
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.identity()
                ..rotateZ(wave ? math.sin(u * 4 * math.pi) * (1 - u) * 0.08 : 0)
                ..scaleByDouble(1, 1 + breath * 0.01, 1, 1),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
