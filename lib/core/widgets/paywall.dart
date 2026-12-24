import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';
import 'mascot.dart';
import 'motion.dart';
import 'nav_area.dart';
import 'yb_brand.dart' show YbNightIconButton;

/// Satu adegan paywall: judul, penjelasan singkat dari maskot, dan contoh
/// tampilan yang bergerak.
class PaywallScene {
  const PaywallScene({
    required this.headline,
    required this.caption,
    required this.demo,
    this.pose = MascotPose.tunjuk,
  });

  final String headline;
  final String caption;
  final MascotPose pose;

  /// `paid` false berarti keadaan tanpa paket. Setelah menjadi true, `t`
  /// berjalan 0 sampai 1 untuk menggerakkan contoh.
  final Widget Function(bool paid, double t) demo;
}

/// Layar penuh penjelasan fitur berbayar: tiap adegan menunjukkan keadaan
/// sebelum berlangganan, lalu berubah menjadi keadaan sesudahnya. Adegan
/// berganti sendiri dan bisa digeser.
class YbPaywall extends ConsumerStatefulWidget {
  const YbPaywall({
    super.key,
    required this.badge,
    required this.freeLabel,
    required this.paidLabel,
    required this.scenes,
    required this.ctaLabel,
    required this.onCta,
    required this.onClose,
    this.note,
    this.initialScene = 0,
  });

  final String badge;
  final String freeLabel;
  final String paidLabel;
  final List<PaywallScene> scenes;
  final String ctaLabel;
  final VoidCallback onCta;
  final VoidCallback onClose;
  final String? note;
  final int initialScene;

  @override
  ConsumerState<YbPaywall> createState() => _YbPaywallState();
}

