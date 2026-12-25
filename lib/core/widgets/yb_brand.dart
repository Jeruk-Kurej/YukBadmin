import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';
import 'fit_text.dart';
import 'motion.dart' show YbMotion;
import 'photo.dart' show YbPhoto;
import 'shared.dart' show YbBehindBars, YbShared, YbSharedMark, ybFlatShade;

/// Logo YukBadmin: shuttlecock dengan lima bulu (biru malam, dua biru, dua limau),
/// sama dengan komponen "V5 / Logo" di Figma Final Design V5.
class YbLogoMark extends StatelessWidget {
  const YbLogoMark({super.key, this.width = 40, this.onDark = false});

  final double width;

  /// Versi untuk latar biru malam: bagian gelap jadi putih.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(width, width * 170 / 200),
        painter: _LogoPainter(onDark: onDark, gap: YbColors.bg),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter({required this.onDark, required this.gap});

  final bool onDark;
  final Color gap;

  @override
  void paint(Canvas canvas, Size size) =>
      paintShuttle(canvas, size.width, onDark: onDark, gap: gap);

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.onDark != onDark || old.gap != gap;
}

/// Menggambar kok YukBadmin selebar [width] dari pojok kiri atas kanvas.
/// [flutter] (0–1, berulang) menggetarkan bulunya sedikit; null berarti diam.
/// [outline] memberi tepi di sekeliling seluruh kok, supaya gabus putihnya
/// tetap terbaca di latar terang.
void paintShuttle(
  Canvas canvas,
  double width, {
  bool onDark = true,
  Color gap = Colors.transparent,
  double? flutter,
  Color? outline,
}) {
  canvas.scale(width / 200);
  canvas.translate(58, 128);
  final night = onDark ? Colors.white : YbPalette.light.night;
  final bandGap = onDark ? YbPalette.light.night : gap;
  final feathers = <(double, double, Color)>[
    (-62, 132, night),
    (-47, 136, onDark ? YbBrand.featherBlueOnDark : YbBrand.featherBlue),
    (
      -32,
      134,
      onDark ? YbBrand.featherBlueLightOnDark : YbBrand.featherBlueLight,
    ),
    (-17, 130, YbBrand.featherLime),
    (-3, 124, YbPalette.light.accent),
  ];
  final edge = Paint()
    ..color = onDark ? YbPalette.light.night : gap
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3;
  void eachFeather(void Function(Path path, Color color) draw) {
    for (final (i, (deg, len, color)) in feathers.indexed) {
      final sway = flutter == null
          ? 0.0
          : 1.5 * math.sin(2 * math.pi * (3 * flutter - i * 0.16)) +
                (i - 2) * 0.8 * math.sin(4 * math.pi * flutter);
      canvas.save();
      canvas.rotate((deg + sway) * math.pi / 180);
      draw(
        Path()
          ..moveTo(26, -6)
          ..lineTo(len, -12)
          ..quadraticBezierTo(len + 11, 0, len, 12)
          ..lineTo(26, 6)
          ..close(),
        color,
      );
      canvas.restore();
    }
  }

  const corkTilt = -32 * math.pi / 180;
  final corkShape = Path()
    ..moveTo(-4, -24)
    ..lineTo(24, -20)
    ..lineTo(24, 20)
    ..lineTo(-4, 24)
    ..arcTo(
      Rect.fromCircle(center: const Offset(-4, 0), radius: 24),
      math.pi / 2,
      math.pi,
      false,
    )
    ..close();
  if (outline != null) {
    final rim = Paint()
      ..color = outline
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 9;
    eachFeather((path, _) => canvas.drawPath(path, rim));
    canvas.save();
    canvas.rotate(corkTilt);
    canvas.drawPath(corkShape, rim);
    canvas.restore();
  }
  eachFeather((path, color) {
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(path, edge);
  });
  canvas.save();
  canvas.rotate(corkTilt);
  canvas.drawPath(corkShape, Paint()..color = night);
  final band = Paint()..color = bandGap;
  canvas.drawRect(const Rect.fromLTRB(4, -23, 8, 23), band);
  canvas.drawRect(const Rect.fromLTRB(14, -21.5, 18, 21.5), band);
  canvas.restore();
}

