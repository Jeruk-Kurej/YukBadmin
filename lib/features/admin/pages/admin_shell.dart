import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/yb_widgets.dart';

/// Mode Admin. Tab Ringkasan ditambahkan saat fiturnya selesai.
class AdminShell extends StatelessWidget {
  const AdminShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _tabs = [
    (Icons.article_outlined, Icons.article, 'Konten'),
    (Icons.emoji_events_outlined, Icons.emoji_events, 'Lomba'),
    (Icons.storefront_outlined, Icons.storefront, 'Toko'),
    (Icons.person_outline, Icons.person, 'Akun'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
