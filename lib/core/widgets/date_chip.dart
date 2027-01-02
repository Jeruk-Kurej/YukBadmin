import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../features/manage/data/manage_models.dart'
    show formatFullDate, monthNames;
import '../../features/pb/data/pb_models.dart' show dayShort;

/// Kotak tanggal di kiri baris sesi: hari di atas, angkanya besar di bawah.
/// [month]: bulannya yang di atas, untuk lomba.
/// [night] untuk sesi yang akan datang, tanpa itu abu-abu untuk yang lewat.
class YbDateChip extends StatelessWidget {
  const YbDateChip(
    this.date, {
    super.key,
    this.night = false,
    this.month = false,
  });

  final DateTime date;
  final bool night;
  final bool month;

  @override
  Widget build(BuildContext context) {
    final ink = night ? YbColors.onNight : YbColors.ink;
    return Semantics(
      label: formatFullDate(date),
      excludeSemantics: true,
      child: Container(
        width: 52,
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: night ? YbBrand.chipNight : YbColors.quiet,
          borderRadius: BorderRadius.circular(12),
        ),
        // Kotaknya sama besar di semua baris, jadi tulisannya yang mengalah
        // kalau huruf HP besar.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                month
                    ? monthNames[date.month - 1].substring(0, 3)
                    : dayShort[date.weekday]!,
                style: YbText.body(
                  size: 12,
                  weight: FontWeight.w600,
                  color: ink.withValues(alpha: 0.8),
                  height: 1.2,
                ),
              ),
              Text(
                '${date.day}',
                style: YbText.score(
                  size: 25,
                  color: night ? YbColors.accent : ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
