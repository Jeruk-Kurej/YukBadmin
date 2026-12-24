import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/animation.dart';

import '../../core/widgets/batch_paint.dart';
import 'player_painter.dart';
import 'player_pose.dart';

/// Titik kok pada saat [t] (0..1 dari seluruh animasi), di koordinat layar.
///
/// Kok mulai di tengah layar (sama dengan logo di layar bawaan HP), melayang
/// naik ke titik pukul [contact] di dekat raket, lalu setelah [impactT]
/// melesat lurus menembus tepi kanan bawah layar, tanpa belok.
Offset shuttlePosition(double t, Size size, Offset contact) {
  final center = size.center(Offset.zero);
  // Kok naik dulu ke atas kepala pemain supaya tidak menutupi wajahnya.
  final hover = PlayerPlacement(size).toScreen(const Offset(170, -60));
  if (t <= _liftStart) return center + Offset(0, 3 * math.sin(t * 40));
  if (t < _hoverAt) {
    final u = Curves.easeOutCubic.transform(
      (t - _liftStart) / (_hoverAt - _liftStart),
    );
    return Offset.lerp(center, hover, u)!;
  }
  if (t < impactT) {
    final u = Curves.easeInOutCubic.transform(
      ((t - _hoverAt) / (impactT - _hoverAt)).clamp(0.0, 1.0),
    );
    return Offset.lerp(hover, contact, u)! +
        Offset(0, 4 * math.sin(t * 40) * (1 - u));
  }
  final f = ((t - impactT) / _flightLength).clamp(0.0, 1.0);
  // Garis lurus dari raket lewat titik keluar, diteruskan sampai kok (dan
  // jejaknya) benar-benar hilang dari layar.
  final path = crackPoint(size) - contact;
  // Ukuran layar bisa nol di bingkai pertama, jadi pembaginya dijaga.
  final end = crackPoint(size) + path * (_overshoot / math.max(path.dx, 1));
  return Offset.lerp(contact, end, f)!;
}

/// Seberapa jauh di luar tepi kanan kok berhenti.
const _overshoot = 60.0;

const _liftStart = 0.08;
const _hoverAt = 0.27;

/// Lama kok melesat dari titik pukul sampai hilang, dalam satuan `t`.
const _flightLength = 0.1;

/// Kepala kok di logo menghadap kiri, sekitar 159°.
const _logoHeadAngle = 159 * math.pi / 180;

/// Putaran logo kok: tegak sampai dipukul, lalu menghadap arah terbangnya.
double shuttleRotation(double t, Size size, Offset contact) {
  if (t <= impactT) return 0;
  final before = shuttlePosition(math.max(impactT, t - 0.004), size, contact);
  final now = shuttlePosition(t, size, contact);
  final v = now - before;
  if (v.distance < 0.01) return 0;
  final target = math.atan2(v.dy, v.dx) - _logoHeadAngle;
  final turn = Curves.easeOutCubic.transform(
    ((t - impactT) / 0.02).clamp(0.0, 1.0),
  );
  return target * turn;
}

/// Skala logo kok: 1 di tengah layar, mengecil saat melayang ke raket.
double shuttleScale(double t) {
  if (t <= _liftStart) return 1;
  final u = Curves.easeInOutCubic.transform(
    ((t - _hoverAt) / (impactT - _hoverAt)).clamp(0.0, 1.0),
  );
  final flight = ((t - impactT) / _flightLength).clamp(0.0, 1.0);
  return (1 - 0.4 * u) * (1 - 0.3 * flight);
}

/// Pojok kanan bawah tempat kok menembus keluar: layar retak dari sini.
/// Sedikit di atas ujung layar supaya tidak tertutup sudut layar yang bulat.
Offset crackPoint(Size size) => Offset(size.width, size.height * 0.96);

/// Kok sudah keluar, jeda sebentar, retakan mulai menjalar, lalu kepingan
/// mulai rontok, dan layar habis terbuka.
const crackStart = impactT + _flightLength + 0.02;
const shatterStart = 0.66;
const shatterEnd = 0.97;

