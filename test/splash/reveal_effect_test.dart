import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/splash/player_pose.dart';
import 'package:yukbadmin/app/splash/reveal_effect.dart';

void main() {
  const size = Size(390, 844);
  final contact = impactContact(size);

  group('kok', () {
    test('mulai di tengah layar dan berakhir di luar layar', () {
      expect(
        (shuttlePosition(0, size, contact) - size.center(Offset.zero)).distance,
        lessThan(6),
      );
      expect(crackPoint(size).dx, size.width);
      expect(crackPoint(size).dy, greaterThan(size.height * 0.92));
      final end = shuttlePosition(1, size, contact);
      expect(end.dx, greaterThan(size.width + 30));
    });

    test('sudah keluar layar sebelum kaca mulai retak', () {
      expect(
        shuttlePosition(crackStart - 0.01, size, contact).dx,
        greaterThan(size.width + 20),
      );
    });

    test('tepat di titik pukul saat raket mengenai kok', () {
      expect(
        (shuttlePosition(impactT, size, contact) - contact).distance,
        lessThan(1),
      );
    });

    test('setelah dipukul melesat lurus ke titik keluar, tanpa belok', () {
      for (final screen in const [size, Size(320, 640), Size(1200, 600)]) {
        final from = impactContact(screen);
        final dir = crackPoint(screen) - from;
        var prev = from;
        for (var t = impactT + 0.005; t < crackStart; t += 0.005) {
          final p = shuttlePosition(t, screen, from);
          final v = p - from;
          final off = (v.dx * dir.dy - v.dy * dir.dx).abs() / dir.distance;
          expect(off, lessThan(0.5), reason: '$screen t=$t');
          expect(p.dx, greaterThanOrEqualTo(prev.dx), reason: '$screen t=$t');
          expect(p.dy, greaterThanOrEqualTo(prev.dy), reason: '$screen t=$t');
          prev = p;
        }
      }
    });
  });

  group('kaca retak', () {
    test('layar baru terbuka setelah kepingan mulai rontok', () {
      expect(revealProgress(0), 0);
      expect(revealProgress(crackStart), 0);
      expect(revealProgress(1), 1);
      var prev = 0.0;
      for (var t = 0.0; t <= 1; t += 0.005) {
        final p = revealProgress(t);
        expect(p, greaterThanOrEqualTo(prev));
        prev = p;
      }
    });

    test('urutan waktu: hantaman, retak, rontok, habis', () {
      expect(crackStart, greaterThan(impactT));
      expect(shatterStart, greaterThan(crackStart));
      expect(shatterEnd, greaterThan(shatterStart));
      expect(shatterEnd, lessThan(1));
    });

    test('kepingan menutup seluruh layar tanpa kosong', () {
      final mesh = ShatterMesh(size);
      expect(mesh.shards.length, greaterThan(60));
      for (final pt in [
        for (var y = 5.0; y < size.height; y += 40)
          for (var x = 5.0; x < size.width; x += 40) Offset(x, y),
      ]) {
        expect(
          mesh.shards.any((s) => s.path.contains(pt)),
          isTrue,
          reason: '$pt',
        );
      }
    });

    test('kepingan terseret searah terbang kok', () {
      final mesh = ShatterMesh(size);
      final dir = crackPoint(size) - contact;
      for (final shard in mesh.shards) {
        final move = shardOffset(1, shard, size);
        expect(move.dx * dir.dx + move.dy * dir.dy, greaterThan(0));
        expect(move.dx, greaterThan(0));
      }
    });

    test('retak menjalar dari titik hantam sampai ke sudut layar', () {
      final mesh = ShatterMesh(size);
      expect(crackRadius(crackStart, mesh.reach), 0);
      expect(
        crackRadius(shatterStart + 0.04, mesh.reach),
        greaterThan(mesh.reach),
      );
      var prev = 0.0;
      for (var t = crackStart; t <= shatterStart + 0.05; t += 0.005) {
        final r = crackRadius(t, mesh.reach);
        expect(r, greaterThanOrEqualTo(prev));
        prev = r;
      }
    });

    test(
      'kepingan dekat titik hantam rontok lebih dulu, semua habis di akhir',
      () {
        final mesh = ShatterMesh(size);
        final p = crackPoint(size);
        final sorted = [...mesh.shards]
          ..sort(
            (a, b) =>
                (a.centroid - p).distance.compareTo((b.centroid - p).distance),
          );
        final near = sorted.first, far = sorted.last;
        const t = shatterStart + 0.06;
        expect(shardFall(t, near), greaterThan(shardFall(t, far)));
        for (final s in mesh.shards) {
          expect(shardFall(shatterStart, s), 0);
          expect(shardFall(shatterEnd, s), 1);
        }
      },
    );
  });
}
