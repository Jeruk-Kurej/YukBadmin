import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/yb_widgets.dart';

/// Mode Admin. Tab Ringkasan ditambahkan saat fiturnya selesai.
class AdminShell extends StatelessWidget {
  const AdminShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  // Ikon gaya SF Symbols: garis saat tidak aktif, isi saat aktif.
  static const _tabs = [
    (CupertinoIcons.doc_text, CupertinoIcons.doc_text_fill, 'Konten'),
    (CupertinoIcons.flag, CupertinoIcons.flag_fill, 'Lomba'),
    (CupertinoIcons.bag, CupertinoIcons.bag_fill, 'Toko'),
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
        onTap: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
      ),
    );
  }
}