/// Kemajuan layar terbuka 0..1 pada saat [t] (dipakai app di bawahnya).
double revealProgress(double t) => Curves.easeOut.transform(
  ((t - shatterStart) / (shatterEnd - shatterStart)).clamp(0.0, 1.0),
);

/// Satu kepingan kaca: empat titik sudut (atau tiga di tengah), pusatnya,
/// seberapa jauh dari titik hantam (0..1, menentukan kapan rontok), dan arah
/// putarnya saat jatuh.
class Shard {
  Shard(this.points, this.ring, this.delay, this.spin)
    : path = Path()..addPolygon(points, true),
      centroid = points.reduce((a, b) => a + b) / points.length.toDouble();

  final List<Offset> points;
  final int ring;
  final double delay;
  final double spin;
  final Path path;
  final Offset centroid;
}

/// Satu garis retakan dan jaraknya dari titik hantam.
class CrackEdge {
  const CrackEdge(this.a, this.b, this.distance, this.radial);
  final Offset a, b;
  final double distance;
  final bool radial;
}

/// Jaring kepingan berbentuk sarang laba-laba di sekitar [crackPoint]:
/// cincin yang makin lebar dan sudut yang sedikit acak. Sama untuk ukuran
/// layar yang sama.
class ShatterMesh {
  ShatterMesh._(this.shards, this.edges, this.reach);

  final List<Shard> shards;
  final List<CrackEdge> edges;

  /// Jarak dari titik hantam sampai sudut layar terjauh.
  final double reach;

  static Size? _size;
  static ShatterMesh? _cache;

  factory ShatterMesh(Size size) {
    if (_size == size && _cache != null) return _cache!;
    final mesh = _build(size);
    _size = size;
    _cache = mesh;
    return mesh;
  }

  static ShatterMesh _build(Size size) {
    final p = crackPoint(size);
    final reach = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ].map((c) => (c - p).distance).reduce(math.max);
    const sectors = 32;
    final radii = <double>[];
    // Cincin terluar harus melewati sudut terjauh, juga setelah digoyang.
    for (var r = 34.0; radii.isEmpty || radii.last < reach * 1.3; r *= 1.55) {
      radii.add(r);
    }
    // Titik sudut: [cincin][sektor], dengan sedikit goyang.
    final grid = [
      for (var k = 0; k < radii.length; k++)
        [
          for (var j = 0; j < sectors; j++)
            p +
                Offset.fromDirection(
                  (j + (_rand(k * 31 + j) - 0.5) * 0.55) *
                      2 *
                      math.pi /
                      sectors,
                  radii[k] * (1 + (_rand(k * 17 + j + 500) - 0.5) * 0.35),
                ),
        ],
    ];
    final shards = <Shard>[];
    final edges = <CrackEdge>[];
    final rings = radii.length;
    double spin(int i) => (_rand(i + 900) - 0.5) * 2;
    for (var j = 0; j < sectors; j++) {
      final j2 = (j + 1) % sectors;
      shards.add(
        Shard([p, grid[0][j], grid[0][j2]], 0, _rand(j) * 0.12, spin(j)),
      );
      edges.add(CrackEdge(p, grid[0][j], 0, true));
      edges.add(CrackEdge(grid[0][j], grid[0][j2], radii[0], false));
      for (var k = 0; k < rings - 1; k++) {
        final q = [grid[k][j], grid[k + 1][j], grid[k + 1][j2], grid[k][j2]];
        final d = (k + 1) / rings + (_rand(k * 53 + j * 7) - 0.5) * 0.18;
        shards.add(Shard(q, k + 1, d.clamp(0.0, 1.0), spin(k * 40 + j)));
        edges.add(CrackEdge(grid[k][j], grid[k + 1][j], radii[k], true));
        edges.add(
          CrackEdge(grid[k + 1][j], grid[k + 1][j2], radii[k + 1], false),
        );
      }
    }
    return ShatterMesh._(shards, edges, reach);
  }
}

