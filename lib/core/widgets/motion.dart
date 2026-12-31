import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import '../../app/theme.dart';
import 'yb_widgets.dart' show YbLoading;

/// Durasi dan kurva gerak YukBadmin. Yang masuk pakai ease-out, yang keluar
/// lebih cepat daripada yang masuk.
abstract final class YbMotion {
  static const enter = Duration(milliseconds: 220);
  static const exit = Duration(milliseconds: 160);
  static const curve = Curves.easeOutCubic;

  /// Lama tanda centang terlihat sebelum lanjut.
  static const done = Duration(milliseconds: 450);

  /// Nol kalau HP memakai "kurangi gerakan".
  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

/// Teks angka yang bergulir ke nilai baru, bukan langsung berganti.
class YbRollingText extends StatelessWidget {
  const YbRollingText(this.text, {super.key, this.style, this.textAlign});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => ClipRect(
    clipper: const _RollClip(),
    child: AnimatedSwitcher(
      duration: YbMotion.of(context, YbMotion.enter),
      reverseDuration: YbMotion.of(context, YbMotion.exit),
      switchInCurve: YbMotion.curve,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?current],
      ),
      // Yang baru naik dari bawah, yang lama keluar ke atas.
      transitionBuilder: (child, animation) => SlideTransition(
        position: Tween(
          begin: Offset(0, child.key == ValueKey(text) ? 0.8 : -0.8),
          end: Offset.zero,
        ).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: Text(
        text,
        key: ValueKey(text),
        style: style,
        textAlign: textAlign,
      ),
    ),
  );
}

/// Batas gerak [YbRollingText]. Dilebihkan sedikit ke atas dan ke bawah, karena
/// ekor huruf seperti "g" dan "p" keluar dari baris yang rapat.
class _RollClip extends CustomClipper<Rect> {
  const _RollClip();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -size.height * 0.2, size.width, size.height * 1.2);

  @override
  bool shouldReclip(_RollClip oldClipper) => false;
}

/// Membesar sebentar saat [on] menjadi true, misalnya bintang yang baru
/// disimpan. Tidak bergerak saat pertama tampil atau saat dibatalkan.
class YbPop extends StatefulWidget {
  const YbPop({super.key, required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  State<YbPop> createState() => _YbPopState();
}

class _YbPopState extends State<YbPop> with SingleTickerProviderStateMixin {
  late final _pop = AnimationController(vsync: this, duration: YbMotion.enter);
  late final _scale = TweenSequence([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.35,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 2,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.35,
        end: 1.0,
      ).chain(CurveTween(curve: YbMotion.curve)),
      weight: 3,
    ),
  ]).animate(_pop);

  @override
  void didUpdateWidget(YbPop old) {
    super.didUpdateWidget(old);
    if (!old.on && widget.on && !MediaQuery.disableAnimationsOf(context)) {
      _pop.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: widget.child);
}

/// Tombol simpan yang berubah bentuk: tulisan, lalu memuat, lalu centang.
/// Selama itu tidak bisa ditekan lagi.
class YbSubmitButton extends StatefulWidget {
  const YbSubmitButton({
    super.key,
    required this.child,
    required this.onSubmit,
    this.onDone,
    this.style,
    this.outlined = false,
    this.spinner = true,
  });

  /// False kalau yang ditunggu adalah pilihan pengguna (misalnya memilih
  /// foto), bukan proses yang sedang berjalan.
  final bool spinner;

  final Widget child;

  /// Mengembalikan true kalau berhasil. False (misalnya isian belum lengkap)
  /// mengembalikan tombol seperti semula. Null menonaktifkan tombol.
  final FutureOr<bool> Function()? onSubmit;

  /// Dipanggil sekali setelah centang terlihat, juga kalau tombolnya sudah
  /// hilang dari layar, jadi periksa `mounted` sebelum berpindah halaman.
  final VoidCallback? onDone;
  final ButtonStyle? style;
  final bool outlined;

