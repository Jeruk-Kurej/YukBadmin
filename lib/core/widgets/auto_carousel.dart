import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import 'mascot.dart' show mascotLoopProvider;

/// Membangun satu kartu. [active] benar untuk kartu yang sedang di depan,
/// supaya hanya kartu itu yang isinya ikut bergerak.
typedef YbCarouselItem = Widget Function(
  BuildContext context,
  int index,
  double width,
  bool active,
);

/// Deretan kartu yang digeser dengan jari dan maju sendiri satu kartu setiap
/// beberapa detik. Semua kartu sama tinggi dan selalu berhenti rapi.
///
/// Geraknya mengalah pada pengguna: berhenti selama disentuh, selama halaman
/// digulir, saat tidak terlihat, dan saat layar lain di atasnya. Tidak pernah
/// maju sendiri kalau HP memakai "kurangi gerakan" atau pembaca layar, dan di
/// tes ([mascotLoopProvider]).
class YbAutoCarousel extends ConsumerStatefulWidget {
  const YbAutoCarousel({
    super.key,
    required this.itemCount,
    required this.itemWidth,
    required this.itemBuilder,
    this.gap = 12,
    this.bottomRoom = 0,
  });

  final int itemCount;

  /// Lebar kartu untuk lebar layar yang tersedia.
  final double Function(double viewport) itemWidth;
  final YbCarouselItem itemBuilder;
  final double gap;

  /// Ruang di bawah kartu untuk bayangan padatnya.
  final double bottomRoom;

  /// Jarak kartu ke tepi layar.
  static const inset = 16.0;

  /// Lama satu kartu diam sebelum berganti, juga sesudah jari diangkat.
  static const interval = Duration(seconds: 5);

  /// Lama gerak ke kartu berikutnya.
  static const slide = Duration(milliseconds: 560);

  /// Jarak paling dekat antara gerak dua karusel di layar yang sama.
  static const spacing = Duration(seconds: 2);

  @override
  ConsumerState<YbAutoCarousel> createState() => _YbAutoCarouselState();
}

class _YbAutoCarouselState extends ConsumerState<YbAutoCarousel> {
  /// Karusel yang baru saja bergerak; yang lain menunggu [YbAutoCarousel.spacing].
  static _YbAutoCarouselState? _turn;

  final _controller = ScrollController();
  final _stops = _Stops();
  late final AppLifecycleListener _lifecycle;

  Timer? _next;
  Timer? _turnEnd;
  int _pointers = 0;
  int _index = 0;

  /// Tadi tertahan, jadi kartunya didiamkan penuh dulu setelah terlihat lagi.
  bool _held = false;

