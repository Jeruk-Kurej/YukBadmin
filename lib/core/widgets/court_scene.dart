import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'batch_paint.dart' show paintNet;
import 'fit_text.dart' show ybCompact;
import 'mascot.dart';

/// Lapangan badminton hijau dilihat dari belakang garis, di ruang gelap.
/// Latar layar kosong, kepala Bantuan, dan sambutan. [child] berdiri di
/// tengah bawah lapangannya.
class YbCourtScene extends StatelessWidget {
  const YbCourtScene({
    super.key,
    this.child,
    this.horizon = 0.16,
    this.bright = false,
  });

  final Widget? child;

  /// Letak garis belakang lapangan, bagian dari tinggi gambarnya.
  final double horizon;

  /// Lantainya lebih terang ke depan, untuk kepala layar masuk dan sambutan.
  final bool bright;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _CourtScenePainter(horizon, bright, YbColors.night),
      child: child ?? const SizedBox.expand(),
    ),
  );
}

class _CourtScenePainter extends CustomPainter {
  const _CourtScenePainter(this.horizon, this.bright, this.night);

  final double horizon;
  final bool bright;

  /// Sewarna kepala halaman di atasnya.
  final Color night;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = night);

    final top = h * horizon;
    // x: -1..1 dari kiri ke kanan lapangan, t: 0 (jauh) .. 1 (dekat).
    Offset at(double x, double t) =>
        Offset(w / 2 + x * w * (0.24 + 0.42 * t), top + (h - top) * t);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawPath(
      Path()..addPolygon([at(-1, 0), at(1, 0), at(1, 1), at(-1, 1)], true),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            YbBrand.courtDeep,
            bright ? YbBrand.courtBright : YbBrand.court,
          ],
        ).createShader(Rect.fromLTRB(0, top, w, h)),
    );
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.62)
      ..strokeWidth = 1.6;
    canvas
      ..drawLine(at(-1, 0), at(1, 0), line)
      ..drawLine(at(-1, 0), at(-1, 1), line)
      ..drawLine(at(1, 0), at(1, 1), line)
      ..drawLine(at(0, 0), at(0, 0.36), line)
      ..drawLine(at(-1, 0.08), at(1, 0.08), line)
      ..drawLine(at(-1, 0.36), at(1, 0.36), line)
      ..restore();
  }

  @override
  bool shouldRepaint(_CourtScenePainter old) =>
      old.horizon != horizon || old.bright != bright || old.night != night;
}

/// Pita jaring net selebar layar: tepi putih, tali gelap, lalu anyamannya.
/// Hanya di Info lomba, Lombaku, dan halaman paket.
class YbNetStrip extends StatelessWidget {
  const YbNetStrip({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 20,
      width: double.infinity,
      child: CustomPaint(painter: _NetStripPainter(YbColors.control)),
    ),
  );
}

class _NetStripPainter extends CustomPainter {
  const _NetStripPainter(this.net);

  final Color net;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(0, 6.5);
    paintNet(
      canvas,
      Size(size.width, size.height - 6.5),
      cell: 9,
      start: net,
      end: net,
    );
    canvas
      ..restore()
      ..drawRect(
        Rect.fromLTWH(0, 0, size.width, 5),
        Paint()..color = Colors.white,
      )
      ..drawRect(
        Rect.fromLTWH(0, 5, size.width, 1.5),
        Paint()..color = YbPalette.light.night,
      );
  }

  @override
  bool shouldRepaint(_NetStripPainter old) => old.net != net;
}

/// Layar kosong satu halaman penuh: lapangan dengan maskot, judul, dan langkah
/// berikutnya. Kalau tidak muat, isinya bisa digulir.
class YbCourtEmpty extends StatelessWidget {
  const YbCourtEmpty({
    super.key,
    required this.title,
    this.message,
    this.pose = MascotPose.sapa,
    this.flip = false,
    this.art,
    this.corner,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.children = const [],
  });

  final String title;
  final String? message;
  final MascotPose pose;

  /// Maskotnya dicerminkan, menghadap ke kiri.
  final bool flip;

  /// Gambar pengganti maskot, misalnya tanda internet terputus.
  final Widget? art;

  /// Hiasan kecil di kanan atas lapangan, misalnya bintang di PB tersimpan.
  final Widget? corner;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  /// Isi tambahan di bawah keterangannya.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Mengisi sisa layar butuh tinggi isinya lebih dulu, dan isi tambahan
      // berhuruf besar (YbFitText) tidak bisa menyebutkannya. Di sana gambarnya
      // setinggi tetap, lalu semuanya digulir.
      final scroll =
          box.hasBoundedHeight && children.isNotEmpty && ybCompact(context);
      final tall = box.hasBoundedHeight && !scroll;
      // Tinggi paling kecilnya dari kotak pertama. Gambarnya sendiri tidak ikut
      // dihitung, jadi boleh mengikuti tinggi yang tersisa.
      final court = Stack(
        children: [
          SizedBox(width: double.infinity, height: tall || scroll ? 200 : 300),
          Positioned.fill(
            child: YbCourtScene(
              child: LayoutBuilder(
                builder: (context, box) => Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    if (corner != null)
                      Positioned(
                        right: box.maxWidth * 0.1,
                        top: box.maxHeight * 0.13,
                        child: ExcludeSemantics(child: corner),
                      ),
                    Positioned(
                      bottom: box.maxHeight * 0.05,
                      child: Container(
                        width: 170,
                        height: 18,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.28),
                          borderRadius: const BorderRadius.all(
                            Radius.elliptical(85, 9),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: box.maxHeight * 0.07,
                      child:
                          art ??
                          Mascot(
                            pose: pose,
                            flip: flip,
                            height: (box.maxHeight * 0.74).clamp(120, 340),
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
      final text = Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: YbText.display(size: 24)),
            ),
            if (message case final message?) ...[
              const SizedBox(height: 6),
              Text(message, style: YbText.body(color: YbColors.muted)),
            ],
            ...children,
            if (actionLabel case final label?) ...[
              const SizedBox(height: 16),
              if (actionIcon case final icon?)
                FilledButton.icon(
                  onPressed: onAction,
                  icon: Icon(icon, size: 20),
                  label: Text(label),
                )
              else
                FilledButton(onPressed: onAction, child: Text(label)),
            ],
          ],
        ),
      );
      if (scroll) {
        return SingleChildScrollView(child: Column(children: [court, text]));
      }
      if (!tall) return Column(children: [court, text]);
      return CustomScrollView(
        slivers: [
          SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              children: [
                Expanded(child: court),
                text,
              ],
            ),
          ),
        ],
      );
    },
  );
}
