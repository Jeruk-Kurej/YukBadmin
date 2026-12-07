import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// Tampilan tombol pembuka [YbPullDown].
enum YbPullDownStyle {
  /// Seperti kolom isian (formulir).
  field,

  /// Tombol pil kecil, misalnya pemilih area di atas daftar.
  pill,
}

/// Gaya menu pull-down bersama: kartu membulat dengan bayangan, tanpa
/// jarak dalam. Dipakai [YbPullDown] dan menu lain yang menempel di tombol.
MenuStyle ybPullDownMenuStyle() => MenuStyle(
  backgroundColor: WidgetStatePropertyAll(YbColors.surface),
  surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
  elevation: const WidgetStatePropertyAll(12),
  shadowColor: WidgetStatePropertyAll(Colors.black.withValues(alpha: 0.35)),
  padding: const WidgetStatePropertyAll(EdgeInsets.zero),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  ),
);

/// Garis pemisah tipis antarpilihan menu.
Widget ybPullDownDivider() =>
    Divider(height: 0.5, thickness: 0.5, color: YbColors.line);

/// Pilihan dari daftar pendek dengan pull-down menu gaya iOS (Apple HIG,
/// "Pull-down buttons"): menu muncul menempel di tombolnya, bukan lembar dari
/// bawah, dan pilihan yang aktif ditandai centang di kiri.
class YbPullDown<T> extends StatelessWidget {
  const YbPullDown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.icon,
    this.placeholder = 'Pilih',
    this.style = YbPullDownStyle.field,
    this.semanticLabel,
  });

  /// Pilihan sekarang. Null berarti belum dipilih.
  final T? value;

  /// Nilai dan teksnya, urut seperti di menu.
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final IconData? icon;
  final String placeholder;
  final YbPullDownStyle style;

  /// Nama kolom untuk pembaca layar, misalnya "Area main".
  final String? semanticLabel;

  String? get _label {
    for (final (v, l) in options) {
      if (v == value) return l;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final label = _label;
    final pill = style == YbPullDownStyle.pill;
    // Gaya kolom: menu selebar kolomnya, supaya tidak tampak terpotong.
    return LayoutBuilder(
      builder: (context, constraints) => _menu(
        label,
        pill,
        pill || !constraints.hasBoundedWidth ? 230 : constraints.maxWidth,
      ),
    );
  }

  Widget _menu(String? label, bool pill, double menuWidth) {
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: ybPullDownMenuStyle(),
      menuChildren: [
        for (final (i, (v, l)) in options.indexed) ...[
          if (i > 0) ybPullDownDivider(),
          MenuItemButton(
            onPressed: () => onChanged(v),
            style: ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(menuWidth, 46)),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 14),
              ),
              foregroundColor: WidgetStatePropertyAll(YbColors.ink),
              overlayColor: WidgetStatePropertyAll(
                YbColors.ink.withValues(alpha: 0.06),
              ),
            ),
            // Ruang centang selalu ada supaya teks tetap sejajar.
            leadingIcon: SizedBox(
              width: 20,
              child: v == value
                  ? Icon(Icons.check_rounded, size: 18, color: YbColors.ink)
                  : null,
            ),
            child: Text(l, style: YbText.body(size: 16, color: YbColors.ink)),
          ),
        ],
      ],
      builder: (context, controller, _) {
        void toggle() =>
            controller.isOpen ? controller.close() : controller.open();
        final text = Text(
          label ?? placeholder,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: YbText.body(
            size: pill ? 14 : 16,
            weight: pill ? FontWeight.w600 : FontWeight.w400,
            color: label == null ? YbColors.muted : YbColors.ink,
          ),
        );
        final chevron = Icon(
          Icons.unfold_more_rounded,
          size: pill ? 18 : 20,
          color: YbColors.muted,
        );
        return Semantics(
          button: true,
          label: [?semanticLabel, label ?? placeholder].join(', '),
          excludeSemantics: true,
          child: Material(
            color: YbColors.surface,
            shape: pill
                ? StadiumBorder(side: BorderSide(color: YbColors.line))
                : RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(YbRadius.md),
                    side: BorderSide(color: YbColors.control),
                  ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: toggle,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: pill ? 40 : 52),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: pill ? 12 : 14),
                  child: Row(
                    mainAxisSize: pill ? MainAxisSize.min : MainAxisSize.max,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: pill ? 18 : 20, color: YbColors.ink),
                        const SizedBox(width: 8),
                      ],
                      if (pill)
                        Flexible(child: text)
                      else
                        Expanded(child: text),
                      const SizedBox(width: 6),
                      chevron,
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
