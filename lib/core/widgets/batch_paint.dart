import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Satu garis lurus untuk [paintLines]. Warnanya berubah dari [from] di [a]
/// menjadi [to] di [b].
typedef YbLine = ({Offset a, Offset b, double width, Color from, Color to});

/// Menggambar banyak garis lurus sekali jalan.
///
/// `drawLine` di dalam putaran berarti satu pekerjaan kartu grafis per garis,
/// dan puluhan garis saja sudah terasa di HP lama. Di sini semuanya jadi satu.
/// Kedua sisi garis memudar tipis supaya tepinya tetap halus.
void paintLines(Canvas canvas, List<YbLine> lines) {
  // Satu garis memakai 8 titik, dan nomor titik hanya sampai 65535.
  const most = 8000;
  for (var start = 0; start < lines.length; start += most) {
    _paint(canvas, lines, start, math.min(start + most, lines.length));
  }
}

void _paint(Canvas canvas, List<YbLine> lines, int start, int end) {
  const soft = 0.25;
  final count = end - start;
  final points = Float32List(count * 16);
  final colors = Int32List(count * 8);
  final corners = Uint16List(count * 18);
  for (var i = 0; i < count; i++) {
    final (:a, :b, :width, :from, :to) = lines[start + i];
    final along = b - a;
    final side = Offset(-along.dy, along.dx) / math.max(along.distance, 0.01);
    // Melintang: tepi luar, tepi dalam, tepi dalam, tepi luar.
    final outer = width / 2 + soft;
    final inner = math.max(0.0, width / 2 - soft);
    final across = [-outer, -inner, inner, outer];
    for (var k = 0; k < 4; k++) {
      final faded = k == 0 || k == 3;
      for (final (n, (at, color)) in [(a, from), (b, to)].indexed) {
        final v = i * 8 + k * 2 + n;
        points[v * 2] = at.dx + side.dx * across[k];
        points[v * 2 + 1] = at.dy + side.dy * across[k];
        colors[v] = (faded ? color.withValues(alpha: 0) : color).toARGB32();
      }
    }
    for (var k = 0; k < 3; k++) {
      final v = i * 8 + k * 2;
      corners.setAll(i * 18 + k * 6, [v, v + 1, v + 2, v + 2, v + 1, v + 3]);
    }
  }
  final vertices = Vertices.raw(
    VertexMode.triangles,
    points,
    colors: colors,
    indices: corners,
  );
  canvas.drawVertices(
    vertices,
    BlendMode.modulate,
    Paint()..color = const Color(0xFFFFFFFF),
  );
  vertices.dispose();
}

/// [path] yang dipotong putus-putus, sebagai satu bentuk. Tiap potongan
/// sepanjang [dash], dan jarak dari awalnya ke awal potongan berikutnya [step].
Path dashedPath(Path path, {required double dash, required double step}) {
  final dashes = Path();
  for (final part in path.computeMetrics()) {
    for (var d = 0.0; d < part.length; d += step) {
      dashes.addPath(part.extractPath(d, d + dash), Offset.zero);
    }
  }
  return dashes;
}

final _dashedBoxes = <(Rect, double, double, double), Path>{};

/// Tepi kotak membulat yang putus-putus. Bentuknya diingat: menghitungnya
/// lagi di tiap bingkai saat halaman digulir terasa di HP lama.
Path dashedBox(
  Rect box, {
  required double radius,
  required double dash,
  required double step,
}) {
  if (_dashedBoxes.length > 24) _dashedBoxes.clear();
  return _dashedBoxes[(box, radius, dash, step)] ??= dashedPath(
    Path()..addRRect(RRect.fromRectAndRadius(box, Radius.circular(radius))),
    dash: dash,
    step: step,
  );
}

/// Anyaman net miring 45° mulai [left] sampai tepi kanan [size]. Warnanya
/// berubah lurus dari [start] di kiri menjadi [end] di kanan.
void paintNet(
  Canvas canvas,
  Size size, {
  required double cell,
  required Color start,
  required Color end,
  double left = 0,
}) {
  final h = size.height;
  final wide = size.width - left;
  if (wide <= 0 || h <= 0) return;
  Color at(double x) => Color.lerp(start, end, (x - left) / wide)!;
  final lines = <YbLine>[];
  for (var d = -h; d < size.width; d += cell) {
    // Dipotong di tepi kiri dan kanan supaya warnanya tepat di sana.
    final x1 = math.max(d, left);
    final x2 = math.min(d + h, size.width);
    if (x2 <= x1) continue;
    for (final down in [true, false]) {
      double y(double x) => down ? x - d : h - (x - d);
      lines.add((
        a: Offset(x1, y(x1)),
        b: Offset(x2, y(x2)),
        width: 1,
        from: at(x1),
        to: at(x2),
      ));
    }
  }
  paintLines(canvas, lines);
}
