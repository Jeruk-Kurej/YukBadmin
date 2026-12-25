import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';

/// Lembar pilihan: tiap baris langsung menjalankan pilihannya. iOS memakai
/// action sheet dengan "Batal" terpisah di bawah; Android memakai lembar bawah
/// berisi daftar, ditutup dengan tombol kembali atau menekan di luarnya.
///
/// [destructive] mewarnai semua pilihan merah; [destructiveValue] hanya satu
/// pilihan, misalnya "Hapus foto". Di iPhone pilihan merah itu ada di paling
/// atas, sesuai anjuran Apple. Ikonnya hanya tampil di Android; action sheet
/// iPhone memang tanpa ikon. Mengembalikan null kalau dibatalkan.
Future<T?> showYbActionSheet<T>(
  BuildContext context, {
  required String title,
  required String message,
  required List<({String label, IconData icon, T value})> actions,
  bool destructive = false,
  T? destructiveValue,
}) {
  bool red(T value) =>
      destructive || (destructiveValue != null && value == destructiveValue);
  Color color(T value) => red(value)
      ? YbColors.error
      : ybIos
      ? YbColors.primaryDark
      : YbColors.ink;
  if (!ybIos) {
    return showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(title, style: YbText.display(size: 20)),
                    ),
                    const SizedBox(height: 4),
                    Text(message, style: YbText.body(color: YbColors.muted)),
                  ],
                ),
              ),
              for (final a in actions)
                ListTile(
                  minTileHeight: 56,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  leading: Icon(
                    a.icon,
                    color: red(a.value) ? YbColors.error : YbColors.muted,
                  ),
                  title: Text(
                    a.label,
                    style: YbText.body(size: 16, color: color(a.value)),
                  ),
                  onTap: () => Navigator.of(context).pop(a.value),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
  return showCupertinoModalPopup<T>(
    context: context,
    builder: (context) => CupertinoActionSheet(
      title: Text(
        title,
        style: YbText.body(
          size: 15,
          weight: FontWeight.w700,
          color: YbColors.muted,
        ),
      ),
      message: Text(
        message,
        style: YbText.body(size: 13, color: YbColors.muted),
      ),
      actions: [
        for (final a in [
          ...actions.where((a) => red(a.value)),
          ...actions.where((a) => !red(a.value)),
        ])
          CupertinoActionSheetAction(
            onPressed: () => Navigator.of(context).pop(a.value),
            child: Text(
              a.label,
              textAlign: TextAlign.center,
              style: YbText.body(size: 17, color: color(a.value)),
            ),
          ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(
          'Batal',
          style: YbText.body(
            size: 17,
            weight: FontWeight.w700,
            color: YbColors.primaryDark,
          ),
        ),
      ),
    ),
  );
}