/// Logo dengan tulisan "YukBadmin" di sampingnya.
class YbLogo extends StatelessWidget {
  const YbLogo({super.key, this.size = 44, this.onDark = false});

  /// Lebar tanda shuttlecock. Tulisan mengikuti ukurannya.
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'YukBadmin',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          YbLogoMark(width: size, onDark: onDark),
          const SizedBox(width: 6),
          Text(
            'YukBadmin',
            style: YbText.body(
              size: size * 0.42,
              weight: FontWeight.w800,
              color: onDark ? YbColors.onNight : YbPalette.light.night,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Hero biru malam dengan tepi bawah melengkung seperti busur (Beranda dan
/// Akun di Final Design V5). Isinya sudah diberi jarak dari status bar.
class YbArcHero extends StatelessWidget {
  const YbArcHero({
    super.key,
    required this.child,
    this.depth = 34,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 0),
  }) : bleed = false;

  /// Isinya gambar yang memenuhi hero sampai ke tepi, termasuk di balik
  /// status bar dan busur. Tinggi hero ditentukan induknya.
  const YbArcHero.art({super.key, required this.child, this.depth = 34})
    : padding = EdgeInsets.zero,
      bleed = true;

  final Widget child;

  /// Selisih tinggi antara sisi dan tengah busur.
  final double depth;
  final EdgeInsets padding;

  /// Lihat [YbArcHero.art].
  final bool bleed;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    // Lapisan sendiri: saat halaman digulir cukup digeser, tidak digambar
    // ulang.
    return RepaintBoundary(
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: ybOverlay(lightStatus: true, lightNav: YbColors.isDark),
        child: PhysicalShape(
          clipper: _ArcClipper(depth),
          clipBehavior: Clip.antiAlias,
          color: YbColors.night,
          elevation: 3,
          shadowColor: YbPalette.light.night.withValues(alpha: 0.35),
          child: bleed
              ? child
              : CustomPaint(
                  painter: _CourtPainter(bottomInset: depth),
                  child: Padding(
                    padding: padding.copyWith(
                      top: padding.top + top,
                      bottom: padding.bottom + depth,
                    ),
                    child: child,
                  ),
                ),
        ),
      ),
    );
  }
}

class _ArcClipper extends CustomClipper<Path> {
  const _ArcClipper(this.depth);

  final double depth;

  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height - depth)
    ..quadraticBezierTo(
      size.width / 2,
      size.height + depth,
      0,
      size.height - depth,
    )
    ..close();

  @override
  bool shouldReclip(_ArcClipper old) => old.depth != depth;
}

/// Garis lapangan samar sebagai hiasan hero.
class _CourtPainter extends CustomPainter {
  const _CourtPainter({required this.bottomInset});

  final double bottomInset;

  @override
  void paint(Canvas canvas, Size size) {
    final glow = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [YbBrand.nightGlow.withValues(alpha: 0.55), Colors.transparent],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, glow);

    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.07)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final w = size.width;
    final h = size.height;
    // Garis lapangan dalam perspektif, dari kanan bawah.
    canvas.drawLine(Offset(w * 0.45, h), Offset(w * 0.62, h * 0.35), line);
    canvas.drawLine(Offset(w * 1.05, h), Offset(w * 0.88, h * 0.35), line);
    canvas.drawLine(Offset(w * 0.58, h * 0.5), Offset(w * 0.98, h * 0.5), line);
    canvas.drawLine(Offset(w * 0.75, h), Offset(w * 0.75, h * 0.35), line);
  }

  @override
  bool shouldRepaint(_CourtPainter old) => old.bottomInset != bottomInset;
}

