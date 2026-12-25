import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/tours.dart' show TourKeys;
import '../../core/widgets/shared.dart' show YbBehindBars;
import '../../core/widgets/tab_back.dart';
import '../../core/widgets/yb_widgets.dart';

/// Kerangka empat tab pemain: Beranda, Cari PB, Perlengkapan, Akun.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  // Garis saat tidak aktif, isi saat aktif.
  static const _tabs = [
    YbTab(
      cupertino: CupertinoIcons.house,
      cupertinoActive: CupertinoIcons.house_fill,
      material: Icons.home_outlined,
      materialActive: Icons.home_rounded,
      label: 'Beranda',
    ),
    YbTab(
      cupertino: CupertinoIcons.search,
      cupertinoActive: YbTabBar.searchFill,
      material: Icons.search_rounded,
      materialActive: Icons.search_rounded,
      label: 'Cari PB',
    ),
    YbTab(
      cupertino: CupertinoIcons.bag,
      cupertinoActive: CupertinoIcons.bag_fill,
      material: Icons.shopping_bag_outlined,
      materialActive: Icons.shopping_bag_rounded,
      label: 'Perlengkapan',
    ),
    YbTab(
      cupertino: CupertinoIcons.person_crop_circle,
      cupertinoActive: CupertinoIcons.person_crop_circle_fill,
      material: Icons.account_circle_outlined,
      materialActive: Icons.account_circle_rounded,
      label: 'Akun',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return YbTabBack(
      shell: shell,
      child: Scaffold(
        // Tab bar mengambang: isi tetap terlihat di balik kacanya.
        extendBody: true,
        body: Builder(
          builder: (context) => YbBehindBars(
            bottom: MediaQuery.paddingOf(context).bottom,
            child: YbTabFade(index: shell.currentIndex, child: shell),
          ),
        ),
        bottomNavigationBar: YbTabBar(
          tabs: _tabs,
          currentIndex: shell.currentIndex,
          itemKeys: {1: TourKeys.searchTab},
          onTap: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
        ),
      ),
    );
  }
}
