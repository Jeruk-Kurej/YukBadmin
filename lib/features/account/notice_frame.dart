import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/widgets/yb_brand.dart';

/// Lonceng di kanan atas Beranda. Angkanya jumlah yang perlu tindakan.
class NoticeBell extends StatelessWidget {
  const NoticeBell({super.key, required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: count > 0,
    backgroundColor: YbColors.accent,
    textColor: YbColors.onAccent,
    offset: const Offset(-2, 2),
    label: Text(count > 9 ? '9+' : '$count'),
    child: YbNightIconButton(
      icon: count > 0
          ? Icons.notifications_rounded
          : Icons.notifications_none_rounded,
      tooltip: count > 0 ? 'Notifikasi, $count perlu tindakan' : 'Notifikasi',
      onPressed: onPressed,
    ),
  );
}
