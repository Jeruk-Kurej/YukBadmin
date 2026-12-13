import 'package:flutter/cupertino.dart';

import '../../app/theme.dart';

/// Lembar pilihan gaya iOS: tiap baris langsung menjalankan pilihannya,
/// "Batal" terpisah di bawah. [destructive] mewarnai pilihan merah untuk
/// tindakan menghapus. Mengembalikan null kalau dibatalkan.
Future<T?> showYbActionSheet<T>(
  BuildContext context, {
  required String title,
  required String message,
  required List<({String label, T value})> actions,
  bool destructive = false,
}) => showCupertinoModalPopup<T>(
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
    message: Text(message, style: YbText.body(size: 13, color: YbColors.muted)),
    actions: [
      for (final a in actions)
        CupertinoActionSheetAction(
          onPressed: () => Navigator.of(context).pop(a.value),
          child: Text(
            a.label,
            textAlign: TextAlign.center,
            style: YbText.body(
              size: 17,
              color: destructive ? YbColors.error : YbColors.primaryDark,
            ),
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
