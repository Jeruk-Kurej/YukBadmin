import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/splash/player_pose.dart';
import 'package:yukbadmin/app/splash/player_sprites.dart';

List<double> _fields(PlayerPose p) =>
    [p.frame, p.dx, p.lift, p.shadow, p.opacity];

void main() {
  test('t di luar rentang dijepit ke ujung', () {
    expect(_fields(poseAt(-3)), _fields(poseAt(0)));
    expect(_fields(poseAt(7)), _fields(poseAt(1)));
  });

  test('tidak ada angka rusak dan bingkai selalu dalam rentang', () {
    for (var i = 0; i <= 1000; i++) {
      final p = poseAt(i / 1000);
      for (final v in _fields(p)) {
        expect(v.isFinite, isTrue, reason: 't=${i / 1000}');
      }
      expect(p.frame, inInclusiveRange(0, smashFrameCount - 1));
    }
  });

  test('bingkai tidak pernah mundur, dan tidak melompat lebih dari satu', () {
    var prev = poseAt(0).frame;
    for (var i = 1; i <= 1000; i++) {
      final f = poseAt(i / 1000).frame;
      expect(f, greaterThanOrEqualTo(prev), reason: 't=${i / 1000}');
      expect(f - prev, lessThan(0.5), reason: 't=${i / 1000}');
      prev = f;
    }
  });

  test('pukulan: bingkai 7 (indeks 6) tepat saat impactT, di udara', () {
    final p = poseAt(impactT);
    expect(p.frame, 6);
    expect(p.lift, greaterThan(50));
    expect(p.dx, 0);
  });

  test('masuk dari bawah layar, naik pelan, dan tiba sebelum pukulan', () {
    expect(poseAt(0).lift, lessThan(-400));
    expect(poseAt(0).frame, 3);
    var prev = poseAt(0).lift;
    for (var t = 0.01; t <= 0.34; t += 0.01) {
      final l = poseAt(t).lift;
      expect(l, greaterThan(prev), reason: 't=$t');
      prev = l;
    }
    expect(poseAt(0.34).lift, greaterThan(20));
  });

  test('sesudah pukulan turun sedikit tetapi tidak sampai mendarat', () {
    final after = poseAt(impactT + 0.1), end = poseAt(0.96);
    expect(end.lift, lessThan(after.lift));
    expect(end.lift, greaterThan(15));
    expect(poseAt(1).frame, 8);
  });

  test('bayangan mengecil di udara dan kembali di darat', () {
    expect(poseAt(impactT).shadow, lessThan(0.6));
    expect(poseAt(0).shadow, 0);
  });
}
