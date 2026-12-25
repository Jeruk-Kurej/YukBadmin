import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../app/platform.dart' show ybIos;

/// Kartu yang membesar menjadi kepala halaman yang dibukanya, dan mengecil lagi
/// ke tempatnya saat kembali. Pasang [YbShared] dengan penanda yang sama di
/// kartu dan di halamannya.

/// Memberi kartu penanda yang tidak dipakai kartu lain, supaya yang membesar
/// selalu kartu yang ditekan. Satu PB atau artikel bisa tampil di beberapa
/// tempat sekaligus: salinannya di carousel, atau di tab lain yang masih
/// terbuka. Teruskan penandanya lewat `extra` saat membuka halamannya.
class YbSharedSource extends StatefulWidget {
  const YbSharedSource({super.key, required this.builder, this.tag});

  final Widget Function(BuildContext context, String tag) builder;

  /// Penanda yang sudah ada, untuk halaman yang juga dibuka dari kartu.
  final String? tag;

  @override
  State<YbSharedSource> createState() => _YbSharedSourceState();
}

class _YbSharedSourceState extends State<YbSharedSource> {
  static var _last = 0;
  late final _tag = widget.tag ?? 'kartu-${++_last}';

  @override
  Widget build(BuildContext context) => widget.builder(context, _tag);
}

/// Halaman yang sebagian isinya lewat di balik bilah, misalnya judul ringkas
/// di atas atau tab bar di bawah. Kartu yang sedang terpotong bilah itu tetap
/// terpotong di sana saat mulai membesar dan saat kembali, jadi tidak sempat
/// menimpa bilahnya.
class YbBehindBars extends StatelessWidget {
  const YbBehindBars({
    super.key,
    this.top = 0,
    this.bottom = 0,
    required this.child,
  });

  /// Tinggi bilahnya, dihitung dari tepi [child].
  final double top;
  final double bottom;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;

  /// Bagian atas dan bawah [card] yang ada di balik bilah.
  static (double, double) _of(BuildContext card) {
    final box = card.findRenderObject()! as RenderBox;
    var (top, bottom) = (0.0, 0.0);
    card.visitAncestorElements((e) {
      if (e.widget case final YbBehindBars page) {
        final all = e.findRenderObject()! as RenderBox;
        final y = MatrixUtils.transformPoint(
          box.getTransformTo(all),
          Offset.zero,
        ).dy;
        top = math.max(top, page.top - y);
        bottom = math.max(
          bottom,
          y + box.size.height - (all.size.height - page.bottom),
        );
      }
      return true;
    });
    return (top, bottom);
  }
}

/// Potongan [YbBehindBars]. Hanya di dekat kartunya; begitu menjauh, seluruhnya
/// sudah terlihat.
class _Uncover extends CustomClipper<Rect> {
  const _Uncover(this.progress, this.hidden) : super(reclip: progress);

  final Animation<double> progress;
  final (double, double) hidden;

  @override
  Rect getClip(Size size) {
    final left = (1 - progress.value * 2).clamp(0.0, 1.0);
    return Rect.fromLTRB(
      0,
      hidden.$1 * left,
      size.width,
      size.height - hidden.$2 * left,
    );
  }

  @override
  bool shouldReclip(_Uncover old) => old.hidden != hidden;
}

/// Satu ujung perpindahan: gambar, gradasi gelapnya, lalu tulisan di atasnya.
/// Selama berpindah, gambarnya membesar dengan sudut dan gradasi yang berganti
/// pelan, tulisan kartu memudar, dan tulisan halaman muncul. Tanpa [tag], atau
/// saat HP memakai "kurangi gerakan", isinya tampil biasa.
class YbShared extends StatelessWidget {
  const YbShared({
    super.key,
    required this.tag,
    this.picture,
    this.pictureHeight,
    this.shades = const [],
    this.over,
    this.sheet,
    this.above,
    this.back,
    this.radius = BorderRadius.zero,
    this.edge = BorderSide.none,
    this.child,
  }) : flight = null;

  /// Bentuk yang geraknya digambar sendiri lewat [flight]. Cukup diisi di
  /// halamannya; di kartu [flight] boleh kosong.
  const YbShared.custom({
    super.key,
    required this.tag,
    required Widget this.child,
    this.flight,
  }) : picture = null,
       pictureHeight = null,
       shades = const [],
       over = null,
       sheet = null,
       above = null,
       back = null,
       radius = BorderRadius.zero,
       edge = BorderSide.none;

  final String? tag;
  final Widget? picture;

