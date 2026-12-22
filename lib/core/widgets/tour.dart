import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme.dart';
import 'mascot.dart';
import 'motion.dart';

/// Satu langkah tur: bagian layar yang disorot dan penjelasan singkatnya.
class TourStep {
  const TourStep({
    required this.targets,
    required this.title,
    required this.body,
    this.location,
    this.extraLabel,
    this.onExtra,
  });

  /// Bagian yang disorot. Yang pertama ada di layar yang dipakai, sisanya
  /// cadangan (misalnya tombol "Buat sesi" kalau belum ada sesi).
  final List<GlobalKey> targets;
  final String title;
  final String body;

  /// Rute yang dibuka sebelum langkah ini, misalnya tab lain.
  final String? location;

  /// Tombol tambahan di langkah ini, misalnya "Daftarkan PB".
  final String? extraLabel;
  final VoidCallback? onExtra;
}

/// Menjalankan tur di atas layar yang sedang tampil. Tur berpindah tab lewat
/// [go] dan memanggil [onClose] saat selesai, dilewati, atau tombol tambahan
/// dipilih.
void startTour(
  BuildContext context, {
  required List<TourStep> steps,
  required void Function(String location) go,
  required VoidCallback onClose,
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _TourOverlay(
      steps: steps,
      go: go,
      onClose: () {
        entry.remove();
        onClose();
      },
    ),
  );
  overlay.insert(entry);
  // Supaya maskot tidak muncul terlambat di langkah pertama.
  for (final pose in const [
    MascotPose.tunjuk,
    MascotPose.tunjukBawah,
    MascotPose.jelasin,
  ]) {
    precacheImage(AssetImage(pose.asset), context, onError: (_, _) {});
  }
}

class _TourOverlay extends StatefulWidget {
  const _TourOverlay({
    required this.steps,
    required this.go,
    required this.onClose,
  });

  final List<TourStep> steps;
  final void Function(String location) go;
  final VoidCallback onClose;

