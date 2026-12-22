import 'package:flutter/material.dart';

import '../../features/manage/pages/manage_widgets.dart'
    show confirmDestructive;

/// Menjaga isian formulir: selama [dirty], tombol kembali, geser tepi, dan
/// menekan di luar lembar bertanya dulu sebelum isian dibuang. Formulir yang
/// belum diubah langsung tertutup.
///
/// Menyimpan memakai `context.pop()` atau `Navigator.pop`, yang tidak lewat
/// penjaga ini, jadi tidak ikut bertanya. Lembar bawah yang memakai penjaga ini
/// perlu `enableDrag: false`, karena menarik lembar turun juga tidak lewat sini.
class DiscardGuard extends StatelessWidget {
  const DiscardGuard({
    super.key,
    required this.dirty,
    this.busy = false,
    required this.child,
  });

  final bool dirty;

  /// Sedang menyimpan. Kembali ditahan tanpa bertanya sampai selesai; kalau
  /// tidak, yang ditutup setelah tersimpan malah pertanyaannya.
  final bool busy;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !dirty && !busy,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || busy) return;
      final navigator = Navigator.of(context);
      if (await confirmDiscard(context) && navigator.mounted) navigator.pop();
    },
    child: child,
  );
}

/// Pertanyaan yang sama untuk alur bertahap yang mengatur kembali sendiri.
Future<bool> confirmDiscard(BuildContext context) => confirmDestructive(
  context,
  title: 'Buang perubahan?',
  message: 'Isian yang belum disimpan akan hilang.',
  confirmLabel: 'Buang',
  cancelLabel: 'Lanjut mengedit',
);
