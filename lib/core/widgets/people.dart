import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'yb_widgets.dart' show YbAvatar;

/// Deretan inisial orang yang sedikit bertumpuk, lalu "+4" untuk sisanya.
class YbFaces extends StatelessWidget {
  const YbFaces({
    super.key,
    required this.initials,
    this.photos = const [],
    this.total,
    this.max = 5,
    this.size = 36,
    required this.ring,
    this.onNight = false,
    this.fill,
    this.ink,
  });

  /// Inisial yang boleh tampil, dari yang paling depan.
  final List<String> initials;

  /// Foto menurut urutan [initials], kosong kalau tidak ada.
  final List<String?> photos;

  /// Jumlah semua orangnya. Null: sebanyak [initials].
  final int? total;
  final int max;
  final double size;

  /// Warna latar di belakangnya, memisahkan tiap lingkaran.
  final Color ring;
  final bool onNight;

  /// Lihat [YbAvatar.fill]. Dengan warna ini fotonya tidak dipakai, supaya
  /// seluruh kelompoknya terlihat sama.
  final Color? fill;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final shown = initials.length > max ? max : initials.length;
    final rest = (total ?? initials.length) - shown;
    final gap = size * 0.08;
    Widget ringed(Widget child) => Container(
      padding: EdgeInsets.all(gap),
      decoration: BoxDecoration(color: ring, shape: BoxShape.circle),
      child: child,
    );
    final circles = [
      for (var i = 0; i < shown; i++)
        ringed(
          YbAvatar(
            initials[i],
            size: size,
            photoPath: fill == null && i < photos.length ? photos[i] : null,
            fill: fill,
            ink: ink,
          ),
        ),
      if (rest > 0)
        ringed(
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill ?? (onNight ? YbBrand.nightRaised : YbColors.quiet),
              shape: BoxShape.circle,
            ),
            child: Text(
              '+$rest',
              textScaler: TextScaler.noScaling,
              style: YbText.score(
                size: size * 0.42,
                color: ink ?? (onNight ? YbColors.onNight : YbColors.ink),
              ),
            ),
          ),
        ),
    ];
    final full = size + gap * 2;
    final step = size * 0.9;
    if (circles.isEmpty) return const SizedBox.shrink();
    // Inisialnya sudah ditulis sebagai kalimat di dekatnya.
    return ExcludeSemantics(
      child: SizedBox(
        width: full + step * (circles.length - 1),
        height: full,
        child: Stack(
          children: [
            for (final (i, circle) in circles.indexed)
              Positioned(left: step * i, child: circle),
          ],
        ),
      ),
    );
  }
}