class _YbPaywallState extends ConsumerState<YbPaywall>
    with TickerProviderStateMixin {
  /// Bagian awal [_play] menampilkan keadaan tanpa paket.
  static const _switchAt = 0.32;

  late final _pages = PageController(initialPage: widget.initialScene);
  late final _play = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );

  /// Jeda sebelum pindah adegan. Hanya jalan di app sungguhan, sama seperti
  /// gerak diam maskot, supaya tes bisa menunggu layar tenang.
  late final _dwell = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5200),
  )..addStatusListener(_next);

  late var _scene = widget.initialScene;
  var _started = false;

  bool get _reduce => MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      // Kurangi Gerakan dinyalakan saat paywall terbuka: berhenti berganti.
      if (_reduce && (_play.isAnimating || _dwell.isAnimating)) {
        _dwell.stop();
        _play.value = 1;
      }
      return;
    }
    _started = true;
    _start();
  }

  void _start() {
    if (_reduce) {
      _dwell.stop();
      _play.value = 1;
      return;
    }
    _play.forward(from: 0);
    if (ref.read(mascotLoopProvider)) _dwell.forward(from: 0);
  }

  void _next(AnimationStatus status) {
    if (status != AnimationStatus.completed || !_pages.hasClients) return;
    _pages.animateToPage(
      (_scene + 1) % widget.scenes.length,
      duration: YbMotion.of(context, const Duration(milliseconds: 360)),
      curve: YbMotion.curve,
    );
  }

  @override
  void dispose() {
    _pages.dispose();
    _play.dispose();
    _dwell.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = widget.scenes[_scene];
    final height = MediaQuery.sizeOf(context).height;
    final soft = YbColors.onNight.withValues(alpha: 0.75);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: ybOverlay(lightStatus: true, lightNav: true),
      child: YbNavTint(
        color: YbColors.night,
        child: Scaffold(
          backgroundColor: YbColors.night,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      YbNightIconButton(
                        icon: Icons.close_rounded,
                        tooltip: 'Tutup',
                        onPressed: widget.onClose,
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: ShapeDecoration(
                          color: YbColors.accent,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          widget.badge,
                          style: YbText.body(
                            size: 13,
                            weight: FontWeight.w700,
                            color: YbColors.onAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _pages,
                      itemCount: widget.scenes.length,
                      onPageChanged: (i) {
                        setState(() => _scene = i);
                        _start();
                      },
                      itemBuilder: (context, i) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 12),
                          Semantics(
                            header: true,
                            child: Text(
                              widget.scenes[i].headline,
                              textAlign: TextAlign.center,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: YbText.display(
                                size: height < 700 ? 22 : 28,
                                color: YbColors.onNight,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Expanded(
                            child: Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: SizedBox(
                                  width: 320,
                                  child: AnimatedBuilder(
                                    animation: _play,
                                    builder: (context, _) {
                                      // Adegan yang sedang digeser masuk tetap
                                      // pada keadaan awalnya.
                                      final v = i == _scene ? _play.value : 0.0;
                                      final paid = v >= _switchAt;
                                      final t = paid
                                          ? Curves.easeOutCubic.transform(
                                              (v - _switchAt) / (1 - _switchAt),
                                            )
                                          : 0.0;
                                      return Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          _Compare(
                                            free: widget.freeLabel,
                                            paid: widget.paidLabel,
                                            on: paid,
                                          ),
                                          const SizedBox(height: 12),
                                          widget.scenes[i].demo(paid, t),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Maskot menunjuk ke contoh dan menjelaskannya.
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Mascot(
                        pose: scene.pose,
                        height: (height * 0.19).clamp(84, 170),
                        playKey: _scene,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: YbMotion.of(context, YbMotion.enter),
                          child: Text(
                            scene.caption,
                            key: ValueKey(_scene),
                            maxLines: 6,
                            overflow: TextOverflow.ellipsis,
                            style: YbText.body(size: 14, color: soft),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ExcludeSemantics(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < widget.scenes.length; i++)
                          AnimatedContainer(
                            duration: YbMotion.of(context, YbMotion.enter),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: i == _scene ? 22 : 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: i == _scene ? YbColors.accent : soft,
                              borderRadius: BorderRadius.circular(
                                YbRadius.pill,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: YbColors.accent,
                      foregroundColor: YbColors.onAccent,
                    ),
                    onPressed: widget.onCta,
                    child: Text(widget.ctaLabel, textAlign: TextAlign.center),
                  ),
                  if (widget.note != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      widget.note!,
                      textAlign: TextAlign.center,
                      style: YbText.body(size: 12, color: soft),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Penanda "tanpa paket" dan "dengan paket". Sorotannya bergeser saat contoh
/// berubah, sehingga perbedaannya langsung terbaca.
class _Compare extends StatelessWidget {
  const _Compare({required this.free, required this.paid, required this.on});

  final String free;
  final String paid;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final duration = YbMotion.of(context, const Duration(milliseconds: 320));
    Widget label(String text, bool active) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Text(
          text,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: YbText.body(
            size: 13,
            weight: FontWeight.w700,
            color: active ? YbColors.onAccent : YbColors.onNight,
          ),
        ),
      ),
    );
    return Container(
      width: 240,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: YbBrand.nightRaised,
        borderRadius: BorderRadius.circular(YbRadius.pill),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: duration,
              curve: YbMotion.curve,
              alignment: on ? Alignment.centerRight : Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: 0.5,
                heightFactor: 1,
                child: AnimatedContainer(
                  duration: duration,
                  decoration: BoxDecoration(
                    // Selalu putih: tulisannya gelap di kedua mode.
                    color: on ? YbColors.accent : YbPalette.light.surface,
                    borderRadius: BorderRadius.circular(YbRadius.pill),
                  ),
                ),
              ),
            ),
          ),
          Row(children: [label(free, !on), label(paid, on)]),
        ],
      ),
    );
  }
}

/// Kartu putih tempat contoh tampilan. Selalu ditandai "Contoh" supaya
/// angkanya tidak dikira data asli.
class PaywallDemoCard extends StatelessWidget {
  const PaywallDemoCard({
    super.key,
    required this.title,
    required this.paid,
    required this.children,
  });

  final String title;
  final bool paid;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
    // Gambar contoh, bukan isi untuk dibaca teliti: ukurannya tetap supaya
    // susunannya tidak pecah. Judul dan penjelasan tetap ikut skala teks.
    child: _card(context),
  );

  Widget _card(BuildContext context) => AnimatedContainer(
    duration: YbMotion.of(context, const Duration(milliseconds: 320)),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: paid ? YbColors.surface : YbColors.bg,
      borderRadius: BorderRadius.circular(YbRadius.lg),
      border: Border.all(
        color: paid ? YbColors.accent : YbColors.line,
        width: 3,
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Contoh · $title',
          style: YbText.body(
            size: 12,
            weight: FontWeight.w700,
            color: YbColors.muted,
          ),
        ),
        const SizedBox(height: 8),
        ...children,
      ],
    ),
  );
}

/// Bilah kemajuan di contoh paywall.
class PaywallBar extends StatelessWidget {
  const PaywallBar(this.value, {super.key, this.color});

  final double value;
  final Color? color;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: value.clamp(0, 1),
    minHeight: 10,
    color: color ?? YbColors.success,
    backgroundColor: YbColors.line,
    borderRadius: BorderRadius.circular(YbRadius.pill),
  );
}

/// Kemajuan item ke-[index] dari [count] yang muncul bergantian.
double staggered(double t, int index, int count) =>
    (t * (count + 1) - index).clamp(0, 1).toDouble();