/// Sejauh mana retakan sudah menjalar dari titik hantam pada saat [t].
double crackRadius(double t, double reach) {
  final u = ((t - crackStart) / (shatterStart + 0.04 - crackStart)).clamp(
    0.0,
    1.0,
  );
  return reach * 1.3 * Curves.easeOutCubic.transform(u);
}

/// Seberapa jauh kepingan [s] sudah jatuh pada saat [t] (0 masih di tempat,
/// 1 sudah lepas habis). Kepingan dekat titik hantam rontok lebih dulu.
double shardFall(double t, Shard s) {
  final p = ((t - shatterStart) / (shatterEnd - shatterStart)).clamp(0.0, 1.0);
  return ((p - s.delay * 0.62) / 0.38).clamp(0.0, 1.0);
}

/// Pergeseran kepingan [s] pada saat [t]: terseret searah terbang kok,
/// sambil jatuh sedikit.
Offset shardOffset(double t, Shard s, Size size) =>
    _sweep(size) * Curves.easeIn.transform(shardFall(t, s));

/// Pergeseran kepingan yang sudah lepas habis.
Offset _sweep(Size size) {
  final path = crackPoint(size) - impactContact(size);
  return path / math.max(path.distance, 1) * (size.longestSide * 0.3) +
      Offset(0, size.height * 0.08);
}

/// Menggambar retakan: garis putih tipis yang menjalar dari titik hantam,
/// sinar dan kilatan di titik itu.
void paintCracks(
  Canvas canvas,
  Size size,
  double t, {
  required Color white,
  required Color lime,
}) {
  if (t < crackStart) return;
  final mesh = ShatterMesh(size);
  final r = crackRadius(t, mesh.reach);
  final p = crackPoint(size);
  // Kilatan hantaman.
  paintImpactBurst(
    canvas,
    p,
    ((t - crackStart) / 0.07).clamp(0.0, 1.0),
    lime: lime,
    white: white,
    unit: 1.2,
  );
  if (t >= shatterStart + 0.2 * (shatterEnd - shatterStart)) return;
  paintLines(canvas, [
    for (final e in mesh.edges)
      if (e.distance <= r)
        _line(
          e,
          e.radial ? 1.6 : 1.1,
          white.withValues(
            alpha:
                (e.radial ? 0.9 : 0.6) *
                (0.35 + 0.65 * (1 - (e.distance / (r + 1)).clamp(0.0, 1.0))),
          ),
        ),
  ]);
}

YbLine _line(CrackEdge e, double width, Color color) =>
    (a: e.a, b: e.b, width: width, from: color, to: color);

/// Adegan (latar dan karakter) yang pecah jadi kepingan kaca: rontok satu per
/// satu setelah [shatterStart], mulai dari titik hantam.
///
/// Begitu pecah, adegannya dijadikan satu gambar diam, lalu semua kepingan
/// ditempeli gambar itu dan digambar sekali jalan. Menggambar ulang adegan di
/// tiap kepingan membuat pembuka tersendat di HP lama.
class ShatteredScene {
  static final _identity = Float64List.fromList([
    1, 0, 0, 0, //
    0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1,
  ]);

  /// Tepi kosong di sekeliling gambar (piksel), supaya kepingan yang keluar
  /// dari layar tembus pandang dan tidak menarik piksel tepi.
  static const _margin = 2;

  Image? _still;
  Size? _size;