/// Gradasi di atas foto supaya foto itu tampak tipis di atas biru malam,
/// memudar ke kiri supaya tulisan di atasnya tetap terbaca. [strength] adalah
/// seberapa jelas fotonya.
List<BoxDecoration> ybNightVeil(double strength) => [
  ybFlatShade(YbColors.night.withValues(alpha: 1 - strength)),
  BoxDecoration(
    gradient: LinearGradient(
      stops: const [0.3, 1],
      colors: [YbColors.night, YbColors.night.withValues(alpha: 0.3)],
    ),
  ),
];

/// Gradasi foto di puncak kepala: gelap di atas (supaya judul dan jam
/// terbaca) dan di bawah (supaya menyatu dengan biru malam).
BoxDecoration ybNightFade() {
  Color night(double alpha) => YbColors.night.withValues(alpha: alpha);
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [0, 0.42, 0.55, 0.8, 1],
      colors: [night(0.72), night(0), night(0), night(0.76), night(1)],
    ),
  );
}

/// Kepala halaman biru malam dengan lembar terang melengkung di bawahnya
/// (Cari PB dan Perlengkapan di Final Design V5).
class YbSheetHeader extends StatelessWidget {
  const YbSheetHeader({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, topGap, 16, 20),
    this.photo,
    this.cover,
    this.coverHeight = 0,
    this.foot,
    this.tag,
    this.wrap,
  });

  final Widget child;
  final EdgeInsets padding;

  /// Foto tipis di belakang isi kepala, misalnya foto PB-nya.
  final String? photo;

  /// Gambar di bagian teratas kepala, setinggi [coverHeight] di bawah status
  /// bar, dan memudar ke biru malam ([ybNightFade]). [child] digambar di
  /// atasnya, jadi beri jarak sendiri di dalamnya.
  final Widget? cover;
  final double coverHeight;

  /// Pengganti lembar melengkung di bawah kepala.
  final Widget? foot;

  /// Penanda kartu yang membesar menjadi kepala ini (lihat [YbShared]).
  final String? tag;

  /// Membungkus seluruh kepala, kalau geraknya digambar sendiri
  /// ([YbShared.custom]).
  final Widget Function(Widget header)? wrap;

  static const radius = 28.0;

  /// Jarak isi kepala dari status bar. Bilah ringkas layar dorongan muncul
  /// setelah jarak ini habis tergulir ([YbCollapsingTitle.threshold]).
  static const topGap = 8.0;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final content = Padding(
      padding: padding.copyWith(
        top: padding.top + top,
        // Ruang untuk lembar melengkungnya.
        bottom: padding.bottom + (foot == null ? radius : 0),
      ),
      child: child,
    );
    final header = YbShared(
      tag: tag,
      back: ColoredBox(
        color: YbColors.night,
        // Garis lapangan hanya di kepala polos. Di atas foto hampir tidak
        // terlihat.
        child: cover != null || photo != null
            ? null
            : const CustomPaint(painter: _CourtPainter(bottomInset: 0)),
      ),
      // Berdiri sendiri untuk pembaca layar, supaya teks kepala tidak ikut
      // terbaca sebagai nama tombol gambarnya.
      picture: cover != null
          ? Semantics(container: true, child: cover)
          : photo != null
          ? ExcludeSemantics(
              child: YbPhoto(
                path: photo,
                fallback: ColoredBox(color: YbColors.night),
              ),
            )
          : null,
      pictureHeight: cover == null ? null : coverHeight + top,
      shades: cover != null
          ? [ybNightFade()]
          : photo != null
          ? ybNightVeil(0.55)
          : const [],
      over: foot == null
          ? content
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [content, foot!],
            ),
      sheet: foot == null ? const YbSheetEdge() : null,
    );
    // Lapisan sendiri: saat halaman digulir cukup digeser, tidak digambar
    // ulang.
    return RepaintBoundary(
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: ybOverlay(lightStatus: true, lightNav: YbColors.isDark),
        child: wrap?.call(header) ?? header,
      ),
    );
  }
}