  /// Tinggi gambar dari atas. Null berarti memenuhi seluruh tempatnya.
  final double? pictureHeight;

  /// Gradasi di atas gambar.
  final List<BoxDecoration> shades;

  /// Tulisan di atas gambar. Ukurannya menentukan tinggi seluruhnya.
  final Widget? over;

  /// Lembar halaman yang menutup tepi bawah gambar. Naik dari bawah selama
  /// kartunya membesar.
  final Widget? sheet;

  /// Hanya digambar selama berpindah: yang di halaman terletak di atas gambar
  /// tetapi bukan bagian [over], misalnya tombol kembali. Tanpa ini tombolnya
  /// tertutup gambar lalu muncul mendadak.
  final Widget? above;

  /// Latar di belakang gambar.
  final Widget? back;

  /// Sudut dan garis tepi tempat ini. Digambar tempatnya sendiri saat diam;
  /// di sini supaya keduanya tidak berubah mendadak selama berpindah.
  final BorderRadius radius;
  final BorderSide edge;

  /// Isi yang tampil saat diam, kalau bukan susunan [picture], [shades], dan
  /// [over] (misalnya carousel foto).
  final Widget? child;

  /// Dibuat sekali di awal tiap perpindahan. Letak di [YbFlight] hanya bisa
  /// dibaca saat itu juga.
  final Widget Function(YbFlight flight)? flight;

  Widget _still() {
    if (child != null) return child!;
    final height = pictureHeight;
    // Gambar dan latarnya berhenti sedikit di atas tepi bawah lembar. Tinggi
    // kepala sering pecahan piksel; tanpa ini ada garis gelap tipis di
    // batasnya dengan isi halaman.
    final under = sheet == null ? 0.0 : 1.0;
    return Stack(
      // Tingginya mengikuti tulisan, atau mengikuti tempatnya kalau sudah pasti.
      fit: over == null ? StackFit.expand : StackFit.passthrough,
      children: [
        if (back != null) Positioned.fill(bottom: under, child: back!),
        if (picture != null)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            bottom: height == null ? under : null,
            height: height,
            child: YbShaded(
              shades: shades,
              spill: height == null ? 0 : 1,
              child: picture!,
            ),
          ),
        ?over,
        if (sheet != null)
          Positioned(left: 0, right: 0, bottom: 0, child: sheet!),
      ],
    );
  }

  static Widget _fly(
    BuildContext _,
    Animation<double> progress,
    HeroFlightDirection direction,
    BuildContext from,
    BuildContext to,
  ) {
    final push = direction == HeroFlightDirection.push;
    final flight = YbFlight._(
      progress,
      card: YbFlightEnd._(push ? from : to),
      page: YbFlightEnd._(push ? to : from),
    );
    final custom = flight.page._widget.flight;
    return YbFlying._(
      progress,
      hidden: YbBehindBars._of(push ? from : to),
      child: custom?.call(flight) ?? _PictureFlight(flight),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tag = this.tag;
    if (tag == null || MediaQuery.disableAnimationsOf(context)) return _still();
    return Hero(
      tag: tag,
      // iOS: ikut jari saat halamannya digeser dari tepi kiri.
      transitionOnUserGestures: ybIos,
      // Lurus, supaya letak di dalamnya bisa dihitung sejalan.
      createRectTween: (begin, end) => RectTween(begin: begin, end: end),
      flightShuttleBuilder: _fly,
      child: _still(),
    );
  }
}

/// Yang sedang berpindah, digambar di atas kedua halamannya.
class YbFlying extends StatelessWidget {
  const YbFlying._(this._progress, {required this.hidden, required this.child});

  final Animation<double> _progress;

  /// Bagian atas dan bawah kartunya yang ada di balik bilah.
  final (double, double) hidden;
  final Widget child;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRect(
      clipper: _Uncover(_progress, hidden),
      clipBehavior: hidden == const (0.0, 0.0) ? Clip.none : Clip.hardEdge,
      child: Material(type: MaterialType.transparency, child: child),
    ),
  );
}

/// Gambar dengan gradasi di atasnya. [spill] melebihkan gradasinya sedikit ke
/// bawah, supaya tepi bawah gambar yang memudar ke warna latar tidak terlihat
/// sebagai garis tipis.
class YbShaded extends StatelessWidget {
  const YbShaded({
    super.key,
    required this.shades,
    required this.child,
    this.spill = 0,
  });

  final List<BoxDecoration> shades;
  final Widget child;
  final double spill;

