import 'package:flutter/material.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';

/// Tampilan tombol pembuka [YbPullDown].
enum YbPullDownStyle {
  /// Seperti kolom isian (formulir).
  field,

  /// Tombol pil kecil, misalnya pemilih bulan di atas daftar.
  pill,

  /// Pil limau di atas foto atau biru malam.
  accent,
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

/// Pilihan dari daftar pendek: menu muncul menempel di tombolnya, bukan lembar
/// dari bawah, dan pilihan yang aktif ditandai centang di kiri. iOS mengikuti
/// "Pull-down buttons" di Apple HIG, Android mengikuti menu Material.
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

  /// Nama kolom untuk pembaca layar, misalnya "Topik artikel".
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
    final pill = style != YbPullDownStyle.field;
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
      // Di atas menu bawah dan bar tombol, bukan di baliknya.
      useRootOverlay: true,
      menuChildren: [
        for (final (i, (v, l)) in options.indexed) ...[
          if (i > 0) ybPullDownDivider(),
          MenuItemButton(
            onPressed: () => onChanged(v),
            style: ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(menuWidth, ybMinTap)),
              // Pilihan yang panjang turun baris, bukan keluar layar.
              maximumSize: WidgetStatePropertyAll(
                Size(pill ? 280 : menuWidth, double.infinity),
              ),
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
        if (style == YbPullDownStyle.accent) return _accent(label, toggle);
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
          ybIos ? Icons.unfold_more_rounded : Icons.arrow_drop_down_rounded,
          size: ybIos ? (pill ? 18 : 20) : 24,
          color: YbColors.muted,
        );
        return Semantics(
          button: true,
          label: [?semanticLabel, label ?? placeholder].join(', '),
          excludeSemantics: true,
          onTap: toggle,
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
                constraints: BoxConstraints(minHeight: pill ? ybMinTap : 52),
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

  Widget _accent(String? label, VoidCallback toggle) => Semantics(
    button: true,
    label: [?semanticLabel, label ?? placeholder].join(', '),
    excludeSemantics: true,
    onTap: toggle,
    // Pilnya 34, bidang sentuhnya tetap setinggi tombol lain.
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: toggle,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: ybMinTap),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
            decoration: ShapeDecoration(
              color: YbColors.accent,
              shape: const StadiumBorder(),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label ?? placeholder,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: YbText.body(
                      size: 13,
                      weight: FontWeight.w600,
                      color: YbColors.onAccent,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.arrow_drop_down_rounded,
                  size: 20,
                  color: YbColors.onAccent,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
