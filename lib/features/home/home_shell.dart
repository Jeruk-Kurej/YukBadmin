import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/tours.dart' show TourKeys;
import '../../core/widgets/yb_widgets.dart';

/// Kerangka empat tab pemain: Beranda, Cari PB, Perlengkapan, Akun.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  // Ikon gaya SF Symbols: garis saat tidak aktif, isi saat aktif.
  static const _tabs = [
    (CupertinoIcons.house, CupertinoIcons.house_fill, 'Beranda'),
    (CupertinoIcons.search, CupertinoIcons.search, 'Cari PB'),
    (CupertinoIcons.bag, CupertinoIcons.bag_fill, 'Perlengkapan'),
    (
      CupertinoIcons.person_crop_circle,
      CupertinoIcons.person_crop_circle_fill,
      'Akun',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Tab bar mengambang: isi tetap terlihat di balik kacanya.
      extendBody: true,
      body: shell,
      bottomNavigationBar: YbTabBar(
        tabs: _tabs,
        currentIndex: shell.currentIndex,
        itemKeys: {1: TourKeys.searchTab},
        onTap: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
      ),
    );
  }
}
