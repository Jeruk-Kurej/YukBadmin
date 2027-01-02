import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'yb_widgets.dart' show formatRupiah;

/// Rupiah besar: "Rp" kecil terangkat, angkanya besar. Mengecil kalau tidak
/// muat, tidak pernah patah.
class YbBigMoney extends StatelessWidget {
  const YbBigMoney(this.amount, {super.key, this.size = 44, this.color});

  final int amount;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = formatRupiah(amount);
    final cut = text.indexOf('Rp') + 2;
    final style = YbText.score(size: size, color: color);
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(top: size * 0.1, right: 2),
              child: Text(
                text.substring(0, cut),
                style: style.copyWith(fontSize: size * 0.55),
              ),
            ),
            Text(text.substring(cut), style: style),
          ],
        ),
      ),
    );
  }
}

/// Angka besar di kepala halaman dengan satuannya: "199 hari lagi".
class YbBigCount extends StatelessWidget {
  const YbBigCount(
    this.value,
    this.unit, {
    super.key,
    this.size = 64,
    this.color,
    this.unitColor,
  });

  final int value;
  final String unit;
  final double size;

  /// Bawaan putih di atas biru malam.
  final Color? color;
  final Color? unitColor;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$value $unit',
    excludeSemantics: true,
    child: Align(
      alignment: Alignment.centerLeft,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              formatRupiah(value).replaceFirst('Rp', ''),
              style: YbText.score(size: size, color: color ?? YbColors.onNight),
            ),
            SizedBox(width: size * 0.14),
            Text(
              unit,
              style: YbText.score(
                size: size * 0.46,
                color: unitColor ?? YbColors.onNight,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
