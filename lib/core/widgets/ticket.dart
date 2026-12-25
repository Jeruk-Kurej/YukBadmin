import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Tiket YukBadmin: potongan di kiri, garis sobekan, lalu badan tiket. Induk
/// gaya semua kartu bergaya cetakan di app (lihat docs/DESIGN.md).
class YbTicket extends StatelessWidget {
  const YbTicket({
    super.key,
    required this.stubWidth,
    required this.stub,
    required this.body,
    this.onTap,
    this.fill,
    this.dashColor,
    this.edge,
    this.pop = true,
  });

  final double stubWidth;
  final Widget stub;
  final Widget body;
  final VoidCallback? onTap;

  /// Warna dasar tiket; bawaannya biru malam.
  final Color? fill;

  /// Garis tepi, untuk tiket yang warnanya mirip latar.
  final Color? edge;

  /// Warna garis sobekan.
  final Color? dashColor;

  /// Bayangan padat. Dimatikan kalau di layar yang sama ada sorotan lain yang
  /// lebih penting.
  final bool pop;

  static const _notch = 18.0;

  /// Sudut badan tiket tanpa potongannya, untuk badan yang membesar menjadi
  /// kepala halaman.
  static const bodyRadius = BorderRadius.horizontal(
    left: Radius.circular(_notch / 2),
    right: Radius.circular(YbRadius.lg),
  );

  @override
  Widget build(BuildContext context) {
    final shape = _TicketShape(stub: stubWidth, notch: _notch);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        customBorder: shape,
        child: Stack(
          children: [
            // Bayangan padat bergaya stiker.
            if (pop)
              Positioned.fill(
                child: ExcludeSemantics(
                  child: CustomPaint(
                    painter: _TicketShadow(shape, YbDepth.popEdge),
                  ),
                ),
              ),
            // Lubang tiket dipotong langsung dari bentuk kartu, jadi tepinya
            // rapi.
            DecoratedBox(
              decoration: ShapeDecoration(
                color: fill ?? YbColors.night,
                shape: shape,
              ),
              child: ClipPath(
                clipper: ShapeBorderClipper(shape: shape),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: stubWidth, child: stub),
                      Expanded(child: body),
                    ],
                  ),
                ),
              ),
            ),
            if (edge != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      shape: _TicketShape(
                        stub: stubWidth,
                        notch: _notch,
                        edge: edge,
                      ),
                    ),
                  ),
                ),
              ),
            // Garis sobekan di antara potongan dan badan tiket.
            Positioned(
              left: stubWidth - 1,
              top: _notch / 2 + 6,
              bottom: _notch / 2 + 6,
              child: ExcludeSemantics(
                child: CustomPaint(
                  size: const Size(2, double.infinity),
                  painter: _Dashes(
                    dashColor ?? YbColors.night.withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bingkai limau tercetak di dalam badan tiket, seperti tiket pertandingan.
class TicketPrintFrame extends StatelessWidget {
  const TicketPrintFrame({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(YbRadius.sm),
          border: Border.all(
            color: color ?? YbColors.accent.withValues(alpha: 0.6),
          ),
        ),
      ),
    ),
  );
}

/// Bentuk tiket: persegi panjang membulat dengan dua lekukan setengah
/// lingkaran di tepi atas dan bawah, tepat di garis sobekan.
class _TicketShape extends ShapeBorder {
  const _TicketShape({required this.stub, required this.notch, this.edge});

  /// Garis tepi, digambar di atas isi tiket.
  final Color? edge;

  final double stub;
  final double notch;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  static Path _card(Rect rect) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(YbRadius.lg)),
    );

  Path _holes(Rect rect) {
    final x = rect.left + stub;
    final r = notch / 2;
    return Path()
      ..addOval(Rect.fromCircle(center: Offset(x, rect.top), radius: r))
      ..addOval(Rect.fromCircle(center: Offset(x, rect.bottom), radius: r));
  }

  /// Ditelusuri langsung sepanjang tepinya. Memotong satu bentuk dengan bentuk
  /// lain (`Path.combine`) jauh lebih berat, dan tiap tiket memerlukannya
  /// beberapa kali.
  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    const corner = Radius.circular(YbRadius.lg);
    final hole = Radius.circular(notch / 2);
    final x = rect.left + stub;
    final Rect(:left, :top, :right, :bottom) = rect;
    return Path()
      ..moveTo(left + corner.x, top)
      ..lineTo(x - hole.x, top)
      ..arcToPoint(Offset(x + hole.x, top), radius: hole, clockwise: false)
      ..lineTo(right - corner.x, top)
      ..arcToPoint(Offset(right, top + corner.y), radius: corner)
      ..lineTo(right, bottom - corner.y)
      ..arcToPoint(Offset(right - corner.x, bottom), radius: corner)
      ..lineTo(x + hole.x, bottom)
      ..arcToPoint(Offset(x - hole.x, bottom), radius: hole, clockwise: false)
      ..lineTo(left + corner.x, bottom)
      ..arcToPoint(Offset(left, bottom - corner.y), radius: corner)
      ..lineTo(left, top + corner.y)
      ..arcToPoint(Offset(left + corner.x, top), radius: corner)
      ..close();
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final color = edge;
    if (color == null) return;
    canvas.drawPath(
      getOuterPath(rect.deflate(0.75)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = color,
    );
  }

  @override
  ShapeBorder scale(double t) =>
      _TicketShape(stub: stub * t, notch: notch * t, edge: edge);
}

/// Bayangan padat tiket. Lubang tiketnya ikut dipotong dari bayangan, jadi yang
/// terlihat lewat lubang selalu latar halaman, bukan bayangannya.
class _TicketShadow extends CustomPainter {
  const _TicketShadow(this.shape, this.color);

  final _TicketShape shape;
  final Color color;

  /// Bentuk yang sudah dihitung. Tiket di satu daftar biasanya seukuran.
  static final _made = <(Size, double, double), Path>{};

  Path _path(Size size) {
    final rect = Offset.zero & size;
    final moved = rect.shift(const Offset(3, 5));
    return Path.combine(
      PathOperation.difference,
      _TicketShape._card(moved),
      shape._holes(rect)..addPath(shape._holes(moved), Offset.zero),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (_made.length > 40) _made.clear();
    final path = _made[(size, shape.stub, shape.notch)] ??= _path(size);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TicketShadow old) =>
      old.color != color ||
      old.shape.stub != shape.stub ||
      old.shape.notch != shape.notch;
}

class _Dashes extends CustomPainter {
  const _Dashes(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    for (var y = 0.0; y < size.height; y += 8) {
      canvas.drawLine(
        Offset(1, y),
        Offset(1, (y + 4).clamp(0, size.height)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}
