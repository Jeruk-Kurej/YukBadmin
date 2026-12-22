import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Tombol kembali Android di layar tab: dari tab lain ke tab pertama dulu,
/// lalu keluar app. Halaman yang ditumpuk di dalam tab (misalnya peta) tetap
/// ditutup lebih dulu.
class YbTabBack extends StatelessWidget {
  const YbTabBack({super.key, required this.shell, required this.child});

  final StatefulNavigationShell shell;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: shell.currentIndex == 0,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) shell.goBranch(0);
    },
    child: child,
  );
}
