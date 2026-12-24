import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Boleh tidaknya gerak yang berulang sendiri: napas maskot, kok yang
/// bergetar, dan karusel yang maju sendiri. Dinyalakan `main`; mati di tes
/// supaya layar bisa ditunggu sampai tenang.
final mascotLoopProvider = Provider<bool>((ref) => false);

/// Sedikitnya [part] bagian dari kotak [context] terlihat di layar.
bool ybOnScreen(BuildContext context, {double part = 0.25}) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize || box.size.isEmpty) {
    return false;
  }
  final rect = MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
  final view = View.of(context);
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  final seen = rect.intersect(screen);
  return seen.width > 0 &&
      seen.height > 0 &&
      seen.width * seen.height >= rect.width * rect.height * part;
}

/// Gerak berulang yang tahu kapan harus istirahat.
///
/// Di Android, satu gambar kecil yang bergerak membuat seluruh layar digambar
/// ulang di tiap bingkai. Karena itu geraknya hanya jalan selama kotaknya
/// terlihat dan halamannya tidak sedang digulir, lalu berhenti sendiri setelah
/// [span]. Digulir lagi, atau halamannya dibuka lagi, geraknya mulai lagi.
mixin YbIdleMotion<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  /// Lama bergerak sebelum beristirahat.
  static const span = Duration(seconds: 13);

  /// Satu putaran gerak (0–1).
  AnimationController get idle;

  /// Posisi putaran saat diam.
  double get idleRest => 0;

  /// False kalau widget ini sendiri sedang tidak boleh bergerak.
  bool get idleActive => true;

  final _scrolls = <ScrollPosition>{};
  var _waiting = false;

  bool get _allowed =>
      idleActive &&
      ref.read(mascotLoopProvider) &&
      !MediaQuery.disableAnimationsOf(context) &&
      TickerMode.valuesOf(context).enabled;

  bool get _scrolling => _scrolls.any((p) => p.isScrollingNotifier.value);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _forgetScrolls();
    for (final axis in Axis.values) {
      final position = Scrollable.maybeOf(context, axis: axis)?.position;
      if (position != null) _scrolls.add(position);
    }
    for (final p in _scrolls) {
      p.isScrollingNotifier.addListener(syncIdle);
    }
    syncIdle();
  }

  @override
  void dispose() {
    _forgetScrolls();
    super.dispose();
  }

  void _forgetScrolls() {
    for (final p in _scrolls) {
      p.isScrollingNotifier.removeListener(syncIdle);
    }
    _scrolls.clear();
  }

  /// Menyalakan atau menghentikan gerak sesuai keadaan sekarang.
  void syncIdle() {
    if (_waiting) return;
    _waiting = true;
    // Menunggu halaman selesai disusun: letaknya baru diketahui di sana, dan
    // kabar "sedang digulir" bisa datang di tengah penyusunan.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _waiting = false;
        if (mounted) _apply();
      })
      ..scheduleFrame();
  }

  void _apply() {
    if (!_allowed) {
      idle.stop();
      if (idle.value != idleRest) idle.value = idleRest;
    } else if (_scrolling || !ybOnScreen(context)) {
      idle.stop();
    } else if (!idle.isAnimating) {
      _run();
    }
  }

  Future<void> _run() async {
    final lap = idle.duration!;
    try {
      await idle
          .repeat(count: (span.inMilliseconds / lap.inMilliseconds).round())
          .orCancel;
      if (!mounted || idleRest <= 0) return;
      // Melambat lalu berhenti di posisi diamnya.
      idle.value = 0;
      await idle
          .animateTo(
            idleRest,
            duration: lap * idleRest * 1.5,
            curve: Curves.easeOut,
          )
          .orCancel;
    } on TickerCanceled {
      // Dihentikan karena digulir atau keluar layar.
    }
  }
}

/// Isi yang sedang tertutup penuh oleh layar di atasnya. Isinya tetap siap,
/// tapi tidak digambar dan geraknya berhenti, jadi HP tidak bekerja untuk
/// sesuatu yang tidak terlihat.
class YbCovered extends StatelessWidget {
  const YbCovered({super.key, required this.covered, required this.child});

  final bool covered;
  final Widget child;

  @override
  Widget build(BuildContext context) => _SkipPaint(
    skip: covered,
    child: TickerMode(enabled: !covered, child: child),
  );
}

class _SkipPaint extends SingleChildRenderObjectWidget {
  const _SkipPaint({required this.skip, required super.child});

  final bool skip;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSkipPaint(skip);

  @override
  void updateRenderObject(BuildContext context, _RenderSkipPaint object) =>
      object.skip = skip;
}

class _RenderSkipPaint extends RenderProxyBox {
  _RenderSkipPaint(this._skip);

  bool _skip;
  set skip(bool value) {
    if (value == _skip) return;
    _skip = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_skip) super.paint(context, offset);
  }
}
