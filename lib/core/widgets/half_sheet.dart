import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Tinggi lembar saat baru terbuka, bagian dari layar.
const _open = 0.66;

/// Lembar informasi gaya iOS (Apple HIG, "Sheets"): terbuka sekitar dua
/// pertiga layar dengan garis pegangan, bisa ditarik ke atas sampai hampir
/// penuh, dan ditutup dengan menariknya ke bawah. Tidak perlu tombol tutup.
///
/// [builder] menerima [ScrollController] yang wajib dipasang ke daftar di
/// dalamnya, supaya gulir dan tarik lembar menyatu.
Future<T?> showYbHalfSheet<T>(
  BuildContext context, {
  required Widget Function(BuildContext context, ScrollController controller)
  builder,

  /// Tinggi saat baru terbuka, bagian dari layar.
  double open = _open,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: open,
    minChildSize: 0.3,
    maxChildSize: 0.92,
    snap: true,
    snapSizes: [open],
    builder: (context, controller) => SafeArea(
      top: false,
      child: _FadingEnd(child: builder(context, controller)),
    ),
  ),
);

/// Garis pegangan untuk lembar yang tidak bisa ditarik turun, misalnya formulir
/// yang bertanya dulu sebelum ditutup.
class YbSheetHandle extends StatelessWidget {
  const YbSheetHandle({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 40,
      height: 4,
      margin: const EdgeInsets.only(top: 10, bottom: 8),
      decoration: BoxDecoration(
        color: YbColors.edge,
        borderRadius: BorderRadius.circular(YbRadius.pill),
      ),
    ),
  );
}

/// Judul lembar di bawah garis pegangannya: judul, keterangan kalau ada, dan
/// tombol tutup.
class YbSheetTitle extends StatelessWidget {
  const YbSheetTitle(this.title, {super.key, this.subtitle, this.leading});

  final String title;
  final String? subtitle;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (leading != null) ...[leading!, const SizedBox(width: 12)],
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(top: 7, bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: YbText.display(size: 21)),
              ),
              if (subtitle case final subtitle?) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: YbText.body(size: 14, color: YbColors.muted),
                ),
              ],
            ],
          ),
        ),
      ),
      IconButton(
        tooltip: 'Tutup',
        onPressed: () => Navigator.of(context).maybePop(),
        icon: Icon(Icons.close_rounded, color: YbColors.ink, size: 24),
      ),
    ],
  );
}

/// Tepi bawah isi lembar menipis selama di bawahnya masih ada lanjutan. Tanpa
/// ini, isi yang kebetulan terpotong pas di antara dua baris terlihat seperti
/// sudah habis.
class _FadingEnd extends StatefulWidget {
  const _FadingEnd({required this.child});

  final Widget child;

  @override
  State<_FadingEnd> createState() => _FadingEndState();
}

class _FadingEndState extends State<_FadingEnd> {
  /// Isi yang belum terlihat di bawah, paling banyak setinggi tepi yang
  /// menipis.
  final _below = ValueNotifier(0.0);

  bool _follow(ScrollMetrics metrics) {
    _below.value = min(metrics.extentAfter, YbSheetFade.height);
    return false;
  }

  @override
  void dispose() {
    _below.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) => _follow(n.metrics),
        child: NotificationListener<ScrollUpdateNotification>(
          onNotification: (n) => _follow(n.metrics),
          child: CustomPaint(
            foregroundPainter: YbSheetFade(below: _below, color: YbColors.bg),
            child: widget.child,
          ),
        ),
      );
}

/// Warna lembar yang menebal ke bawah, di atas isi yang terpotong.
class YbSheetFade extends CustomPainter {
  YbSheetFade({required this.below, required this.color})
    : super(repaint: below);

  static const height = 44.0;

  /// Isi yang belum terlihat, 0 sampai [height].
  final ValueListenable<double> below;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (below.value <= 0) return;
    final rect = Rect.fromLTWH(0, size.height - height, size.width, height);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0),
            color.withValues(alpha: below.value / height),
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(YbSheetFade old) =>
      old.below != below || old.color != color;
}