  @override
  Widget build(BuildContext context) => shades.isEmpty
      ? child
      : Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            child,
            for (final s in shades)
              Positioned.fill(
                bottom: -spill,
                // Gradasi tidak boleh menahan sentuhan ke gambarnya.
                child: IgnorePointer(child: DecoratedBox(decoration: s)),
              ),
          ],
        );
}

/// Satu warna rata untuk [YbShared.shades]. Berupa gradasi, karena warna biasa
/// tidak bisa beralih pelan ke gradasi.
BoxDecoration ybFlatShade(Color color) =>
    BoxDecoration(gradient: LinearGradient(colors: [color, color]));

/// Tulisan yang ada di kedua ujung, misalnya nama PB. Selama berpindah ia
/// bergerak dan membesar, dan tulisan lain mengikuti letaknya.
class YbSharedMark extends StatelessWidget {
  const YbSharedMark({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_MarkFlies>() == null
      ? child
      : Visibility.maintain(visible: false, child: child);
}

/// Penanda bahwa [YbSharedMark] di dalamnya sedang digambar terpisah.
class _MarkFlies extends InheritedWidget {
  const _MarkFlies({required super.child});

  @override
  bool updateShouldNotify(_MarkFlies old) => false;
}

/// Satu perpindahan. [progress] 0 di kartu dan 1 di halaman, ke arah mana pun.
class YbFlight {
  const YbFlight._(this.progress, {required this.card, required this.page});

  final Animation<double> progress;
  final YbFlightEnd card;
  final YbFlightEnd page;
}

/// Ukuran dan letak isi di satu ujung.
class YbFlightEnd {
  YbFlightEnd._(this._hero)
    : _widget = _hero.findAncestorWidgetOfExactType<YbShared>()!,
      size = (_hero.findRenderObject()! as RenderBox).size;

  final BuildContext _hero;
  final YbShared _widget;
  final Size size;

  /// Widget [T] pertama di dalamnya dan letaknya, atau null kalau tidak ada.
  (T, Rect)? find<T extends Widget>() {
    Element? found;
    void visit(Element e) {
      if (found != null) return;
      if (e.widget is T) {
        found = e;
      } else {
        e.visitChildren(visit);
      }
    }

    (_hero as Element).visitChildren(visit);
    final box = found?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    return (
      found!.widget as T,
      MatrixUtils.transformRect(
        box.getTransformTo(_hero.findRenderObject()),
        Offset.zero & box.size,
      ),
    );
  }
}

/// Seberapa terlihat tulisan kartu dan tulisan halaman: yang lama hilang dulu,
/// baru yang baru muncul, supaya tidak pernah bertumpuk.
double ybCardText(double t) => 1 - (t / 0.3).clamp(0.0, 1.0);
double ybPageText(double t) => ((t - 0.4) / 0.5).clamp(0.0, 1.0);

/// Tulisan yang ditata seperti di tempat asalnya ([size]), lalu digeser dan
/// diperkecil.
class YbFlyingText extends StatelessWidget {
  const YbFlyingText({
    super.key,
    required this.size,
    required this.opacity,
    required this.child,
    this.offset = Offset.zero,
    this.scale = 1,
  });

  final Size size;
  final Offset offset;
  final double scale;
  final double opacity;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned(
    left: offset.dx,
    top: offset.dy,
    width: size.width,
    height: size.height,
    child: Transform.scale(
      scale: scale,
      alignment: Alignment.topLeft,
      // Yang tidak terlihat tidak digambar sama sekali.
      child: Opacity(opacity: opacity, child: child),
    ),
  );
}

class _PictureFlight extends StatelessWidget {
  factory _PictureFlight(YbFlight flight) {
    final a = flight.card.find<YbSharedMark>();
    final b = flight.page.find<YbSharedMark>();
    return _PictureFlight._(
      flight.progress,
      card: flight.card._widget,
      page: flight.page._widget,
      cardSize: flight.card.size,
      pageSize: flight.page.size,
      marks: a == null || b == null ? null : (a, b),
    );
  }

  const _PictureFlight._(
    this.progress, {
    required this.card,
    required this.page,
    required this.cardSize,
    required this.pageSize,
    required this.marks,
  });

  final Animation<double> progress;
  final YbShared card;
  final YbShared page;
  final Size cardSize;
  final Size pageSize;
  final ((YbSharedMark, Rect), (YbSharedMark, Rect))? marks;

  Widget _over(
    Widget? child,
    Size size,
    Offset offset,
    double opacity, {
    double scale = 1,
  }) => child == null || opacity == 0
      ? const SizedBox.shrink()
      : YbFlyingText(
          size: size,
          offset: offset,
          scale: scale,
          opacity: opacity,
          child: marks == null ? child : _MarkFlies(child: child),
        );

  /// Tulisan yang sama di kedua ujung. Kalau bentuknya sama, cukup ditukar di
  /// tengah jalan dan tidak terlihat. Kalau hurufnya beda, yang satu memudar ke
  /// yang lain sambil sedikit ditarik supaya keduanya berimpit. Kalau jumlah
  /// barisnya beda, tidak ditarik.
  Widget _mark(double t) {
    final ((a, from), (b, to)) = marks!;
    final differ = (from.size.aspectRatio / to.size.aspectRatio - 1).abs();
    Widget text(YbSharedMark mark, Size size) => FittedBox(
      fit: differ < 0.4 ? BoxFit.fill : BoxFit.contain,
      alignment: Alignment.topLeft,
      child: SizedBox.fromSize(size: size, child: mark.child),
    );
    if (differ < 0.08 || t <= 0.35 || t >= 0.65) {
      return t < 0.5 ? text(a, from.size) : text(b, to.size);
    }
    final mid = (t - 0.35) / 0.3;
    return Stack(
      fit: StackFit.expand,
      children: [
        Opacity(opacity: 1 - mid, child: text(a, from.size)),
        Opacity(opacity: mid, child: text(b, to.size)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final picture = page.picture ?? card.picture;
    final back = page.back ?? card.back;
    // Kalau hanya satu ujung yang bergambar, gambarnya memudar sebelum
    // tulisan halaman terbaca di atasnya.
    double shown(double t) => card.picture == null
        ? ((t - 0.3) / 0.7).clamp(0, 1)
        : page.picture == null
        ? (1 - t / 0.55).clamp(0, 1)
        : 1;
    final shades = [
      for (var i = 0; i < math.max(card.shades.length, page.shades.length); i++)
        (card.shades.elementAtOrNull(i), page.shades.elementAtOrNull(i)),
    ];
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final t = progress.value;
        final size = Size.lerp(cardSize, pageSize, t)!;
        final height = lerpDouble(
          card.pictureHeight ?? cardSize.height,
          page.pictureHeight ?? pageSize.height,
          t,
        )!;
        final mark = marks == null
            ? null
            : Rect.lerp(marks!.$1.$2, marks!.$2.$2, t)!;
        // Tulisan halaman ikut mengecil selebar kartunya, supaya tidak
        // terpotong di tepi kanan.
        final scale = size.width / pageSize.width;
        Offset from(Rect? place, Size at, [double scale = 1]) => mark == null
            // Tanpa tulisan yang sama, keduanya menempel di tepi bawah.
            ? Offset(0, size.height - at.height * scale)
            : mark.topLeft - place!.topLeft * scale;
        final radius = BorderRadius.lerp(card.radius, page.radius, t)!;
        final edge = BorderSide.lerp(card.edge, page.edge, t);
        // Gambar dan latarnya berhenti sedikit di atas tepi bawah lembar,
        // supaya tidak terlihat sebagai garis tipis di bawahnya.
        final under = page.sheet == null
            ? 0.0
            : card.sheet == null
            ? t
            : 1.0;
        return ClipRRect(
          borderRadius: radius,
          child: Stack(
            children: [
              if (back != null) Positioned.fill(bottom: under, child: back),
              if (picture != null)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: height - (page.pictureHeight == null ? under : 0),
                  child: Opacity(
                    opacity: shown(t),
                    child: YbShaded(
                      spill: page.pictureHeight == null ? 0 : 1,
                      shades: [
                        for (final (a, b) in shades)
                          BoxDecoration.lerp(a, b, t)!,
                      ],
                      child: picture,
                    ),
                  ),
                ),
              _over(
                card.over,
                cardSize,
                from(marks?.$1.$2, cardSize),
                ybCardText(t),
              ),
              _over(
                page.over,
                pageSize,
                from(marks?.$2.$2, pageSize, scale),
                ybPageText(t),
                scale: scale,
              ),
              if (mark != null)
                Positioned.fromRect(rect: mark, child: _mark(t)),
              if (page.sheet != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: FractionalTranslation(
                    translation: Offset(0, card.sheet == null ? 1 - t : 0),
                    child: page.sheet,
                  ),
                ),
              // Paling akhir: tombolnya diam di tempat, sedangkan tulisan di
              // bawahnya masih bergerak.
              _over(
                page.above,
                pageSize,
                Offset.zero,
                ((t - 0.7) / 0.3).clamp(0, 1),
              ),
              if (edge.style != BorderStyle.none)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.fromBorderSide(edge),
                      borderRadius: radius,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
