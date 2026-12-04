import 'package:flutter/material.dart';

/// Lembar informasi gaya iOS (Apple HIG, "Sheets"): terbuka setengah layar
/// dengan garis pegangan, bisa ditarik ke atas sampai hampir penuh, dan
/// ditutup dengan menariknya ke bawah. Tidak perlu tombol tutup.
///
/// [builder] menerima [ScrollController] yang wajib dipasang ke daftar di
/// dalamnya, supaya gulir dan tarik lembar menyatu.
Future<T?> showYbHalfSheet<T>(
  BuildContext context, {
  required Widget Function(BuildContext context, ScrollController controller)
  builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.5,
    minChildSize: 0.3,
    maxChildSize: 0.92,
    snap: true,
    snapSizes: const [0.5],
    builder: (context, controller) =>
        SafeArea(top: false, child: builder(context, controller)),
  ),
);