  void paint(
    Canvas canvas,
    Size size,
    double t,
    void Function(Canvas canvas, Size size) scene, {
    required Color white,
    required double pixelRatio,
  }) {
    if (t < shatterStart || size.isEmpty) {
      scene(canvas, size);
      return;
    }
    if (_size != size) dispose();
    _size = size;
    final mesh = ShatterMesh(size);
    final still = _still ??= _capture(size, mesh, scene, white, pixelRatio);
    final sweep = _sweep(size);

    final count = mesh.shards.length * 4;
    final points = Float32List(count * 2);
    final texture = Float32List(count * 2);
    final colors = Int32List(count);
    final corners = Uint16List(mesh.shards.length * 6);
    var v = 0;
    var c = 0;
    for (final s in mesh.shards) {
      final f = shardFall(t, s);
      if (f >= 1) continue;
      final g = Curves.easeIn.transform(f);
      final center = s.centroid + sweep * g;
      final cos = math.cos(s.spin * 0.7 * g);
      final sin = math.sin(s.spin * 0.7 * g);
      final color = const Color(0xFFFFFFFF)
          .withValues(alpha: 1 - f * f)
          .toARGB32();
      final first = v;
      for (final p in s.points) {
        final d = p - s.centroid;
        points[v * 2] = center.dx + d.dx * cos - d.dy * sin;
        points[v * 2 + 1] = center.dy + d.dx * sin + d.dy * cos;
        texture[v * 2] = p.dx * pixelRatio + _margin;
        texture[v * 2 + 1] = p.dy * pixelRatio + _margin;
        colors[v] = color;
        v++;
      }
      for (var k = first + 1; k < v - 1; k++) {
        corners[c++] = first;
        corners[c++] = k;
        corners[c++] = k + 1;
      }
    }
    if (c == 0) return;
    final vertices = Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(points, 0, v * 2),
      textureCoordinates: Float32List.sublistView(texture, 0, v * 2),
      colors: Int32List.sublistView(colors, 0, v),
      indices: Uint16List.sublistView(corners, 0, c),
    );
    final shader = ImageShader(
      still,
      TileMode.clamp,
      TileMode.clamp,
      _identity,
      filterQuality: FilterQuality.low,
    );
    canvas.drawVertices(vertices, BlendMode.modulate, Paint()..shader = shader);
    vertices.dispose();
    shader.dispose();
  }

  /// Adegan saat mulai pecah, lengkap dengan retakan putih di tepi kepingan.
  static Image _capture(
    Size size,
    ShatterMesh mesh,
    void Function(Canvas canvas, Size size) scene,
    Color white,
    double pixelRatio,
  ) {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)
      ..translate(_margin.toDouble(), _margin.toDouble())
      ..scale(pixelRatio)
      ..clipRect(Offset.zero & size);
    scene(canvas, size);
    final crack = white.withValues(alpha: 0.75);
    paintLines(canvas, [for (final e in mesh.edges) _line(e, 1.4, crack)]);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (size.width * pixelRatio).ceil() + _margin * 2,
      (size.height * pixelRatio).ceil() + _margin * 2,
    );
    picture.dispose();
    return image;
  }

  void dispose() {
    _still?.dispose();
    _still = null;
  }
}

/// Angka acak tetap 0..1 untuk indeks [i], sama di setiap bingkai.
double _rand(int i) {
  final v = math.sin(i * 12.9898) * 43758.5453;
  return v - v.floorToDouble();
}

/// Kilatan saat raket mengenai kok: cincin dan sinar putih-limau di [at],
/// [f] 0..1 sejak saat pukul.
void paintImpactBurst(
  Canvas canvas,
  Offset at,
  double f, {
  required Color lime,
  required Color white,
  double unit = 1,
}) {
  if (f <= 0 || f >= 1) return;
  final fade = 1 - f;
  final ease = Curves.easeOutCubic.transform(f);
  canvas.drawCircle(
    at,
    (14 + 52 * ease) * unit,
    Paint()
      ..color = lime.withValues(alpha: 0.9 * fade)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (5 * fade + 1) * unit,
  );
  final ray = Paint()
    ..color = white.withValues(alpha: 0.9 * fade)
    ..strokeWidth = 3 * unit
    ..strokeCap = StrokeCap.round;
  for (var i = 0; i < 10; i++) {
    final a = i * math.pi / 5 + 0.2;
    final d = Offset(math.cos(a), math.sin(a));
    final s = (26 + 34 * ease) * unit;
    canvas.drawLine(at + d * s, at + d * (s + 20 * fade * unit), ray);
  }
}

/// Titik pukul di layar: pinggiran kepala raket saat [impactT].
Offset impactContact(Size size) {
  final pose = poseAt(impactT);
  return PlayerPlacement(size)
      .toScreen(racketContactPoint + Offset(pose.dx, -pose.lift));
}