  @override
  State<_TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<_TourOverlay> {
  var _index = 0;
  Rect? _hole;

  /// Sorotan terakhir. Dipakai selagi mencari sasaran berikutnya, supaya
  /// sorotan dan maskot meluncur, bukan hilang lalu muncul.
  Rect? _last;

  @override
  void initState() {
    super.initState();
    // Pindah tab tidak boleh terjadi saat overlay sedang dibangun.
    WidgetsBinding.instance.addPostFrameCallback((_) => _show(0));
  }

  Future<void> _show(int index) async {
    setState(() {
      _index = index;
      _hole = null;
    });
    final step = widget.steps[index];
    if (step.location != null) widget.go(step.location!);
    // Tunggu tab baru selesai dibangun sebelum mencari tombolnya.
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    // Tur bukan halaman, jadi di Beranda Android mengira tidak ada yang bisa
    // ditutup dan langsung keluar app. Diulang tiap langkah karena pindah tab
    // mengatur ulang nilai ini.
    SystemNavigator.setFrameworkHandlesBack(true);

    final target = step.targets
        .map((k) => k.currentContext)
        .whereType<BuildContext>()
        .where((c) => c.mounted)
        .firstOrNull;
    if (target == null || !target.mounted) {
      // Bagian yang disorot tidak ada di layar ini; lanjut saja.
      _next();
      return;
    }
    await Scrollable.ensureVisible(
      target,
      alignment: 0.4,
      duration: YbMotion.of(context, const Duration(milliseconds: 250)),
    );
    if (!mounted || !target.mounted) return;
    var box = target.findRenderObject() as RenderBox?;
    // Gulir beranimasi tidak jalan di daftar NestedScrollView (YbNightLayout)
    // selama kepalanya terbuka; lompat langsung kalau sasaran belum terlihat.
    if (box != null && box.attached && box.hasSize && !_onScreen(box)) {
      await Scrollable.ensureVisible(target, alignment: 0.4);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !target.mounted) return;
      box = target.findRenderObject() as RenderBox?;
    }
    if (box == null || !box.attached || !box.hasSize) {
      _next();
      return;
    }
    final hole = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _hole = _last = hole);
  }

  /// Sasaran berada di dalam layar (minimal sebagian).
  bool _onScreen(RenderBox box) {
    final rect = box.localToGlobal(Offset.zero) & box.size;
    return (Offset.zero & MediaQuery.sizeOf(context)).overlaps(rect);
  }

  void _next() {
    if (_index + 1 >= widget.steps.length) {
      widget.onClose();
    } else {
      _show(_index + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_index];
    final last = _index == widget.steps.length - 1;
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final hole = _hole?.inflate(6);
    final shown = _hole?.inflate(6) ?? _last?.inflate(6);
    final move = YbMotion.of(context, const Duration(milliseconds: 320));
    final place = shown == null ? null : _Placement(shown, size, padding);
    final guide = place == null ? 0.0 : place.guideHeight;
    // Ruang yang diambil maskot di antara sasaran dan balon.
    final gap = guide == 0 ? 12.0 : guide + 4;

    final content = Stack(
      children: [
        // Menahan sentuhan ke layar di bawahnya selama tur berjalan.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: () {},
            child: shown == null
                ? CustomPaint(painter: _SpotlightPainter(null))
                : TweenAnimationBuilder<Rect?>(
                    tween: RectTween(end: shown),
                    duration: move,
                    curve: Curves.easeInOutCubic,
                    builder: (_, rect, _) =>
                        CustomPaint(painter: _SpotlightPainter(rect)),
                  ),
          ),
        ),
        if (place != null && guide > 0)
          AnimatedPositioned(
            key: const ValueKey('maskot-tur'),
            duration: move,
            curve: Curves.easeInOutCubic,
            left: place.guideLeft,
            top: place.guideTop,
            width: guide * mascotAspect,
            height: guide,
            child: IgnorePointer(
              child: Mascot(
                pose: !place.below
                    ? MascotPose.tunjukBawah
                    : last
                    ? MascotPose.jelasin
                    : MascotPose.tunjuk,
                height: guide,
                flip: place.flip,
                playKey: _index,
              ),
            ),
          ),
        if (hole != null && place != null)
          Positioned(
            left: 16,
            right: 16,
            top: place.cramped || !place.below ? null : hole.bottom + gap,
            bottom: place.cramped
                ? padding.bottom + 16
                : (place.below ? null : size.height - hole.top + gap),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: place.cramped
                    ? size.height * 0.5
                    : place.space - (guide == 0 ? 0 : guide - 8),
              ),
              child: TweenAnimationBuilder<double>(
                key: ValueKey(_index),
                tween: Tween(begin: 0, end: 1),
                duration: move,
                curve: Curves.easeOutCubic,
                builder: (_, t, child) => Opacity(
                  opacity: t,
                  child: Transform.translate(
                    offset: Offset(0, (place.below ? 10 : -10) * (1 - t)),
                    child: child,
                  ),
                ),
                child: _Bubble(
                  step: step,
                  number: _index + 1,
                  total: widget.steps.length,
                  last: last,
                  onSkip: widget.onClose,
                  onNext: _next,
                  onExtra: step.onExtra == null
                      ? null
                      : () {
                          widget.onClose();
                          step.onExtra!();
                        },
                ),
              ),
            ),
          ),
      ],
    );
    // Tombol kembali menutup tur, bukan halaman di belakangnya, dan pembaca
    // layar hanya membaca balon tur.
    return BackButtonListener(
      onBackButtonPressed: () async {
        widget.onClose();
        return true;
      },
      child: BlockSemantics(child: content),
    );
  }
}

/// Letak balon dan maskot terhadap bagian yang disorot.
class _Placement {
  _Placement(this.hole, this.size, EdgeInsets padding) {
    final spaceBelow = size.height - padding.bottom - hole.bottom - 24;
    final spaceAbove = hole.top - padding.top - 24;
    // Balon diletakkan di sisi yang ruangnya lebih lega.
    below = spaceBelow >= spaceAbove;
    space = below ? spaceBelow : spaceAbove;
  }

  final Rect hole;
  final Size size;
  late final bool below;
  late final double space;

  /// Bagian yang disorot terlalu besar: balon menumpang di bawah layar supaya
  /// teks dan tombolnya tidak terpotong.
  bool get cramped => space < 180;

