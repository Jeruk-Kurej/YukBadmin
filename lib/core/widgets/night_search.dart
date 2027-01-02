import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'yb_widgets.dart' show YbLoading;

/// Kolom cari setinggi 48. Di kepala biru malam ([onNight]) selalu putih; di
/// halaman biasa mengikuti warna kartunya.
class YbNightSearch extends StatelessWidget {
  const YbNightSearch({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.onSubmitted,
    this.busy = false,
    this.onNight = true,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String hint;

  /// Dipanggil juga dengan teks kosong saat pencariannya dihapus.
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Hasilnya masih dicari.
  final bool busy;
  final bool onNight;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final ink = onNight ? YbColors.onAccent : YbColors.ink;
    final muted = onNight ? YbPalette.light.muted : YbColors.muted;
    OutlineInputBorder border([BorderSide side = BorderSide.none]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(YbRadius.md),
          borderSide: side,
        );
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        controller: controller,
        autofocus: autofocus,
        textInputAction: TextInputAction.search,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        style: YbText.body(size: 16, color: ink),
        decoration: InputDecoration(
          // Mengecil di HP sempit, jadi contohnya tetap terbaca utuh.
          hint: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              hint,
              style: YbText.body(size: 15, color: muted),
              softWrap: false,
            ),
          ),
          filled: true,
          fillColor: onNight ? Colors.white : YbColors.surface,
          prefixIcon: Icon(Icons.search_rounded, size: 21, color: muted),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: border(),
          enabledBorder: border(onNight ? BorderSide.none : YbDepth.hairline),
          focusedBorder: border(
            BorderSide(color: YbColors.primary, width: 1.5),
          ),
          suffixIcon: value.text.isEmpty
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (busy) YbLoading(radius: 9, color: muted),
                    IconButton(
                      tooltip: 'Hapus pencarian',
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () {
                        controller.clear();
                        onChanged('');
                      },
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