/// Tepi atas lembar halaman yang melengkung, menutup bagian bawah kepala.
class YbSheetEdge extends StatelessWidget {
  const YbSheetEdge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    height: YbSheetHeader.radius,
    decoration: BoxDecoration(
      color: YbColors.bg,
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(YbSheetHeader.radius),
      ),
      // Tinggi kepala sering pecahan piksel; tanpa ini ada garis gelap tipis
      // di batasnya dengan isi halaman.
      boxShadow: [BoxShadow(color: YbColors.bg, offset: const Offset(0, 1))],
    ),
  );
}

/// Pengganti [YbSheetEdge] di atas isi yang memenuhi lebar layar, misalnya
/// peta: hanya kedua sudutnya yang digambar, isinya tidak perlu dipotong.
class YbSheetCorners extends StatelessWidget {
  const YbSheetCorners({super.key});

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: CustomPaint(
      size: Size.fromHeight(YbSheetHeader.radius),
      painter: _SheetCornersPainter(),
    ),
  );
}

class _SheetCornersPainter extends CustomPainter {
  const _SheetCornersPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const r = Radius.circular(YbSheetHeader.radius);
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(r.x, 0)
        ..arcToPoint(Offset(0, r.y), radius: r, clockwise: false)
        ..close()
        ..moveTo(size.width, 0)
        ..lineTo(size.width - r.x, 0)
        ..arcToPoint(Offset(size.width, r.y), radius: r)
        ..close(),
      Paint()..color = YbColors.night,
    );
  }

  @override
  bool shouldRepaint(_SheetCornersPainter old) => false;
}

/// Tombol ikon bulat transparan di atas latar biru malam.
class YbNightIconButton extends StatelessWidget {
  const YbNightIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white.withValues(alpha: 0.12),
      fixedSize: const Size(44, 44),
    ),
    icon: Icon(icon, size: 22, color: YbColors.onNight),
  );
}

/// Chip pintasan biru di tepi busur hero (Main malam, Akhir pekan, Pemula).
class YbHeroChip extends StatelessWidget {
  const YbHeroChip({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: YbBrand.nightRaised,
        elevation: 4,
        shadowColor: YbPalette.light.night.withValues(alpha: 0.5),
        shape: StadiumBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: ybMinTap),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: YbColors.accent),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: YbText.body(
                      size: 13,
                      weight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NightBackButton extends StatelessWidget {
  const _NightBackButton(this.onBack);

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => YbNightIconButton(
    icon: ybBackIcon,
    tooltip: 'Kembali',
    onPressed: onBack ?? () => Navigator.of(context).maybePop(),
  );
}

/// Baris teratas kepala biru malam di layar dorongan: tombol kembali, judul
/// di tengah layar, dan satu aksi di kanan.
class YbNightBar extends StatelessWidget {
  const YbNightBar({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
  });

  final String title;

  /// Pengganti aksi kembali bawaan (`maybePop`).
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: math.max(48, MediaQuery.textScalerOf(context).scale(20) * 1.4 + 4),
    child: NavigationToolbar(
      leading: Center(widthFactor: 1, child: _NightBackButton(onBack)),
      middle: Semantics(
        header: true,
        child: YbFitText(
          title,
          style: YbText.display(size: 20, color: YbColors.onNight),
          minSize: 17,
        ),
      ),
      trailing: trailing == null
          ? null
          : ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 140),
              child: trailing!,
            ),
      middleSpacing: 8,
    ),
  );
}

/// Kepala biru malam untuk layar tab dan layar dorongan (Final Design V5).
///
/// [back] `true`: tombol kembali bulat dan judul 22, untuk layar tujuan
/// (Iuran sesi, Detail member). [back] `false`: judul besar miring seperti
/// "Cari PB", untuk layar tab (Member, Jadwal, Iuran).
class YbNightHeader extends StatelessWidget {
  const YbNightHeader({
    super.key,
    required this.title,
    this.back = true,
    this.onBack,
    this.trailing,
    this.bottom,
    this.large = false,
    this.photo,
    this.tag,
  });

  final String title;
  final bool back;

  /// Lihat [YbSheetHeader.tag]. Judul [large] ikut berpindah dari kartunya.
  final String? tag;