  /// Boleh maju sendiri. Kalau tidak, deretnya biasa saja dan berujung.
  bool _auto = false;
  bool _shown = true;
  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _resumed = state == null || state == AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _resumed = state == AppLifecycleState.resumed;
        _restart();
      },
    );
    _controller.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown = TickerMode.valuesOf(context).enabled;
    _auto =
        ref.read(mascotLoopProvider) &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context);
    _restart();
  }

  @override
  void didUpdateWidget(YbAutoCarousel old) {
    super.didUpdateWidget(old);
    if (old.itemCount != widget.itemCount) {
      _index = math.min(_index, math.max(0, widget.itemCount - 1));
      _restart();
    }
  }

  @override
  void dispose() {
    _next?.cancel();
    _endTurn();
    _lifecycle.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Menghitung ulang dari awal, atau berhenti kalau memang harus diam.
  void _restart() {
    _next?.cancel();
    _next = null;
    _held = false;
    if (!_auto || !_shown || !_resumed || _pointers > 0) return;
    if (widget.itemCount < 2) return;
    _wait(YbAutoCarousel.interval);
  }

  void _wait(Duration duration) {
    _next?.cancel();
    _next = Timer(duration, _tick);
  }

  void _tick() {
    if (!mounted) return;
    if (!_canMove()) {
      _held = true;
      _wait(const Duration(seconds: 1));
      return;
    }
    if (_held) {
      _held = false;
      _wait(YbAutoCarousel.interval);
      return;
    }
    if (_turn != null && _turn != this) {
      _wait(YbAutoCarousel.spacing);
      return;
    }
    _turn = this;
    _turnEnd?.cancel();
    _turnEnd = Timer(YbAutoCarousel.spacing, _endTurn);
    _advance();
    _wait(YbAutoCarousel.interval);
  }

  void _endTurn() {
    _turnEnd?.cancel();
    if (_turn == this) _turn = null;
  }

  Future<void> _advance() async {
    _rewind();
    final step = (_controller.offset / _stops.stride).round() + 1;
    await _controller.animateTo(
      step * _stops.stride,
      duration: YbAutoCarousel.slide,
      curve: Curves.easeInOutCubic,
    );
    if (mounted) _rewind();
  }

  bool _canMove() {
    if (!_controller.hasClients || !_stops.loop) return false;
    // Halaman sedang digulir: biarkan mata mengikuti gulirannya.
    final page = Scrollable.maybeOf(context)?.position;
    if (page != null && page.isScrollingNotifier.value) return false;
    return _onTop() && _onScreen();
  }

  /// Tidak ada dialog, lembar, atau halaman lain di atas layar ini, termasuk
  /// yang dibuka di atas tab bar.
  bool _onTop() {
    BuildContext? at = context;
    while (at != null) {
      if (!(ModalRoute.of(at)?.isCurrent ?? true)) return false;
      at = at.findAncestorStateOfType<NavigatorState>()?.context;
    }
    return true;
  }

  /// Sedikitnya separuh tinggi kartu ada di layar.
  bool _onScreen() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final top = box.localToGlobal(Offset.zero).dy;
    final padding = MediaQuery.paddingOf(context);
    // Tinggi halaman, bukan tinggi layar: halaman berhenti di atas tombol HP.
    final page = Overlay.maybeOf(context)?.context.size?.height;
    final bottom = (page ?? MediaQuery.sizeOf(context).height) - padding.bottom;
    final seen =
        math.min(top + box.size.height, bottom) - math.max(top, padding.top);
    return seen >= box.size.height / 2;
  }

  /// Setelah kartu terakhir datang salinan kartu pertama. Begitu berhenti di
  /// sana, posisinya dipindah ke kartu pertama yang asli. Gambarnya sama, jadi
  /// pergantiannya tidak terlihat.
  void _rewind() {
    if (!_stops.loop || !_controller.hasClients) return;
    final lap = widget.itemCount * _stops.stride;
    if (_pointers == 0 &&
        !_controller.position.isScrollingNotifier.value &&
        _controller.offset >= lap - 0.5) {
      _controller.jumpTo(math.max(0, _controller.offset - lap));
    }
  }

  void _onScroll() {
    final p = _controller.position;
    if (!p.hasContentDimensions || _stops.stride <= 0) return;
    var index = (p.pixels / _stops.stride).round();
    if (_stops.loop) {
      index %= widget.itemCount;
    } else if (p.pixels >= p.maxScrollExtent - 0.5) {
      index = widget.itemCount - 1;
    }
    index = index.clamp(0, widget.itemCount - 1);
    if (index == _index) return;
    // Lebar layar yang berubah bisa menggeser posisi saat tata letak; setState
    // baru boleh setelahnya.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _index = index);
      });
    } else {
      setState(() => _index = index);
    }
  }

  void _onDown(PointerDownEvent _) {
    _pointers++;
    _next?.cancel();
  }

  void _onUp(PointerEvent _) {
    _pointers = math.max(0, _pointers - 1);
    if (_pointers > 0) return;
    scheduleMicrotask(() {
      if (mounted) _rewind();
    });
    _restart();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.itemCount;
    return LayoutBuilder(
      builder: (context, box) {
        const inset = YbAutoCarousel.inset;
        final width = widget.itemWidth(box.maxWidth);
        final stride = width + widget.gap;
        final fits =
            inset * 2 + count * stride - widget.gap <= box.maxWidth + 0.5;
        final loop = _auto && !fits && count > 1;
        _stops
          ..stride = stride
          ..loop = loop;
        // Salinan secukupnya supaya kartu pertama bisa rata kiri lagi.
        final copies = loop ? (box.maxWidth / stride).ceil() : 0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Listener(
              onPointerDown: _onDown,
              onPointerUp: _onUp,
              onPointerCancel: _onUp,
              child: NotificationListener<ScrollEndNotification>(
                onNotification: (_) {
                  scheduleMicrotask(() {
                    if (mounted) _rewind();
                  });
                  return false;
                },
                child: SingleChildScrollView(
                  controller: _controller,
                  scrollDirection: Axis.horizontal,
                  physics: _SnapPhysics(_stops),
                  padding: EdgeInsets.fromLTRB(
                    inset,
                    0,
                    inset,
                    widget.bottomRoom,
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < count + copies; i++) ...[
                          if (i > 0) SizedBox(width: widget.gap),
                          // Lapisan sendiri per kartu: saat bergeser, HP cukup
                          // memindahkannya tanpa menggambar ulang.
                          RepaintBoundary(
                            child: SizedBox(
                              width: width,
                              child: _copy(
                                i >= count,
                                widget.itemBuilder(
                                  context,
                                  i % count,
                                  width,
                                  i % count == _index,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (count > 1 && !fits) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: inset + 2),
                child: _Marks(count: count, index: _index),
              ),
            ],
          ],
        );
      },
    );
  }

  /// Salinan tidak dibaca dua kali dan tidak bisa dipilih dengan papan ketik.
  Widget _copy(bool copy, Widget child) =>
      copy ? ExcludeSemantics(child: ExcludeFocus(child: child)) : child;
}

/// Letak berhenti tiap kartu. Dibaca saat jari diangkat, jadi selalu memakai
/// ukuran layar terakhir.
class _Stops {
  double stride = 0;
  bool loop = false;
}

/// Setelah digeser, berhenti di tepi kartu terdekat searah gerak jari.
class _SnapPhysics extends ScrollPhysics {
  const _SnapPhysics(this.stops, {super.parent});

  final _Stops stops;

  @override
  _SnapPhysics applyTo(ScrollPhysics? ancestor) =>
      _SnapPhysics(stops, parent: buildParent(ancestor));

  double _target(ScrollMetrics at, double velocity, double tolerance) {
    final stride = stops.stride;
    final page = at.pixels / stride;
    final double stop;
    if (velocity.abs() < tolerance) {
      stop = page.roundToDouble();
    } else {
      // Geseran kencang boleh melewati beberapa kartu, paling sedikit satu.
      final reach = (page + velocity * 0.12 / stride).roundToDouble();
      stop = velocity > 0
          ? math.max(reach, page.ceilToDouble())
          : math.min(reach, page.floorToDouble());
    }
    return (stop * stride).clamp(at.minScrollExtent, at.maxScrollExtent);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    // Di luar ujung, ikuti pantulan bawaan HP.
    if (stops.stride <= 0 ||
        (velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final tolerance = toleranceFor(position);
    final target = _target(position, velocity, tolerance.velocity);
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }
}

/// Penanda posisi: potongan kecil semiring sekat kartu, limau bertepi untuk
/// kartu yang sedang di depan. Hiasan saja, jadi tidak dibaca pembaca layar.
class _Marks extends StatelessWidget {
  const _Marks({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 240);
    return ExcludeSemantics(
      child: SizedBox(
        height: 10,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Transform(
                alignment: Alignment.center,
                transform: Matrix4.skewX(-0.32),
                child: AnimatedContainer(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  width: i == index ? 24 : 8,
                  height: i == index ? 10 : 6,
                  decoration: BoxDecoration(
                    color: i == index ? YbColors.accent : YbColors.control,
                    border: Border.all(
                      color: i == index ? YbDepth.popEdge : YbColors.control,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
