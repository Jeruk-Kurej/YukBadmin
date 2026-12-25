import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Tombol hapus: ikon tong sampah yang sama di seluruh app.
///
/// Merah di formulir. [quiet] abu-abu, untuk kartu dan baris yang berulang
/// supaya daftarnya tidak penuh warna merah. Di kepala biru malam pakai
/// [icon] dengan `YbNightIconButton`.
class YbDeleteButton extends StatelessWidget {
  const YbDeleteButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.quiet = false,
    this.outlined = false,
  });

  static const icon = Icons.delete_outline_rounded;

  /// Apa yang dihapus, misalnya "Hapus sampul". Dibacakan pembaca layar.
  final String tooltip;
  final VoidCallback? onPressed;
  final bool quiet;

  /// Lingkaran bergaris, untuk di samping tombol "Ganti".
  final bool outlined;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      foregroundColor: quiet ? YbColors.muted : YbColors.error,
      backgroundColor: outlined ? YbColors.surface : null,
      side: outlined ? BorderSide(color: YbColors.control) : null,
      fixedSize: const Size.square(44),
    ),
    icon: Icon(icon, size: quiet ? 20 : 22),
  );
}

/// Pesan singkat dengan "Batalkan", setelah sesuatu dihapus atau diubah.
void showYbUndo(
  ScaffoldMessengerState messenger,
  String message,
  VoidCallback undo,
) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 4),
      // Tanpa ini, pesan bertombol tidak pernah hilang sendiri.
      persist: false,
      action: SnackBarAction(label: 'Batalkan', onPressed: undo),
    ),
  );