  /// Judul besar di bawah tombol kembali, untuk halaman yang judulnya nama
  /// sesuatu (misalnya nama PB) dan bisa panjang.
  final bool large;

  /// Lihat [YbSheetHeader.photo].
  final String? photo;

  /// Pengganti aksi kembali bawaan (`maybePop`, jadi [DiscardGuard] tetap bertanya), misalnya untuk kembali
  /// ke langkah sebelumnya di layar yang sama.
  final VoidCallback? onBack;
  final Widget? trailing;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    return YbSheetHeader(
      tag: tag,
      photo: photo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (large) ...[
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [_NightBackButton(onBack), ?trailing],
              ),
            ),
            const SizedBox(height: 14),
            Semantics(
              header: true,
              child: Align(
                alignment: Alignment.centerLeft,
                child: YbSharedMark(
                  child: YbFitText(
                    title,
                    style: YbText.hero(size: 28, color: YbColors.onNight),
                    minSize: 20,
                    maxLines: 3,
                  ),
                ),
              ),
            ),
          ] else if (back)
            YbNightBar(title: title, onBack: onBack, trailing: trailing)
          else
            Row(
              children: [
                Expanded(
                  // Tinggi minimal: judul semua tab sejajar, ada tombol di
                  // sampingnya atau tidak.
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    alignment: Alignment.centerLeft,
                    child: Semantics(
                      header: true,
                      child: YbFitText(
                        title,
                        style: YbText.hero(size: 32, color: YbColors.onNight),
                        minSize: 22,
                        maxLines: 2,
                      ),
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 12),
                  // Lebar dibatasi, bukan Flexible: Flexible membagi ruang
                  // sama rata dengan judul sehingga tombol tidak menempel ke
                  // kanan.
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: trailing!,
                  ),
                ],
              ],
            ),
          if (bottom != null) ...[
            SizedBox(height: large ? 4 : 12),
            DefaultTextStyle.merge(
              style: YbText.body(
                size: 14,
                color: YbColors.onNight.withValues(alpha: 0.75),
              ),
              // Judul layar dorongan ada di tengah, jadi kalimatnya juga.
              textAlign: back && !large ? TextAlign.center : TextAlign.start,
              child: bottom!,
            ),
          ],
        ],
      ),
    );
  }
}

