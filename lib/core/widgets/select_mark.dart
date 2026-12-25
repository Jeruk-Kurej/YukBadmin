import 'package:flutter/material.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';

/// Tanda terpilih di baris daftar dan kartu pilihan. iOS: lingkaran
/// bercentang. Android: kotak centang Material, atau tombol radio kalau hanya
/// satu yang bisa dipilih ([single]). Barisnya yang menerima ketukan dan
/// menjelaskan keadaannya ke pembaca layar.
class SelectMark extends StatelessWidget {
  const SelectMark({
    super.key,
    required this.selected,
    this.single = false,
    this.size = 26,
  });

  final bool selected;
  final bool single;
  final double size;

  @override
  Widget build(BuildContext context) => Icon(
    selected
        ? ybIos
              ? Icons.check_circle_rounded
              : single
              ? Icons.radio_button_checked_rounded
              : Icons.check_box_rounded
        : ybIos || single
        ? Icons.radio_button_unchecked_rounded
        : Icons.check_box_outline_blank_rounded,
    size: size,
    color: selected ? YbColors.primary : YbColors.control,
  );
}
