import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../pb/data/pb_models.dart';

/// Hari yang belum punya sesi di Beranda. Sengaja beda dari tiket sesi.
/// Seluruh kartu ditekan untuk mencari PB yang main hari itu.
class EmptyDayCard extends StatelessWidget {
  const EmptyDayCard({super.key, required this.date, required this.onTap});

  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dayName = dayNames[date.weekday]!;
    return Semantics(
      button: true,
      label: '$dayName masih kosong. Cari PB yang main hari $dayName',
      excludeSemantics: true,
      onTap: onTap,
      child: YbEmptyCard(
        badge: YbLogoMark(width: 36, onDark: YbColors.isDark),
        title: '$dayName masih kosong',
        message: 'Cari PB yang main hari itu',
        onTap: onTap,
      ),
    );
  }
}
