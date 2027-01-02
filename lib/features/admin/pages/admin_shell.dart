import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/tab_back.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../account/state/account_deletion.dart' show leftoverFilesProvider;
import '../state/admin_waiting.dart';

/// Mode Admin. Tab Ringkasan ditambahkan saat fiturnya selesai.
class AdminShell extends ConsumerWidget {
  const AdminShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  // Garis saat tidak aktif, isi saat aktif.
  static const _tabs = [
    YbTab(
      cupertino: CupertinoIcons.doc_text,
      cupertinoActive: CupertinoIcons.doc_text_fill,
      material: Icons.article_outlined,
      materialActive: Icons.article_rounded,
      label: 'Konten',
    ),
    YbTab(
      cupertino: CupertinoIcons.person_3,
      cupertinoActive: CupertinoIcons.person_3_fill,
      material: Icons.groups_outlined,
      materialActive: Icons.groups_rounded,
      label: 'PB',
    ),
    YbTab(
      cupertino: CupertinoIcons.flag,
      cupertinoActive: CupertinoIcons.flag_fill,
      material: Icons.flag_outlined,
      materialActive: Icons.flag_rounded,
      label: 'Lomba',
    ),
    YbTab(
      cupertino: CupertinoIcons.bag,
      cupertinoActive: CupertinoIcons.bag_fill,
      material: Icons.storefront_outlined,
      materialActive: Icons.storefront_rounded,
      label: 'Toko',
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
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(leftoverFilesProvider);
    final waiting = ref.watch(adminWaitingProvider);
    return YbTabBack(
      shell: shell,
      child: Scaffold(
        // Tab bar mengambang: isi tetap terlihat di balik kacanya.
        extendBody: true,
        body: YbTabFade(index: shell.currentIndex, child: shell),
        bottomNavigationBar: YbTabBar(
          tabs: _tabs,
          currentIndex: shell.currentIndex,
          badges: {
            if (waiting.pbs > 0) 1: YbTabBadge.count(waiting.pbs),
            if (waiting.competitions > 0)
              2: YbTabBadge.count(waiting.competitions),
            if (waiting.shops > 0) 3: YbTabBadge.count(waiting.shops),
          },
          onTap: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
        ),
      ),
    );
  }
}
