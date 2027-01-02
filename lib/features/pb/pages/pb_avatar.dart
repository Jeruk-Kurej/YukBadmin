import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/photo.dart' show YbPhoto;
import '../../manage/data/manage_models.dart' show initialsOf;
import '../data/pb_models.dart' show Pb;

/// Logo atau foto PB dalam kotak bersudut bulat, atau inisialnya kalau belum ada foto.
class PbAvatar extends StatelessWidget {
  const PbAvatar({
    super.key,
    required this.name,
    required this.pb,
    this.size = 44,
    this.back,
  });

  final String name;

  /// Null selama datanya belum dimuat atau PB-nya tidak lagi tampil.
  final Pb? pb;
  final double size;

  /// Latar inisialnya. Bawaannya biru malam, jadi di atas kartu biru malam
  /// perlu yang lebih terang.
  final Color? back;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.24),
    child: SizedBox.square(
      dimension: size,
      child: YbPhoto(
        path: pb?.logoPath ?? pb?.photoPaths.firstOrNull,
        thumb: true,
        fallback: ColoredBox(
          color:
              back ?? (YbColors.isDark ? YbBrand.nightRaised : YbColors.night),
          child: Center(
            child: Text(
              initialsOf(name),
              textScaler: TextScaler.noScaling,
              style: YbText.display(size: size * 0.36, color: YbColors.accent),
            ),
          ),
        ),
      ),
    ),
  );
}