/// Pilihan segmen di atas kepala halaman biru malam.
class YbNightSegmented<T> extends StatelessWidget {
  const YbNightSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _track);

  Widget _track(BuildContext context, BoxConstraints box) {
    // Layar sempit: hurufnya mengecil bersama, bukan terpotong. Jalur 8,
    // jarak dalam tiap pilihan 12.
    final size = ybFitSize(
      context,
      [for (final o in options) o.$2],
      YbText.body(size: 13, weight: FontWeight.w700),
      (box.maxWidth - 8) / options.length - 12,
      min: 11,
    );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(YbRadius.pill),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          for (final (value, label) in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == selected,
                label: label,
                excludeSemantics: true,
                onTap: () => onChanged(value),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(value),
                  child: AnimatedContainer(
                    duration: YbMotion.of(
                      context,
                      const Duration(milliseconds: 180),
                    ),
                    constraints: BoxConstraints(minHeight: ybMinTap),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: value == selected
                          ? YbColors.accent
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(YbRadius.pill),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        label,
                        style: YbText.body(
                          size: size,
                          weight: value == selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: value == selected
                              ? YbColors.onAccent
                              : YbColors.onNight,
                        ),
                        textScaler: TextScaler.noScaling,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tombol pil terang di kepala biru malam, misalnya "+ Tambah".
class YbNightPill extends StatelessWidget {
  const YbNightPill({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: YbColors.onNight,
      foregroundColor: YbColors.night,
      minimumSize: const Size(44, 44),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      shape: const StadiumBorder(),
    ),
    icon: Icon(icon, size: 20),
    label: YbFitLabel(
      label,
      style: YbText.body(
        size: 15,
        weight: FontWeight.w600,
        color: YbColors.night,
      ),
    ),
  );
}

/// Kepala biru malam di atas isi halaman. Jarak status bar sudah dipakai
/// kepala, jadi `SafeArea` di dalam [body] tidak menambah jarak atas lagi.
///
/// Kepala ikut tergulir bersama isi (NestedScrollView), lalu bilah judul
/// ringkas berkaca buram muncul di atas, sama seperti layar tab. Daftar di
/// [body] memakai PrimaryScrollController (jangan beri `controller` sendiri)
/// supaya gulirannya tersambung dengan kepala.
class YbNightLayout extends StatefulWidget {
  const YbNightLayout({super.key, required this.header, required this.body});

  final YbNightHeader header;
  final Widget body;

  @override
  State<YbNightLayout> createState() => _YbNightLayoutState();
}

class _YbNightLayoutState extends State<YbNightLayout> {
  final _outer = ScrollController();
  final _body = FocusNode(canRequestFocus: false, skipTraversal: true);

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    _body.dispose();
    _outer.dispose();
    super.dispose();
  }

  /// Di NestedScrollView, gulir beranimasi pada daftar di dalam tidak jalan
  /// selama kepala masih terbuka. Kepala ditutup dulu saat kolom isian di
  /// layar ini aktif, supaya kolom tetap digulir ke atas papan ketik.
  void _onFocus() {
    if (!_body.hasFocus || !_outer.hasClients) return;
    // Hanya untuk kolom teks, bukan fokus lain (misalnya saat layar dibuka).
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null ||
        focusContext.findAncestorWidgetOfExactType<EditableText>() == null) {
      return;
    }
    final p = _outer.position;
    if (p.pixels < p.maxScrollExtent) _outer.jumpTo(p.maxScrollExtent);
  }

  @override
  Widget build(BuildContext context) => YbCollapsingTitle(
    title: widget.header.title,
    back: widget.header.back,
    onBack: widget.header.onBack,
    child: NestedScrollView(
      controller: _outer,
      headerSliverBuilder: (_, _) => [SliverToBoxAdapter(child: widget.header)],
      body: Focus(
        focusNode: _body,
        child: MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: widget.body,
        ),
      ),
    ),
  );
}

/// Aksi teks di kanan kepala biru malam, misalnya "Simpan" atau "Lihat".
class YbNightTextButton extends StatelessWidget {
  const YbNightTextButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;

  /// Null: tombol nonaktif, tulisannya meredup.
  final VoidCallback? onPressed;

  @override
  // Tombol kapsul seperti tombol bilah navigasi iOS ("Edit"): latar sedikit
  // terang dengan garis tepi putih, jadi terlihat jelas di atas biru malam.
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: YbColors.onNight,
      disabledForegroundColor: YbColors.onNight.withValues(alpha: 0.6),
      backgroundColor: Colors.white.withValues(alpha: 0.16),
      disabledBackgroundColor: Colors.white.withValues(alpha: 0.08),
      // Gaya huruf dipasang di sini, bukan di Text: warna bawaan YbText gelap
      // dan akan menimpa warna tulisan tombol.
      textStyle: YbText.body(size: 16, weight: FontWeight.w600),
      minimumSize: const Size(64, 40),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      shape: StadiumBorder(
        side: BorderSide(
          color: Colors.white.withValues(alpha: onPressed == null ? 0.24 : 0.5),
        ),
      ),
    ),
    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}

/// Diberi tahu saat tab yang sedang aktif ditekan lagi: halamannya kembali ke
/// atas.
final ybTabReselected = YbSignal();

class YbSignal extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// Judul besar gaya iOS: judul besar ikut tergulir bersama isi, lalu bilah
/// judul ringkas di atas muncul pelan-pelan setelah judul besar lewat.
/// [child] adalah isi halaman yang bisa digulir (gulirannya dibaca lewat
/// notifikasi, jadi tidak perlu ScrollController).
///
/// Bilahnya kaca buram ([YbGlass]): isi yang tergulir tetap samar terlihat di
/// baliknya. Dengan [back], bilah ringkas juga berisi tombol kembali.
class YbCollapsingTitle extends StatefulWidget {
  const YbCollapsingTitle({
    super.key,
    required this.title,
    required this.child,
    this.darkTop = false,
    double? threshold,
    this.back = false,
    this.onBack,
  }) : threshold = threshold ?? (back ? YbSheetHeader.topGap : 56);

