import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'yb_widgets.dart' show YbLoading;

/// Kolom cari putih berbentuk pil di kepala biru malam.
class YbNightSearch extends StatelessWidget {
  const YbNightSearch({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.onSubmitted,
    this.busy = false,
  });

  final TextEditingController controller;
  final String hint;

  /// Dipanggil juga dengan teks kosong saat pencariannya dihapus.
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Hasilnya masih dicari.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border([BorderSide side = BorderSide.none]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(YbRadius.pill),
          borderSide: side,
        );
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        style: YbText.body(size: 16, color: YbColors.onAccent),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: YbText.body(color: YbPalette.light.muted),
          filled: true,
          fillColor: Colors.white,
          prefixIcon: Icon(Icons.search_rounded, color: YbColors.onAccent),
          border: border(),
          enabledBorder: border(),
          focusedBorder: border(
            BorderSide(color: YbColors.primary, width: 1.5),
          ),
          suffixIcon: value.text.isEmpty
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (busy)
                      YbLoading(radius: 9, color: YbPalette.light.muted),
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