  /// Balon butuh sekitar 200; maskot hanya tampil bila sisanya cukup.
  double get guideHeight => space >= 330 ? 132 : (space >= 290 ? 96 : 0);

  /// Sasaran di sisi kiri layar: maskot berdiri di kanannya dan dicerminkan.
  bool get flip => hole.center.dx < size.width * 0.4;

  double get guideLeft {
    final width = guideHeight * mascotAspect;
    // Ujung jari ada di sekitar 90% lebar gambar (10% bila dicerminkan).
    final left = hole.center.dx - width * (flip ? 0.1 : 0.9);
    return left.clamp(8.0, math.max(8.0, size.width - width - 8));
  }

  double get guideTop => below ? hole.bottom + 6 : hole.top - 6 - guideHeight;
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.step,
    required this.number,
    required this.total,
    required this.last,
    required this.onSkip,
    required this.onNext,
    this.onExtra,
  });

  final TourStep step;
  final int number;
  final int total;
  final bool last;
  final VoidCallback onSkip;
  final VoidCallback onNext;
  final VoidCallback? onExtra;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: YbColors.surface,
      elevation: 6,
      borderRadius: BorderRadius.circular(YbRadius.md),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Teks boleh digulir kalau ruangnya sempit; tombol selalu terlihat.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Langkah $number dari $total',
                      style: YbText.label(color: YbColors.primary),
                    ),
                    const SizedBox(height: 2),
                    Text(step.title, style: YbText.display(size: 18)),
                    const SizedBox(height: 4),
                    Text(step.body, style: YbText.body()),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: 8,
              children: [
                if (!last)
                  TextButton(
                    onPressed: onSkip,
                    child: Text(
                      'Lewati',
                      style: YbText.body(
                        color: YbColors.muted,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                if (step.extraLabel != null && onExtra != null)
                  OutlinedButton(
                    onPressed: onExtra,
                    child: Text(step.extraLabel!),
                  ),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: onNext,
                  child: Text(last ? 'Selesai' : 'Lanjut'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Menggelapkan layar kecuali lubang di sekitar bagian yang disorot.
class _SpotlightPainter extends CustomPainter {
  _SpotlightPainter(this.hole);

  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRect(Offset.zero & size);
    final rrect = hole == null
        ? null
        : RRect.fromRectAndRadius(hole!, const Radius.circular(YbRadius.md));
    if (rrect != null) {
      path
        ..addRRect(rrect)
        ..fillType = PathFillType.evenOdd;
    }
    canvas.drawPath(
      path,
      Paint()..color = Colors.black.withValues(alpha: 0.62),
    );
    if (rrect != null) {
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = YbColors.accent,
      );
    }
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) => old.hole != hole;
}

/// Kotak ajakan ikut tur, di Beranda pemain dan dashboard pengurus.
class TourBanner extends StatelessWidget {
  const TourBanner({
    super.key,
    required this.title,
    required this.message,
    required this.onStart,
    required this.onClose,
  });

  final String title;
  final String message;
  final VoidCallback onStart;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    // Garis putus-putus: terbaca sebagai ajakan opsional, bukan kartu data.
    // Isinya tetap padat (warna permukaan) karena banner ini menumpang di
    // lengkung hero biru tua; tanpa isi, judulnya hilang di latar gelap.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: YbColors.surface,
        borderRadius: BorderRadius.circular(YbRadius.lg),
      ),
      child: CustomPaint(
        painter: _DashedBorder(
          color: YbColors.primary.withValues(alpha: 0.55),
          radius: YbRadius.lg,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 6, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: YbText.body(size: 16, weight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup ajakan tur',
                    onPressed: onClose,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: YbColors.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          message,
                          style: YbText.body(size: 14, color: YbColors.muted),
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          onPressed: onStart,
                          child: const Text('Mulai tur'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Mascot(pose: MascotPose.sapa, height: 112),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tepi kotak membulat bergaris putus-putus.
class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.75),
          Radius.circular(radius),
        ),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 12) {
        canvas.drawPath(metric.extractPath(d, d + 7), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) =>
      old.color != color || old.radius != radius;
}