  final String title;
  final Widget child;

  /// Tampilkan tombol kembali di bilah ringkas (layar dorongan).
  final bool back;

  /// Pengganti aksi kembali bawaan (`maybePop`, jadi [DiscardGuard] tetap bertanya).
  final VoidCallback? onBack;

  /// Jarak gulir sampai bilah ringkas mulai tampil. Bawaannya 56, yaitu setelah
  /// judul besar lewat. Dengan [back], bilah muncul sebelum tombol kembali di
  /// kepala layar menyentuh status bar, supaya selalu ada tombol kembali yang
  /// bisa ditekan di posisi gulir mana pun.
  final double threshold;

  /// Bagian atas isinya gelap (misalnya foto) sehingga ikon status bar harus
  /// putih sampai bilah ringkas tampil. Kepala layar seperti `YbSheetHeader`
  /// sudah mengatur ikonnya sendiri.
  final bool darkTop;

  @override
  State<YbCollapsingTitle> createState() => _YbCollapsingTitleState();
}

class _YbCollapsingTitleState extends State<YbCollapsingTitle>
    with WidgetsBindingObserver {
  bool _compact = false;

  /// Posisi gulir halaman ini, dicatat saat pertama digulir.
  ScrollPosition? _position;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ybTabReselected.addListener(_toTop);
  }

  @override
  void dispose() {
    ybTabReselected.removeListener(_toTop);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// iOS: menekan bilah status menggulir ke atas.
  @override
  void handleStatusBarTap() => _toTop();

  void _toTop() {
    final position = _position;
    // Hanya halaman yang sedang terlihat: bukan tab lain, bukan halaman yang
    // tertutup halaman lain.
    if (position == null ||
        !position.hasContentDimensions ||
        position.pixels <= 0 ||
        !TickerMode.valuesOf(context).enabled ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(0);
    } else {
      position.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final source = n.context;
    if (source != null) _position = Scrollable.maybeOf(source)?.position;
    // Isi yang hanya bisa digulir kurang dari ambang dianggap lewat begitu
    // tergulir habis.
    final m = n.metrics;
    final compact =
        m.pixels > widget.threshold ||
        (m.maxScrollExtent > 0 &&
            m.maxScrollExtent < widget.threshold &&
            m.pixels >= m.maxScrollExtent);
    if (compact == _compact) return false;
    // Isi yang memendek (misalnya pindah ke halaman daftar yang lebih
    // pendek) memicu gulir saat tata letak; setState baru boleh setelahnya.
    final phase = SchedulerBinding.instance.schedulerPhase;
    if (phase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && _compact != compact) setState(() => _compact = compact);
      });
    } else {
      setState(() => _compact = compact);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    // Ikon status bar gelap di latar terang, putih di atas latar gelap.
    final style = ybOverlay(
      lightStatus: YbColors.isDark || (widget.darkTop && !_compact),
      lightNav: YbColors.isDark,
    );
    // Tinggi bilah mengikuti ukuran teks HP.
    final height = math.max(
      ybIos ? 44.0 : 56.0,
      MediaQuery.textScalerOf(context).scale(17) * 1.4 + 8,
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: style,
      child: Stack(
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: YbBehindBars(
              top: _compact ? top + height : 0,
              child: widget.child,
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            // Bilah hanya berisi judul, jadi sentuhan diteruskan ke isi di
            // bawahnya. Tombol kembali dipasang terpisah di atasnya.
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _compact ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: ExcludeSemantics(
                  excluding: !_compact,
                  // Kepala biru malam bisa masih ada di balik bilah ini dan
                  // meminta ikon jam putih, jadi bilah mengatur ikonnya
                  // sendiri.
                  child: AnnotatedRegion<SystemUiOverlayStyle>(
                    value: style,
                    child: YbGlass.blurred(
                      child: Container(
                        height: top + height,
                        // Judul di tengah di kedua platform. Jarak 68 di kedua
                        // sisi: tempat tombol kembali, dan supaya tetap simetris.
                        padding: EdgeInsets.fromLTRB(68, top, 68, 0),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          // Tembus pandang seperti bilah navigasi iOS: isi di
                          // bawahnya samar terlihat.
                          color: YbGlass.fill,
                          border: Border(
                            bottom: BorderSide(color: YbGlass.edge, width: 0.5),
                          ),
                        ),
                        // Teks hanya dibangun saat bilah tampil, supaya judul
                        // tidak terbaca dua kali.
                        // RichText, bukan Text: judul ini salinan judul besar,
                        // jadi pencarian teks (find.text) tetap menemukan satu
                        // judul saja, yaitu judul besar beserta tombolnya.
                        child: !_compact
                            ? null
                            : LayoutBuilder(
                                builder: (context, box) {
                                  final style = YbText.body(
                                    size: 17,
                                    weight: FontWeight.w600,
                                    height: 1.15,
                                  );
                                  // Mengecil dulu, baru turun ke baris kedua.
                                  return RichText(
                                    maxLines: 2,
                                    textAlign: TextAlign.center,
                                    overflow: TextOverflow.ellipsis,
                                    text: TextSpan(
                                      text: widget.title,
                                      style: style.copyWith(
                                        fontSize: ybFitSize(
                                          context,
                                          [widget.title],
                                          style,
                                          box.maxWidth,
                                          min: 14,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.back && _compact)
            Positioned(
              left: 4,
              top: top,
              height: height,
              child: IconButton(
                tooltip: 'Kembali',
                onPressed:
                    widget.onBack ?? () => Navigator.of(context).maybePop(),
                icon: Icon(
                  ybBackIcon,
                  size: ybIos ? 26 : 24,
                  color: ybIos ? YbColors.primary : YbColors.ink,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Ilustrasi garis raket badminton miring dengan kok di dekatnya, untuk
/// kartu sorotan ([YbDepth.pop]). Hanya hiasan, tidak dibacakan.
class YbRacketArt extends StatelessWidget {
  const YbRacketArt({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(child: CustomPaint(painter: _RacketArt(color)));
  }
}

class _RacketArt extends CustomPainter {
  const _RacketArt(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final strings = Paint()
      ..color = color.withValues(alpha: 0.14)
      ..strokeWidth = 1;

    // Kepala raket: elips miring.
    canvas.save();
    canvas.translate(w * 0.62, h * 0.38);
    canvas.rotate(0.5);
    final head = Rect.fromCenter(
      center: Offset.zero,
      width: w * 0.62,
      height: h * 0.62,
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(head));
    for (var x = head.left; x < head.right; x += 9) {
      canvas.drawLine(Offset(x, head.top), Offset(x, head.bottom), strings);
    }
    for (var y = head.top; y < head.bottom; y += 9) {
      canvas.drawLine(Offset(head.left, y), Offset(head.right, y), strings);
    }
    canvas.restore();
    canvas.drawOval(head, stroke);
    // Leher dan gagang.
    canvas.drawLine(
      Offset(0, head.bottom),
      Offset(0, head.bottom + h * 0.5),
      stroke..strokeWidth = 4,
    );
    canvas.restore();

    // Kok: gabus bulat dan kerucut bulu.
    final shuttle = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final base = Offset(w * 0.12, h * 0.2);
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(-0.6);
    canvas.drawCircle(Offset.zero, 6, Paint()..color = color);
    final cone = Path()
      ..moveTo(-5, -4)
      ..lineTo(-12, -26)
      ..lineTo(12, -26)
      ..lineTo(5, -4);
    canvas.drawPath(cone, shuttle);
    canvas.drawLine(const Offset(-9, -17), const Offset(9, -17), shuttle);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RacketArt old) => old.color != color;
}