  @override
  State<YbSubmitButton> createState() => _YbSubmitButtonState();
}

enum _Phase { idle, busy, done }

class _YbSubmitButtonState extends State<YbSubmitButton>
    with SingleTickerProviderStateMixin {
  // Jeda centang dihitung dengan animasi, dan tetap ada saat "kurangi
  // gerakan" aktif supaya hasilnya sempat terbaca.
  late final _hold = AnimationController(
    vsync: this,
    duration: YbMotion.done,
    animationBehavior: AnimationBehavior.preserve,
  );
  var _phase = _Phase.idle;

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (_phase != _Phase.idle) return;
    final onDone = widget.onDone;
    _phase = _Phase.busy;
    var ok = false;
    try {
      final result = widget.onSubmit!();
      if (result is Future<bool>) {
        setState(() {});
        ok = await result;
      } else {
        ok = result;
      }
    } finally {
      if (!ok) {
        _phase = _Phase.idle;
        if (mounted) setState(() {});
      }
    }
    if (!ok) return;
    if (mounted) {
      setState(() => _phase = _Phase.done);
      HapticFeedback.lightImpact();
      try {
        await _hold.forward(from: 0).orCancel;
      } on TickerCanceled {
        // Layarnya sudah ditutup; hasilnya tetap diteruskan.
      }
    }
    onDone?.call();
    if (mounted) setState(() => _phase = _Phase.idle);
  }

  @override
  Widget build(BuildContext context) {
    final content = AnimatedSwitcher(
      duration: YbMotion.of(context, YbMotion.enter),
      reverseDuration: YbMotion.of(context, YbMotion.exit),
      switchInCurve: YbMotion.curve,
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: animation,
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: switch (_phase) {
        _Phase.busy when widget.spinner => const YbLoading(
          key: ValueKey(_Phase.busy),
          radius: 10,
        ),
        _Phase.idle || _Phase.busy => KeyedSubtree(
          key: const ValueKey(_Phase.idle),
          child: widget.child,
        ),
        _Phase.done => const Icon(
          Icons.check_rounded,
          key: ValueKey(_Phase.done),
          semanticLabel: 'Berhasil',
        ),
      },
    );
    // Tombol tetap tampak aktif selama memuat dan centang.
    final onPressed = widget.onSubmit == null ? null : _run;
    return widget.outlined
        ? OutlinedButton(
            style: widget.style,
            onPressed: onPressed,
            child: content,
          )
        : FilledButton(
            style: _phase == _Phase.done
                ? FilledButton.styleFrom(
                    backgroundColor: YbColors.accent,
                    foregroundColor: YbColors.onAccent,
                  ).merge(widget.style)
                : widget.style,
            onPressed: onPressed,
            child: content,
          );
  }
}

/// Item daftar yang mengecil dan memudar sebelum dihapus, sehingga item di
/// bawahnya naik pelan. Beri `key` per item.
class YbCollapse extends StatefulWidget {
  const YbCollapse({super.key, required this.builder});

  /// Panggil `remove(hapus)`: animasi keluar dulu, baru datanya dihapus.
  final Widget Function(
    BuildContext context,
    Future<void> Function(FutureOr<void> Function() commit) remove,
  )
  builder;

  @override
  State<YbCollapse> createState() => _YbCollapseState();
}

class _YbCollapseState extends State<YbCollapse>
    with SingleTickerProviderStateMixin {
  late final _size = AnimationController(
    vsync: this,
    duration: YbMotion.exit,
    value: 1,
  );

  @override
  void dispose() {
    _size.dispose();
    super.dispose();
  }

  Future<void> _remove(FutureOr<void> Function() commit) async {
    if (mounted && !MediaQuery.disableAnimationsOf(context)) {
      try {
        await _size.reverse().orCancel;
      } on TickerCanceled {
        // Layar sudah ditutup; datanya tetap dihapus.
      }
    }
    await commit();
    // Kalau ternyata itemnya masih ada (gagal dihapus), tampilkan lagi.
    if (mounted) _size.value = 1;
  }

  @override
  Widget build(BuildContext context) => SizeTransition(
    sizeFactor: CurvedAnimation(parent: _size, curve: YbMotion.curve),
    alignment: Alignment.topCenter,
    child: FadeTransition(
      opacity: _size,
      child: widget.builder(context, _remove),
    ),
  );
}
