import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/tab_back.dart';
import '../../../core/widgets/yb_widgets.dart';

/// Mode Admin. Tab Ringkasan ditambahkan saat fiturnya selesai.
class AdminShell extends StatelessWidget {
  const AdminShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  // Garis saat tidak aktif, isi saat aktif.
  static const _tabs = [
    YbTab(
      cupertino: CupertinoIcons.doc_text,
      cupertinoActive: CupertinoIcons.doc_text_fill,
      material: Icons.article_outlined,
      materialActive: Icons.article,
      label: 'Konten',
    ),
    YbTab(
      cupertino: CupertinoIcons.flag,
      cupertinoActive: CupertinoIcons.flag_fill,
      material: Icons.flag_outlined,
      materialActive: Icons.flag,
      label: 'Lomba',
    ),
    YbTab(
      cupertino: CupertinoIcons.bag,
      cupertinoActive: CupertinoIcons.bag_fill,
      material: Icons.storefront_outlined,
      materialActive: Icons.storefront,
      label: 'Toko',
    ),
    YbTab(
      cupertino: CupertinoIcons.person_crop_circle,
      cupertinoActive: CupertinoIcons.person_crop_circle_fill,
      material: Icons.account_circle_outlined,
      materialActive: Icons.account_circle,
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
        body: YbTabFade(index: shell.currentIndex, child: shell),
        bottomNavigationBar: YbTabBar(
          tabs: _tabs,
          currentIndex: shell.currentIndex,
          onTap: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
        ),
      ),
    );
  }
}
