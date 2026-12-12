import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

/// Dasar lantai di dalam bingkai (piksel bingkai), dan titik tempat kok
/// dipukul di bingkai ke-7 (pinggir atas-kanan wajah raket).
const playerGroundY = 308.0;
const racketContactPoint = Offset(190, 30);

/// Saat raket mengenai kok (0..1 dari seluruh animasi).
const impactT = 0.50;

/// Pose karakter pada satu saat.
@immutable
class PlayerPose {
  const PlayerPose({
    this.frame = 0,
    this.dx = 0,
    this.lift = 0,
    this.shadow = 1,
    this.opacity = 1,
  });

  /// Nomor bingkai berpecahan (0 sampai 11): bagian bulat adalah bingkai
  /// utama, sisanya seberapa besar bingkai berikutnya ikut tampak.
  final double frame;

  /// Geser mendatar (piksel bingkai, positif ke kanan) dan tambahan angkat
  /// (piksel bingkai, positif ke atas) di luar yang sudah ada di gambar.
  final double dx, lift;

  /// Skala bayangan di lantai (0..1) dan kepekatan karakter.
  final double shadow, opacity;

  @override
  bool operator ==(Object other) =>
      other is PlayerPose &&
      other.frame == frame &&
      other.dx == dx &&
      other.lift == lift &&
      other.shadow == shadow &&
      other.opacity == opacity;

  @override
  int get hashCode => Object.hash(frame, dx, lift, shadow, opacity);
}

/// Satu titik waktu pada lintasan bingkai: pada [t], bingkai ke-[v].
class _F {
  const _F(this.t, this.v);
  final double t;
  final double v;
}

// Urutan gerak: pemain melompat dari bawah layar dengan bingkai lepas landas
// (4), melayang pelan ke tengah (5), menarik raket (6), PUKUL (bingkai 7
// tepat di impactT), lanjutan (8), lalu turun sedikit (9) dan tetap di udara
// sampai layar pecah; tidak sampai mendarat.
const _frames = [
  _F(0.00, 3),
  _F(0.16, 3),
  _F(0.30, 4),
  _F(0.42, 4),
  _F(0.465, 5),
  _F(impactT, 6),
  _F(0.54, 6),
  _F(0.585, 7),
  _F(0.65, 8),
  _F(1.00, 8),
];

// Tambahan angkat per bingkai (piksel bingkai), di atas gambarnya.
const _liftPerFrame = <double>[0.0, 0, 0, 30, 50, 65, 70, 62, 40, 0, 0, 0];
// Bayangan lantai: kecil selagi di udara.
const _shadowPerFrame = <double>[
  1.0,
  1,
  1,
  0.6,
  0.5,
  0.45,
  0.4,
  0.45,
  0.55,
  0.9,
  1,
  1,
];

/// Lama naik dari bawah layar (0..1 dari seluruh animasi), dan seberapa jauh
/// di bawah layar pemain mulai (piksel bingkai).
const _riseEnd = 0.34;
const _riseFrom = 620.0;

double _interp(List<double> table, double frame) {
  final i = frame.floor().clamp(0, table.length - 1);
  final j = (i + 1).clamp(0, table.length - 1);
  return table[i] + (table[j] - table[i]) * (frame - i);
}

/// Bagian bingkai berikutnya yang ikut tampak: bingkai ditahan dulu, baru
/// di akhir masa peralihan bercampur cepat, supaya tidak tampak berbayang.
double blendAmount(double fraction) =>
    Curves.easeInOut.transform(((fraction - 0.7) / 0.3).clamp(0.0, 1.0));

/// Pose karakter pada saat [t] (0..1 dari seluruh animasi); di luar rentang
/// dijepit.
PlayerPose poseAt(double t) {
  t = t.clamp(0.0, 1.0);
  var f = _frames.last.v;
  for (var k = 0; k < _frames.length - 1; k++) {
    final a = _frames[k], b = _frames[k + 1];
    if (t >= a.t && t <= b.t) {
      final u = b.t == a.t ? 1.0 : (t - a.t) / (b.t - a.t);
      // Bingkai sama: tetap. Beda: tahan dulu, lalu berganti.
      f = a.v == b.v ? a.v : a.v + (b.v - a.v) * blendAmount(u);
      break;
    }
  }
  // Naik dari bawah layar, pelan di ujungnya.
  final rise = Curves.easeOutCubic.transform((t / _riseEnd).clamp(0.0, 1.0));
  // Sesudah pukulan, turun sedikit pelan-pelan (tidak sampai mendarat).
  final sink = ((t - 0.6) / 0.4).clamp(0.0, 1.0) * 20;
  return PlayerPose(
    frame: f,
    lift: _interp(_liftPerFrame, f) - _riseFrom * (1 - rise) - sink,
    shadow: _interp(_shadowPerFrame, f) * rise,
  );
}
