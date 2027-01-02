import 'dart:async' show Timer;
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart'
    show CupertinoActivityIndicator, CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart'
    show FilteringTextInputFormatter, HapticFeedback;
import 'package:intl/intl.dart';

import '../../app/platform.dart';
import '../../app/theme.dart';
import 'batch_paint.dart';
import 'court_scene.dart' show YbCourtScene;
import 'fit_text.dart';
import 'photo.dart';
import 'yb_brand.dart' show ybTabReselected;

final _rupiah = NumberFormat.decimalPattern('id_ID');

/// "Rp150.000", atau "-Rp45.000" kalau minus.
String formatRupiah(int amount) =>
    '${amount < 0 ? '-' : ''}Rp${_rupiah.format(amount.abs())}';

/// "Senin", "Senin dan Rabu", "Senin, Rabu, dan Jumat".
String joinWords(List<String> words) => words.length < 3
    ? words.join(' dan ')
    : '${words.take(words.length - 1).join(', ')}, dan ${words.last}';

/// "Rp150rb" atau "Rp1,25jt" untuk ruang sempit. Yang tidak bulat ditulis
/// lengkap.
String formatRupiahShort(int amount) => switch (amount) {
  >= 1000000 when amount % 10000 == 0 =>
    'Rp${_rupiah.format(amount / 1000000)}jt',
  >= 1000 && < 1000000 when amount % 1000 == 0 =>
    'Rp${_rupiah.format(amount ~/ 1000)}rb',
  _ => formatRupiah(amount),
};

enum YbTagTone {
  primary,
  primarySoft,
  accent,
  success,
  neutral,
  warning,
  error,
  pending,
}

/// Pasangan (latar, isi) untuk tiap [YbTagTone]; dipakai [YbTag] dan ikon
/// [YbListRow] supaya warna status selalu sama.
(Color, Color) _toneColors(YbTagTone tone) => switch (tone) {
  YbTagTone.primary => (YbColors.primary, YbColors.onPrimary),
  YbTagTone.primarySoft => (YbColors.primarySoft, YbColors.primaryDark),
  YbTagTone.accent => (YbColors.accentSoft, YbColors.ink),
  YbTagTone.success => (YbColors.successSoft, YbColors.success),
  YbTagTone.neutral => (YbColors.pendingSoft, YbColors.pending),
  YbTagTone.warning => (YbColors.warningSoft, YbColors.warning),
  YbTagTone.error => (YbColors.errorSoft, YbColors.error),
  YbTagTone.pending => (YbColors.pendingSoft, YbColors.pending),
};

/// Status uang (lunas, belum dibayar, menunggu dicek): cukup teks berwarna,
/// tanpa pil dan tanpa ikon. [YbTag] tetap untuk jenis dan kategori.
class YbStatusText extends StatelessWidget {
  const YbStatusText(
    this.text, {
    super.key,
    required this.tone,
    this.size = 13,
    this.textAlign,
  });

  final String text;
  final YbTagTone tone;
  final double size;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: textAlign,
    style: YbText.body(
      size: size,
      weight: FontWeight.w700,
      color: _toneColors(tone).$2,
    ),
  );
}

/// Label kecil bersudut, misalnya "Member tetap", "Lunas", "Belum bayar".
class YbTag extends StatelessWidget {
  const YbTag(
    this.text, {
    super.key,
    this.tone = YbTagTone.primarySoft,
    this.icon,
    this.pill = false,
  });

  final String text;
  final YbTagTone tone;
  final IconData? icon;

  /// Bulat penuh, untuk status di ujung baris daftar.
  final bool pill;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _toneColors(tone);
    return Container(
      padding: pill
          ? const EdgeInsets.symmetric(horizontal: 10, vertical: 5)
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(pill ? YbRadius.pill : 6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              style: YbText.body(size: 12, color: fg, weight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Pilihan pendek yang sama lebar dalam satu baris: hari Sen sampai Min, atau
/// level F sampai S. Isinya [YbChoiceChip] `round` atau kotak lain yang memakai
/// [YbChipTarget].
///
/// Celah antar kotak ikut menjadi area sentuh kotak di sampingnya, jadi tujuh
/// kotak tetap mudah ditekan di layar 360 dp. Kalau hurufnya terlalu besar
/// untuk layarnya, dibagi menjadi dua baris.
class YbEqualChips extends StatelessWidget {
  const YbEqualChips({super.key, required this.children, this.letters = 3});

  final List<Widget> children;

  /// Panjang tulisan terpanjang, untuk menghitung cukup tidaknya satu baris.
  final int letters;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = children.length;
      // Kotak paling tepi hanya mendapat celah di satu sisi. Di layar sempit
      // celahnya dirapatkan sampai kotak itu tetap 44 dp.
      final gap = ((box.maxWidth / n - 44) / ((n - 1) / n - 0.5)).clamp(
        4.0,
        8.0,
      );
      // Tulisan terlebar, "Kam", selebar 0,72 kali ukuran hurufnya.
      final text =
          MediaQuery.textScalerOf(context).scale(YbChoiceChip._size(letters)) *
          0.72 *
          letters;
      final fits = text + 6 <= (box.maxWidth - gap * (n - 1)) / n;
      final perRow = fits ? n : (n / 2).ceil();
      final cell = (box.maxWidth - gap * (perRow - 1)) / perRow;
      Widget at(int i) {
        final side = EdgeInsets.only(
          left: i % perRow == 0 ? 0 : gap / 2,
          right: i % perRow == perRow - 1 ? 0 : gap / 2,
        );
        return SizedBox(
          width: cell + side.horizontal,
          child: _ChipGap(gap: side, child: children[i]),
        );
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gap,
        children: [
          for (var from = 0; from < n; from += perRow)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = from; i < n && i < from + perRow; i++) at(i),
              ],
            ),
        ],
      );
    },
  );
}

/// Separuh celah di kiri dan kanan sebuah kotak di [YbEqualChips].
class _ChipGap extends InheritedWidget {
  const _ChipGap({required this.gap, required super.child});

  final EdgeInsets gap;

  @override
  bool updateShouldNotify(_ChipGap old) => gap != old.gap;
}

/// Area sentuh sebuah kotak pilihan: kotaknya sendiri, ditambah separuh celah
/// di sampingnya kalau berada di [YbEqualChips].
class YbChipTarget extends StatelessWidget {
  const YbChipTarget({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  /// Dibacakan pembaca layar.
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final gap = context.dependOnInheritedWidgetOfExactType<_ChipGap>()?.gap;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: gap == null
          ? child
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Padding(padding: gap, child: child),
            ),
    );
  }
}

/// Chip pilihan yang bisa dinyalakan dan dimatikan. Yang dipilih terisi
/// penuh: gelap di mode terang, terang di mode gelap.
class YbChoiceChip extends StatelessWidget {
  const YbChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.round = false,
    this.semanticLabel,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  /// Kotak persegi untuk label sangat pendek: level F–S, hari, ukuran sepatu.
  final bool round;

  /// Bacaan untuk pembaca layar kalau [label] singkatan, misalnya "Senin".
  final String? semanticLabel;

  /// Ukuran huruf di kotak persegi. Nama hari lebih kecil supaya tujuh hari
  /// muat satu baris.
  static double _size(int letters) => letters > 2 ? 14 : 17;

  @override
  Widget build(BuildContext context) {
    if (round) return _square();
    final fg = selected ? YbColors.surface : YbColors.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: semanticLabel ?? label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? YbColors.ink : YbColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: selected
              ? BorderSide.none
              : BorderSide(color: YbDepth.choiceEdge),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: ybMinTap),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      style: YbText.body(
                        size: 14,
                        color: fg,
                        weight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _square() {
    return YbChipTarget(
      label: semanticLabel ?? label,
      selected: selected,
      onTap: onTap,
      child: Material(
        color: selected ? YbColors.ink : YbColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: selected
              ? BorderSide.none
              : BorderSide(color: YbDepth.choiceEdge),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: 48, minWidth: ybMinTap),
            // widthFactor membuat kotak selebar isinya di dalam Wrap; di dalam
            // Expanded lebarnya tetap mengikuti induk.
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: YbText.body(
                      size: _size(label.length),
                      weight: FontWeight.w600,
                      color: selected ? YbColors.surface : YbColors.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Gaya kartu dan daftar: [edged] putih bertepi tipis (bawaan, juga [soft] di
/// formulir), [sticker] tepi tegas dan bayangan padat (hanya untuk satu
/// sorotan), [board] papan skor: isi biru malam (teks di dalamnya memakai
/// [YbColors.onNight] dan aksen limau).
enum YbCardLook { soft, sticker, edged, board }

/// Kartu putih bersudut besar, wadah dasar hampir semua isi.
class YbCard extends StatelessWidget {
  const YbCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.highlight = false,
    this.edgeColor,
    this.look = YbCardLook.edged,
    this.shadowOffset = const Offset(0, 4),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// Tepi biru malam untuk kartu yang perlu ditindak, misalnya undangan yang
  /// belum dijawab.
  final bool highlight;

  /// Garis tepi tebal berwarna sebagai penanda status, misalnya PB yang
  /// sudah diikuti.
  final Color? edgeColor;

  final YbCardLook look;

  /// Geser bayangan padat untuk [YbCardLook.sticker].
  final Offset shadowOffset;

  @override
  Widget build(BuildContext context) {
    final side = edgeColor != null
        ? BorderSide(color: edgeColor!, width: 2)
        : highlight || look == YbCardLook.sticker
        ? BorderSide(color: YbDepth.popEdge, width: 1.5)
        : look == YbCardLook.board
        ? BorderSide.none
        : YbDepth.hairline;
    // Bayangan di luar Material supaya tidak ikut terpotong sudutnya.
    final box = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(YbRadius.lg),
        boxShadow: look == YbCardLook.sticker
            ? [BoxShadow(color: YbDepth.popEdge, offset: shadowOffset)]
            : null,
      ),
      child: Material(
        color: look == YbCardLook.board ? YbColors.night : YbColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(YbRadius.lg),
          side: side,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    // Ruang di kanan bawah supaya bayangan padat tidak terpotong.
    if (look != YbCardLook.sticker) return box;
    return Padding(
      padding: EdgeInsets.only(right: shadowOffset.dx, bottom: shadowOffset.dy),
      child: box,
    );
  }
}

/// Kelompok baris seperti daftar pengaturan iOS: satu kartu, baris dipisah
/// garis tipis.
class YbGroup extends StatelessWidget {
  const YbGroup({
    super.key,
    required this.children,
    this.look = YbCardLook.edged,
    this.highlight = false,
    this.dividerInset = 14,
  });

  final List<Widget> children;

  /// Lihat [YbCard.highlight].
  final bool highlight;

  final YbCardLook look;

  /// Jarak garis pemisah dari tepi kartu.
  final double dividerInset;

  @override
  Widget build(BuildContext context) {
    final group = Material(
      color: YbColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(YbRadius.lg),
        side: highlight || look == YbCardLook.sticker
            ? BorderSide(color: YbDepth.popEdge, width: 1.5)
            : YbDepth.hairline,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: dividerInset,
                endIndent: dividerInset,
                color: YbColors.line,
              ),
            child,
          ],
        ],
      ),
    );
    // Lapisan sendiri: saat halaman digulir cukup digeser, tidak digambar
    // ulang.
    if (look != YbCardLook.sticker) return RepaintBoundary(child: group);
    // Ruang kanan bawah untuk bayangan padat, supaya lebarnya sejajar dengan
    // kartu stiker lain di layar yang sama.
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(YbRadius.lg),
          boxShadow: [
            BoxShadow(color: YbDepth.popEdge, offset: const Offset(0, 4)),
          ],
        ),
        child: group,
      ),
    );
  }
}

/// Daftar tanpa kotak: barisnya dipisah garis tipis selebar isi halaman.
class YbFlatList extends StatelessWidget {
  const YbFlatList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, child) in children.indexed) ...[
        if (i > 0) Divider(height: 1, color: YbColors.line),
        child,
      ],
    ],
  );
}

/// Satu baris di [YbGroup]: ikon atau avatar, judul, keterangan, dan ujung
/// kanan (panah, label, atau tombol).
class YbListRow extends StatelessWidget {
  const YbListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.footer,
    this.tag,
    this.icon,
    this.leading,
    this.trailing,
    this.onTap,
    this.chevron,
    this.iconTone = YbTagTone.primarySoft,
    this.subtitleMaxLines = 2,
    this.flat = false,
  });

  final String title;
  final String? subtitle;

  /// Baris ketiga di bawah [subtitle], misalnya status yang teksnya panjang.
  final Widget? footer;

  /// Label status di kanan ([YbTag]). Di layar kecil turun ke bawah tulisan.
  final Widget? tag;
  final IconData? icon;

  /// Warna [icon]. Bawaan biru; ikon yang menyatakan status memakai warna
  /// status yang sama dengan [YbTag].
  final YbTagTone iconTone;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Panah ke kanan. Bawaan: tampil kalau baris bisa ditekan dan tidak ada
  /// [trailing].
  final bool? chevron;

  /// Batas baris [subtitle]. Null untuk isi yang harus terbaca utuh, misalnya
  /// nomor dan nama rekening.
  final int? subtitleMaxLines;

  /// Baris tanpa kotak (lihat [YbFlatList]): isinya rata dengan tepi halaman.
  final bool flat;

  @override
  Widget build(BuildContext context) {
    final compact = ybCompact(context);
    final titleStyle = YbText.body(size: 15, weight: FontWeight.w600);
    final showChevron =
        chevron ?? (onTap != null && trailing == null && tag == null);
    final iconColor =
        iconTone == YbTagTone.primarySoft || iconTone == YbTagTone.primary
        ? YbColors.primary
        : _toneColors(iconTone).$2;
    final lead =
        leading ??
        (icon == null
            ? null
            : SizedBox(
                key: const Key('yb-row-icon'),
                width: 26,
                child: Icon(icon, size: 23, color: iconColor),
              ));
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: flat ? 0 : 14,
            vertical: 11,
          ),
          child: Row(
            children: [
              if (lead != null) ...[lead, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Kata yang panjang (misalnya nama orang) mengecil, tidak
                    // patah di tengah. Judul biasa memakai Text supaya baris
                    // ini tetap bisa diukur di dalam layar kosong.
                    if (compact ||
                        title.split(' ').any((word) => word.length > 11))
                      YbFitText(
                        title,
                        style: titleStyle,
                        minSize: 11,
                        maxLines: 3,
                      )
                    else
                      Text(
                        title,
                        style: titleStyle,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: YbText.body(size: 13, color: YbColors.muted),
                        maxLines: switch (subtitleMaxLines) {
                          final max? when compact => max + 2,
                          final max => max,
                        },
                        // Elipsis tanpa batas baris justru memotong di baris
                        // pertama.
                        overflow: subtitleMaxLines == null
                            ? null
                            : TextOverflow.ellipsis,
                      ),
                    ],
                    if (footer != null) ...[const SizedBox(height: 2), footer!],
                    if (tag != null && compact) ...[
                      const SizedBox(height: 6),
                      tag!,
                    ],
                  ],
                ),
              ),
              if (tag != null && !compact) ...[const SizedBox(width: 10), tag!],
              if (trailing != null) ...[const SizedBox(width: 10), trailing!],
              if (showChevron) ...[
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  color: YbColors.muted,
                  size: 22,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Judul seksi 18 px, dengan tautan opsional di kanan ("Lihat semua").
/// Polos tanpa hiasan, seperti judul seksi HIG: ukuran dan tebal huruf
/// sudah cukup menandai awal seksi.
class YbSectionTitle extends StatelessWidget {
  const YbSectionTitle(
    this.text, {
    super.key,
    this.size = 18,
    this.action,
    this.onAction,
  });

  final String text;
  final double size;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final title = Semantics(
      header: true,
      child: Text(text, style: YbText.display(size: size)),
    );
    if (action == null) return title;
    // Kalau tidak muat sebaris, tautannya turun ke bawah judul.
    return OverflowBar(
      alignment: MainAxisAlignment.spaceBetween,
      children: [
        title,
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            foregroundColor: YbColors.primary,
            padding: const EdgeInsets.only(left: 8),
            minimumSize: const Size(44, 44),
            textStyle: YbText.body(size: 14, weight: FontWeight.w600),
          ),
          child: Text(action!),
        ),
      ],
    );
  }
}

/// Tautan bergaris bawah di antara isi halaman, misalnya "Punya lomba?
/// Promosikan di sini".
class YbTextLink extends StatelessWidget {
  const YbTextLink({
    super.key,
    this.icon,
    this.lead,
    required this.label,
    required this.onPressed,
    this.gutter = 0,
  });

  final IconData? icon;

  /// Pembuka yang tidak bergaris bawah.
  final String? lead;
  final String label;
  final VoidCallback onPressed;

  /// Area sentuh di kiri dan kanan tulisannya.
  final double gutter;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 10),
        minimumSize: Size(48, ybMinTap),
        alignment: Alignment.centerLeft,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: YbColors.primary),
            const SizedBox(width: 6),
          ],
          // Kalau tidak muat sebaris, tautannya turun utuh.
          Flexible(
            child: Wrap(
              spacing: 4,
              children: [
                if (lead case final lead?)
                  Text(
                    lead,
                    style: YbText.body(size: 15, color: YbColors.muted),
                  ),
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: YbText.body(
                    size: 15,
                    weight: FontWeight.w700,
                    color: YbColors.primary,
                  ).copyWith(decoration: TextDecoration.underline),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Tombol sebaris yang selalu sama lebar dan sama tinggi. Dengan huruf HP yang
/// sangat besar, tombolnya bersusun supaya tulisannya sama besar.
class YbButtonRow extends StatelessWidget {
  const YbButtonRow(this.buttons, {super.key});

  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => ybStacked(context)
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: buttons,
        )
      : IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [for (final b in buttons) Expanded(child: b)],
          ),
        );
}

/// Kontrol segmen untuk 2–3 pilihan tetap, misalnya "Ikut / Tidak ikut".
class YbSegmented<T> extends StatelessWidget {
  const YbSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<(T, String, IconData?)> options;
  final T? selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _track);

  Widget _track(BuildContext context, BoxConstraints box) {
    // Di layar sempit berhuruf besar, tulisan yang utuh lebih penting daripada
    // ikonnya.
    final width = MediaQuery.sizeOf(context).width;
    final roomy =
        options.length < 3 ||
        width / MediaQuery.textScalerOf(context).scale(1) >= 300;
    final icons = roomy && options.any((o) => o.$3 != null);
    // Semua pilihan sama besar hurufnya: jalur 6, isi 16, ikon 24.
    final size = ybFitSize(
      context,
      [for (final o in options) o.$2],
      YbText.body(size: 14, weight: FontWeight.w600),
      (box.maxWidth - 6) / options.length - 16 - (icons ? 24 : 0),
      min: 11,
    );
    // Jalur abu-abu; pilihan aktif terisi gelap, sama seperti chip pilihan
    // ([YbChoiceChip]).
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: YbColors.pendingSoft,
        borderRadius: BorderRadius.circular(YbRadius.md),
      ),
      child: Row(
        children: [
          for (final (value, label, icon) in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == selected,
                label: label,
                excludeSemantics: true,
                onTap: () => onChanged(value),
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  decoration: BoxDecoration(
                    color: value == selected
                        ? YbColors.ink
                        : YbColors.ink.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => onChanged(value),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: ybMinTap),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (icon != null && roomy) ...[
                                Icon(
                                  icon,
                                  size: 18,
                                  color: value == selected
                                      ? YbColors.surface
                                      : YbColors.pending,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: Text(
                                  label,
                                  style: YbText.body(
                                    size: size,
                                    weight: value == selected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: value == selected
                                        ? YbColors.surface
                                        : YbColors.pending,
                                  ),
                                  textScaler: TextScaler.noScaling,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Sakelar sesuai platform. iOS: `CupertinoSwitch`, jalur hijau saat menyala.
/// Android: `Switch` Material dengan warna app.
class YbSwitch extends StatelessWidget {
  const YbSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.onNight = false,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Di atas biru malam: jalurnya limau saat menyala, supaya tidak tenggelam.
  final bool onNight;

  @override
  Widget build(BuildContext context) {
    if (ybIos) {
      return CupertinoSwitch(
        value: value,
        activeTrackColor: onNight ? YbColors.accent : YbColors.success,
        inactiveTrackColor: (onNight ? YbColors.onNight : YbColors.ink)
            .withValues(alpha: onNight ? 0.3 : 0.16),
        thumbColor: onNight && value ? YbColors.night : Colors.white,
        onChanged: onChanged,
      );
    }
    if (!onNight) return Switch(value: value, onChanged: onChanged);
    final off = YbColors.onNight.withValues(alpha: 0.75);
    WidgetStateProperty<Color> colors(Color on, Color off) =>
        WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? on : off,
        );
    return Switch(
      value: value,
      onChanged: onChanged,
      thumbColor: colors(YbColors.night, off),
      trackColor: colors(YbColors.accent, Colors.transparent),
      trackOutlineColor: colors(Colors.transparent, off),
    );
  }
}

/// Baris dengan [YbSwitch]. Mengetuk seluruh baris juga mengubah nilainya.
class YbSwitchTile extends StatelessWidget {
  const YbSwitchTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
    this.contentPadding = EdgeInsets.zero,
    this.onNight = false,
  });

  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final EdgeInsetsGeometry contentPadding;

  /// Lihat [YbSwitch.onNight].
  final bool onNight;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    // Di layar kecil keterangannya selebar baris, tidak dijepit sakelar.
    final below = subtitle != null && ybCompact(context);
    final row = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [title, if (!below) ?subtitle],
          ),
        ),
        const SizedBox(width: 12),
        YbSwitch(value: value, onChanged: onChanged, onNight: onNight),
      ],
    );
    return MergeSemantics(
      child: InkWell(
        onTap: enabled ? () => onChanged!(!value) : null,
        child: Padding(
          padding: contentPadding,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: below
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [row, subtitle!],
                  )
                : row,
          ),
        ),
      ),
    );
  }
}

/// Angka-angka bersebelahan yang sama lebar, artinya di bawahnya, garis tipis
/// di antaranya. Semua artinya ditulis sama besar: sebisanya satu baris, lalu
/// dua baris, dan mengecil hanya kalau salah satu katanya tidak muat.
class YbStatRow extends StatelessWidget {
  const YbStatRow(this.stats, {super.key, this.labelColor, this.line});

  /// Angkanya, sudah bergaya, dan artinya.
  final List<(Widget, String)> stats;
  final Color? labelColor;
  final Color? line;

  static const _side = 6.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final style = YbText.body(size: 13, color: labelColor ?? YbColors.muted);
      final width =
          (box.maxWidth - stats.length + 1) / stats.length - _side * 2;
      double fit(Iterable<String> texts, double min) =>
          ybFitSize(context, texts, style, width, min: min);
      final labels = stats.map((s) => s.$2);
      var size = fit(labels, 0);
      if (size < MediaQuery.textScalerOf(context).scale(13) * 0.88) {
        size = fit(labels.expand((l) => l.split(' ')), 12);
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, (value, label)) in stats.indexed) ...[
              if (i > 0)
                VerticalDivider(width: 1, color: line ?? YbColors.line),
              Expanded(
                child: MergeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _side),
                    child: Column(
                      children: [
                        FittedBox(fit: BoxFit.scaleDown, child: value),
                        const SizedBox(height: 2),
                        Text(
                          label,
                          style: style.copyWith(fontSize: size),
                          textScaler: TextScaler.noScaling,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    },
  );
}

/// Satu baris [YbFacts].
typedef YbFact = ({String label, String value, Widget? action});

/// Tabel keterangan: nama di kiri, isinya di kanan, garis tipis di antaranya.
/// Untuk fakta yang hanya dibaca (aturan iuran, alamat). Baris yang membuka
/// sesuatu memakai [YbListRow] dengan ikon.
class YbFacts extends StatelessWidget {
  const YbFacts(this.facts, {super.key, this.labelWidth = 92});

  final List<YbFact> facts;

  /// Lebar kolom nama pada ukuran huruf biasa.
  final double labelWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final label = math.min(
        ybWithText(context, labelWidth),
        box.maxWidth * 0.38,
      );
      final muted = YbText.body(color: YbColors.muted);
      // Kata terpanjang tetap utuh ("WhatsApp"), semua nama sama besar.
      final size = ybFitSize(
        context,
        [for (final f in facts) ...f.label.split(' ')],
        muted,
        label,
        min: 12,
      );
      // Di layar kecil tombolnya turun ke bawah isi, supaya nomor rekening
      // tidak patah.
      final compact = ybCompact(context);
      final stacked = ybStacked(context);
      Widget row(YbFact fact) {
        final value = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (stacked) Text(fact.label, style: muted),
            Text(fact.value, style: YbText.body(weight: FontWeight.w600)),
            if (fact.action case final action? when compact) ...[
              const SizedBox(height: 8),
              action,
            ],
          ],
        );
        if (stacked) return value;
        return Row(
          crossAxisAlignment: fact.action == null || compact
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: label,
              child: Text(
                fact.label,
                style: muted.copyWith(fontSize: size),
                textScaler: TextScaler.noScaling,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: value),
            if (fact.action case final action? when !compact) ...[
              const SizedBox(width: 8),
              action,
            ],
          ],
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, fact) in facts.indexed) ...[
            if (i > 0) Divider(height: 1, color: YbColors.line),
            MergeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: row(fact),
                ),
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// Indikator memuat: roda jari-jari di iOS, lingkaran di Android.
class YbLoading extends StatelessWidget {
  const YbLoading({super.key, this.color, this.radius = 12});

  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat',
    child: ybIos
        ? CupertinoActivityIndicator(color: color, radius: radius)
        : SizedBox.square(
            dimension: radius * 2,
            child: CircularProgressIndicator(
              color: color,
              strokeWidth: math.max(2, radius / 5),
            ),
          ),
  );
}

/// Kerangka daftar kartu selama datanya benar-benar dimuat: blok kosong yang
/// berdenyut pelan di tempat kartunya nanti.
class YbListSkeleton extends StatefulWidget {
  const YbListSkeleton({super.key, this.itemHeight = 180, this.count = 3});

  final double itemHeight;
  final int count;

  @override
  State<YbListSkeleton> createState() => _YbListSkeletonState();
}

class _YbListSkeletonState extends State<YbListSkeleton>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true, min: 0.45);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat',
    child: FadeTransition(
      opacity: _pulse,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < widget.count; i++)
            Container(
              height: widget.itemHeight,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: YbColors.line,
                borderRadius: BorderRadius.circular(YbRadius.lg),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Jarak bawah untuk isi gulir di halaman tab.
///
/// Tab bar mengambang di atas isi (Scaffold `extendBody: true`), jadi isi
/// terlihat samar di balik kacanya. Scaffold memasukkan tinggi tab bar ke
/// `padding.bottom`, sehingga item terakhir tetap bisa digulir sampai di atas
/// tab bar. Di luar shell tab, nilainya hanya inset sistem.
double ybScrollBottom(BuildContext context, [double gap = 24]) =>
    MediaQuery.paddingOf(context).bottom + gap;

/// Satu tab di [YbTabBar]: ikon SF Symbols untuk iOS, ikon Material untuk
/// Android. Garis saat tidak aktif, isi saat aktif.
class YbTab {
  const YbTab({
    required this.cupertino,
    required this.cupertinoActive,
    required this.material,
    required this.materialActive,
    required this.label,
  });

  final IconData cupertino;
  final IconData cupertinoActive;
  final IconData material;
  final IconData materialActive;
  final String label;
}

/// Tanda di ikon tab: angka merah untuk yang perlu ditindak, titik biru untuk
/// kabar baru.
class YbTabBadge {
  const YbTabBadge.count(this.count);
  const YbTabBadge.news() : count = 0;

  final int count;

  /// Dibacakan setelah nama tabnya.
  String get spoken => count > 0 ? '$count perlu ditindak' : 'ada yang baru';
}

/// Ikon tab dengan [YbTabBadge] di pojok kanan atasnya.
class _Badged extends StatelessWidget {
  const _Badged({required this.badge, required this.child});

  final YbTabBadge? badge;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final badge = this.badge;
    if (badge == null) return child;
    final number = badge.count > 0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          right: number ? -13 : -4,
          top: number ? -8 : -3,
          child: Container(
            constraints: BoxConstraints(
              minWidth: number ? 24 : 14,
              minHeight: number ? 24 : 14,
            ),
            padding: EdgeInsets.symmetric(horizontal: number ? 5 : 0),
            alignment: number ? Alignment.center : null,
            decoration: BoxDecoration(
              color: number ? const Color(0xFFC8322B) : YbBrand.news,
              // Pinggiran sewarna bilahnya, supaya lepas dari ikonnya.
              border: Border.all(color: YbColors.surface, width: 2),
              borderRadius: BorderRadius.circular(YbRadius.pill),
            ),
            child: number
                ? Text(
                    badge.count > 9 ? '9+' : '${badge.count}',
                    textScaler: TextScaler.noScaling,
                    style: YbText.body(
                      size: 12,
                      weight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.2,
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

/// Tab bar pemain, pengurus, toko, dan admin. iOS: kaca mengambang. Android:
/// `NavigationBar` Material yang menempel di bawah. Pasang di Scaffold dengan
/// `extendBody: true` supaya isi lewat di baliknya.
///
/// Menekan tab yang sedang aktif mengembalikan halamannya ke atas.
class YbTabBar extends StatelessWidget {
  const YbTabBar({
    super.key,
    required this.tabs,
    required this.currentIndex,
    required this.onTap,
    this.itemKeys = const {},
    this.badges = const {},
  });

  final List<YbTab> tabs;

  /// Tanda per tab (indeks → tanda).
  final Map<int, YbTabBadge> badges;

  /// Penanda ikon aktif "kaca pembesar terisi": SF Symbols tidak punya versi
  /// isi untuk pencarian, jadi digambar sendiri.
  static const searchFill = IconData(0xF0000, fontFamily: 'YbSearchFill');
  final int currentIndex;
  final ValueChanged<int> onTap;

  /// Kunci per tab (indeks → kunci), misalnya untuk disorot tur.
  final Map<int, Key> itemKeys;

  void _tap(int i) {
    if (i == currentIndex) {
      ybTabReselected.fire();
    } else if (ybIos) {
      HapticFeedback.selectionClick();
    }
    onTap(i);
  }

  @override
  Widget build(BuildContext context) {
    if (!ybIos) return _material(context);
    return ColoredBox(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(YbRadius.pill),
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: YbGlass.blur,
                sigmaY: YbGlass.blur,
              ),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  // Kaca buram mengambang seperti tab bar iOS 26, sama
                  // tembusnya dengan bilah judul ringkas di atas.
                  color: YbGlass.fill,
                  borderRadius: BorderRadius.circular(YbRadius.pill),
                  border: Border.all(color: YbGlass.edge, width: 0.5),
                ),
                child: Stack(
                  children: [
                    // Satu kapsul yang bergeser ke tab aktif, seperti tab bar
                    // iOS 26, bukan kapsul yang muncul-hilang per tab.
                    Positioned.fill(
                      child: AnimatedAlign(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment(
                          tabs.length == 1
                              ? 0
                              : -1 + 2 * currentIndex / (tabs.length - 1),
                          0,
                        ),
                        child: FractionallySizedBox(
                          widthFactor: 1 / tabs.length,
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              // Kapsul kaca abu-abu yang bergeser.
                              color: YbColors.ink.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(
                                YbRadius.pill,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    LayoutBuilder(
                      builder: (context, box) => MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          textScaler: _labelScaler(context, box.maxWidth, 11),
                        ),
                        child: Row(
                          children: [
                            for (final (i, tab) in tabs.indexed)
                              Expanded(
                                child: _TabItem(
                                  key: itemKeys[i],
                                  icon: i == currentIndex
                                      ? tab.cupertinoActive
                                      : tab.cupertino,
                                  label: tab.label,
                                  badge: badges[i],
                                  selected: i == currentIndex,
                                  onTap: () => _tap(i),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

extension on YbTabBar {
  Widget _material(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: YbColors.surface,
      border: Border(top: BorderSide(color: YbColors.line)),
    ),
    child: LayoutBuilder(
      builder: (context, box) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: _labelScaler(context, box.maxWidth, 12)),
        child: NavigationBar(
          selectedIndex: currentIndex,
          onDestinationSelected: _tap,
          destinations: [
            for (final (i, tab) in tabs.indexed)
              NavigationDestination(
                key: itemKeys[i],
                icon: _Badged(badge: badges[i], child: Icon(tab.material)),
                selectedIcon: _Badged(
                  badge: badges[i],
                  child: Icon(tab.materialActive),
                ),
                label: tab.label,
                tooltip: '',
              ),
          ],
        ),
      ),
    ),
  );

  /// Nama tab tetap satu baris: skala teks HP dibatasi sampai nama terpanjang
  /// masih muat di lebar satu tab.
  TextScaler _labelScaler(BuildContext context, double width, double size) {
    final wanted = MediaQuery.textScalerOf(context).scale(size) / size;
    var fit = wanted;
    for (final tab in tabs) {
      final painter = TextPainter(
        text: TextSpan(
          text: tab.label,
          style: YbText.body(size: size, weight: FontWeight.w700),
        ),
        textDirection: Directionality.of(context),
      )..layout();
      fit = math.min(fit, (width / tabs.length - 8) / painter.width);
      painter.dispose();
    }
    return TextScaler.linear(fit);
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String label;
  final YbTabBadge? badge;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Tab aktif hanya diberi warna aksen, seperti tab bar iOS.
    final color = selected ? YbColors.primary : YbColors.muted;
    return Semantics(
      button: true,
      selected: selected,
      label: badge == null ? label : '$label, ${badge!.spoken}',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _Badged(
                  badge: badge,
                  child: icon == YbTabBar.searchFill
                      ? CustomPaint(
                          size: const Size.square(22),
                          painter: _SearchFillPainter(color),
                        )
                      : Icon(icon, color: color, size: 22),
                ),
                const SizedBox(height: 2),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  style: YbText.body(
                    size: 11,
                    color: color,
                    weight: selected ? FontWeight.w700 : FontWeight.w500,
                    height: 1.2,
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchFillPainter extends CustomPainter {
  const _SearchFillPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 22;
    final p = Paint()..color = color;
    canvas.drawCircle(Offset(9.5 * s, 9.5 * s), 8 * s, p);
    canvas.drawLine(
      Offset(14.5 * s, 14.5 * s),
      Offset(19.5 * s, 19.5 * s),
      p
        ..strokeWidth = 3.2 * s
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SearchFillPainter old) => old.color != color;
}

/// Judul besar halaman tab di latar terang, dengan tombol ikon di kanannya.
class YbPageTitle extends StatelessWidget {
  const YbPageTitle(this.title, {super.key, this.actions = const []});

  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(title, style: YbText.hero(size: 32)),
        ),
      ),
      ...actions,
    ],
  );
}

/// Tombol bulat untuk kembali di pojok kiri atas.
class YbBackButton extends StatelessWidget {
  const YbBackButton({super.key, this.onPressed, this.onPhoto = false});

  final VoidCallback? onPressed;

  /// Di atas foto: lingkaran gelap dengan panah putih.
  final bool onPhoto;

  @override
  Widget build(BuildContext context) {
    // Center: bilah atas memaksa tingginya, sehingga tanpa ini lingkarannya
    // jadi lonjong.
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: IconButton(
        tooltip: 'Kembali',
        onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
        style: IconButton.styleFrom(
          backgroundColor: onPhoto ? YbBrand.onPhoto : YbColors.surface,
          side: onPhoto ? BorderSide.none : YbDepth.hairline,
          fixedSize: const Size(44, 44),
        ),
        icon: Icon(
          ybBackIcon,
          size: 22,
          color: onPhoto ? Colors.white : YbColors.ink,
        ),
      ),
    );
  }
}

/// Warna lingkaran inisial. Tiap orang selalu dapat warna yang sama.
Color ybAvatarColor(String initials) {
  const colors = [
    Color(0xFFD5E88A),
    Color(0xFFA9C8F2),
    Color(0xFFFFD9A0),
    Color(0xFF8FD0B8),
    Color(0xFFF0B7A4),
    Color(0xFFC9BDF0),
  ];
  var sum = 0;
  for (final unit in initials.codeUnits) {
    sum = sum * 7 + unit;
  }
  return colors[sum % colors.length];
}

/// Avatar inisial berbentuk lingkaran.
class YbAvatar extends StatelessWidget {
  const YbAvatar(
    this.initials, {
    super.key,
    this.size = 44,
    this.accent = false,
    this.photoPath,
    this.zoomable = false,
    this.fill,
    this.ink,
  });

  final String initials;
  final double size;
  final bool accent;

  /// Warna lingkaran dan inisialnya, pengganti warna tetap orangnya. Misalnya
  /// abu untuk yang belum menjawab.
  final Color? fill;
  final Color? ink;

  /// Kalau true dan ada foto, tekan avatar untuk melihat fotonya lebih besar.
  final bool zoomable;

  /// Foto di perangkat. Kalau ada, inisial diganti foto.
  final String? photoPath;

  @override
  Widget build(BuildContext context) {
    final initialsCircle = _initialsCircle();
    if (photoPath == null) return initialsCircle;
    final photo = ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: YbPhoto(path: photoPath, fallback: initialsCircle, thumb: true),
      ),
    );
    if (!zoomable) return photo;
    return ZoomablePhoto(
      paths: [photoPath],
      label: 'Perbesar foto',
      place: PhotoPlace(corner: size / 2),
      child: photo,
    );
  }

  Widget _initialsCircle() {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill ?? (accent ? YbColors.accent : ybAvatarColor(initials)),
        shape: BoxShape.circle,
      ),
      // Lingkarannya tidak ikut membesar, jadi hurufnya juga tidak.
      child: Text(
        initials,
        textScaler: TextScaler.noScaling,
        style: YbText.score(size: size * 0.42, color: ink ?? YbColors.onAccent),
      ),
    );
  }
}

/// Tampilan kosong atau galat di antara isi halaman, dengan satu aksi lanjutan.
/// Untuk layar yang seluruhnya kosong pakai `YbCourtEmpty`.
class YbEmptyState extends StatelessWidget {
  const YbEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // Lapangan kecil dengan lencana di tengahnya.
      ClipRRect(
        borderRadius: BorderRadius.circular(YbRadius.lg),
        child: SizedBox(
          height: 148,
          child: YbCourtScene(
            horizon: 0.2,
            child: Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  color: Color(0xFFD5E88A),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 30, color: YbColors.onAccent),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      Semantics(
        header: true,
        child: Text(title, style: YbText.display(size: 20)),
      ),
      const SizedBox(height: 4),
      Text(message, style: YbText.body(color: YbColors.muted)),
      if (actionLabel != null) ...[
        const SizedBox(height: 16),
        FilledButton(onPressed: onAction, child: Text(actionLabel!)),
      ],
    ],
  );
}

/// Keadaan kosong yang ringkas untuk satu seksi di tengah halaman: lencana,
/// judul, dan satu keterangan.
class YbEmptyCard extends StatelessWidget {
  const YbEmptyCard({
    super.key,
    required this.badge,
    required this.title,
    required this.message,
    this.onTap,
  });

  /// Gambar di dalam lencananya.
  final Widget badge;
  final String title;
  final String message;

  /// Kalau diisi, seluruh kartunya ditekan dan bertanda panah.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => YbCard(
    look: YbCardLook.edged,
    padding: EdgeInsets.zero,
    onTap: onTap,
    child: Stack(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: YbColors.accentSoft,
                  borderRadius: BorderRadius.circular(YbRadius.md),
                ),
                child: badge,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: YbText.display(size: 18)),
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: YbText.body(size: 14, color: YbColors.muted),
                    ),
                  ],
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, color: YbColors.ink),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Potongan [items] untuk halaman ke-[page] (mulai 0) berisi [size] item.
/// Halaman di luar jangkauan digeser ke halaman terakhir.
List<T> ybPageSlice<T>(List<T> items, int page, int size) {
  if (items.isEmpty) return const [];
  final last = (items.length - 1) ~/ size;
  final p = page.clamp(0, last);
  final start = p * size;
  return items.sublist(start, (start + size).clamp(0, items.length));
}

/// Jumlah halaman untuk [count] item, minimal satu.
int ybPageCount(int count, int size) =>
    count == 0 ? 1 : (count - 1) ~/ size + 1;

/// Navigasi halaman untuk daftar panjang: panah kiri, "Halaman", kotak nomor
/// yang bisa diketik, "dari N", dan panah kanan. Kotaknya selalu di tengah dan
/// tidak bergeser saat halaman berganti. Tidak tampil kalau hanya satu halaman.
class YbPager extends StatefulWidget {
  const YbPager({
    super.key,
    required this.page,
    required this.pageCount,
    required this.onChanged,
  });

  /// Halaman aktif, mulai 0.
  final int page;
  final int pageCount;
  final ValueChanged<int> onChanged;

  @override
  State<YbPager> createState() => _YbPagerState();
}

class _YbPagerState extends State<YbPager> {
  late final _field = TextEditingController(text: '${_current + 1}');
  final _focus = FocusNode();
  Timer? _typing;
  String? _error;

  int get _current => widget.page.clamp(0, widget.pageCount - 1);

  @override
  void initState() {
    super.initState();
    // Nomor diterapkan saat kotak ditinggalkan: jeda mengetik, tombol
    // Lanjut di papan ketik lain, atau menekan di luar kotak.
    _focus.addListener(_onFocus);
  }

  void _onFocus() {
    if (!_focus.hasFocus && mounted) {
      _typing?.cancel();
      _submit(_field.text);
    }
  }

  /// Papan angka iOS tidak punya tombol Lanjut: nomor diterapkan sendiri
  /// setelah berhenti mengetik sebentar.
  void _onTyped(String _) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 900), () {
      if (mounted && _focus.hasFocus) _focus.unfocus();
    });
  }

  @override
  void didUpdateWidget(YbPager old) {
    super.didUpdateWidget(old);
    if (old.page != widget.page || old.pageCount != widget.pageCount) {
      _field.text = '${_current + 1}';
      _error = null;
    }
  }

  @override
  void dispose() {
    _typing?.cancel();
    _focus.removeListener(_onFocus);
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit(String text) {
    final trimmed = text.trim();
    // Kotak dikosongkan lalu ditinggal: kembalikan saja nomor semula.
    if (trimmed.isEmpty) {
      _field.text = '${_current + 1}';
      return;
    }
    final n = int.tryParse(trimmed);
    if (n == null || n < 1 || n > widget.pageCount) {
      setState(
        () => _error = 'Isi nomor halaman 1 sampai ${widget.pageCount}.',
      );
      _field.text = '${_current + 1}';
      return;
    }
    setState(() => _error = null);
    if (n - 1 != _current) widget.onChanged(n - 1);
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.pageCount;
    if (count <= 1) return const SizedBox.shrink();
    final current = _current;
    Widget arrow(IconData icon, String tip, int? target) => IconButton(
      tooltip: tip,
      onPressed: target == null ? null : () => widget.onChanged(target),
      icon: Icon(icon),
      style: IconButton.styleFrom(
        minimumSize: Size.square(ybMinTap),
        // Tanpa bantalan tambahan, supaya lebarnya sama dengan yang dihitung.
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const CircleBorder(),
        side: BorderSide(
          color: target == null ? YbColors.line : YbColors.control,
        ),
        foregroundColor: YbColors.ink,
        disabledForegroundColor: YbColors.muted.withValues(alpha: 0.4),
      ),
    );
    // Digabung dengan gaya bawaan, supaya lebar yang diukur sama persis dengan
    // yang digambar oleh Text.
    final style = DefaultTextStyle.of(context).style
        .merge(YbText.body(color: YbColors.muted));
    double widthOf(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width.ceilToDouble() + 1;
    }

    const before = 'Halaman';
    final after = 'dari $count';
    const gap = 10.0;
    // Kedua sisi sama lebar, jadi kotak nomor tepat di tengah.
    final side = math.max(widthOf(before), widthOf(after));
    final box = _boxWidth(count);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final room =
                (constraints.maxWidth - box - 2 * ybMinTap - 4 * gap) / 2;
            // Di layar sempit tulisannya mengecil bersama, bukan panahnya.
            final width = math.max(0.0, math.min(side, room));
            Widget label(String text, Alignment alignment) => SizedBox(
              width: width,
              // Sudah ikut dibacakan bersama kotak nomornya.
              child: ExcludeSemantics(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: alignment,
                  child: SizedBox(
                    width: side,
                    child: Text(
                      text,
                      maxLines: 1,
                      softWrap: false,
                      textAlign: alignment == Alignment.centerRight
                          ? TextAlign.right
                          : TextAlign.left,
                      style: style,
                    ),
                  ),
                ),
              ),
            );
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                arrow(
                  Icons.chevron_left_rounded,
                  'Halaman sebelumnya',
                  current > 0 ? current - 1 : null,
                ),
                const SizedBox(width: gap),
                label(before, Alignment.centerRight),
                const SizedBox(width: gap),
                _numberField(count, box),
                const SizedBox(width: gap),
                label(after, Alignment.centerLeft),
                const SizedBox(width: gap),
                arrow(
                  Icons.chevron_right_rounded,
                  'Halaman berikutnya',
                  current < count - 1 ? current + 1 : null,
                ),
              ],
            );
          },
        ),
        if (_error != null) ...[
          const SizedBox(height: 6),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: YbText.body(size: 13, color: YbColors.error),
          ),
        ],
      ],
    );
  }

  /// Lebar kotak nomor mengikuti jumlah angka di [count], bukan nomor yang
  /// sedang tampil, supaya tidak berubah-ubah.
  double _boxWidth(int count) => math.max(
    56,
    '$count'.length * MediaQuery.textScalerOf(context).scale(18) * 0.6 + 28,
  );

  /// Kotak limau berisi nomor halaman aktif.
  Widget _numberField(int count, double width) {
    final digit = MediaQuery.textScalerOf(context).scale(18);
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(YbRadius.md),
      borderSide: BorderSide(color: color, width: width),
    );
    final wrong = _error != null;
    return Semantics(
      label: 'Halaman ${_current + 1} dari $count. Ketik nomor untuk pindah.',
      textField: true,
      child: SizedBox(
        width: width,
        height: math.max(ybMinTap, digit * 1.05 + 20),
        child: TextField(
          controller: _field,
          focusNode: _focus,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.go,
          textAlign: TextAlign.center,
          textAlignVertical: TextAlignVertical.center,
          expands: true,
          maxLines: null,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: _onTyped,
          onSubmitted: (_) => _focus.unfocus(),
          onTapOutside: (_) => _focus.unfocus(),
          onTap: () => _field.selection = TextSelection(
            baseOffset: 0,
            extentOffset: _field.text.length,
          ),
          style: YbText.score(size: 18, color: YbColors.onAccent),
          cursorColor: YbColors.onAccent,
          decoration: InputDecoration(
            isCollapsed: true,
            // Ruang kursor di kanan dan ruang huruf di atas menggeser angka ke
            // kiri bawah; bantalan ini mengembalikannya tepat ke tengah.
            contentPadding: EdgeInsets.fromLTRB(11.5, 0, 8, digit * 0.12),
            filled: true,
            fillColor: YbColors.accent,
            enabledBorder: border(wrong ? YbColors.error : YbColors.accent, 1),
            focusedBorder: border(YbColors.ink, 1.5),
          ),
        ),
      ),
    );
  }
}

/// Menggulir sampai awal daftar terlihat, setelah halamannya diganti: tombol
/// halaman ada di bawah, jadi tanpa ini orang pertama tidak kelihatan.
void showListStart(GlobalKey key) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = key.currentContext;
    final target = context?.findRenderObject();
    if (context == null || target == null) return;
    // Bilah judul ringkas menutupi bagian atas isi, jadi awal daftar
    // diletakkan di bawahnya. Tingginya mengikuti [YbCollapsingTitle].
    final bar =
        MediaQueryData.fromView(View.of(context)).padding.top +
        math.max(56, MediaQuery.textScalerOf(context).scale(17) * 1.4 + 8);
    const gap = 8.0;
    final position = Scrollable.maybeOf(context)?.position;
    if (position == null) return;
    final offset =
        RenderAbstractViewport.of(target).getOffsetToReveal(target, 0).offset -
        bar -
        gap;
    // Di bawah kepala biru malam, awal daftar yang dekat puncak butuh
    // kepalanya terbuka sedikit; kalau tidak, bilah judul menutupinya.
    final outer = context
        .findAncestorStateOfType<NestedScrollViewState>()
        ?.outerController;
    if (offset < 0 && outer != null && outer.hasClients) {
      final head = outer.position;
      final to = math.max(0.0, head.maxScrollExtent + offset);
      if (position.pixels <= 0 && head.pixels <= to) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        head.jumpTo(to);
      } else {
        head.animateTo(
          to,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
      return;
    }
    final to = math.max(position.minScrollExtent, offset);
    if (position.pixels <= to) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      position.jumpTo(to);
    } else {
      position.animateTo(
        to,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  });
}

/// Kelompok baris ([YbGroup] bergaya stiker) yang dibagi per halaman, dengan
/// [YbPager] di bawahnya kalau isinya lebih dari [pageSize]. Halaman tetap saat
/// isinya bertambah atau berkurang, misalnya satu baris selesai diurus. Kalau
/// isinya disaring, beri `key` menurut saringannya supaya mulai lagi dari awal.
class YbPagedGroup<T> extends StatefulWidget {
  const YbPagedGroup({
    super.key,
    required this.items,
    required this.itemBuilder,
    this.pageSize = 10,
    this.flat = false,
  });

  final List<T> items;
  final Widget Function(T item) itemBuilder;
  final int pageSize;

  /// Tanpa kotak, lihat [YbFlatList].
  final bool flat;

  @override
  State<YbPagedGroup<T>> createState() => _YbPagedGroupState<T>();
}

class _YbPagedGroupState<T> extends State<YbPagedGroup<T>> {
  int _page = 0;
  final _start = GlobalKey();

  @override
  void didUpdateWidget(YbPagedGroup<T> old) {
    super.didUpdateWidget(old);
    // Halaman terakhir bisa habis: mundur ke halaman terakhir yang masih ada.
    final last = ybPageCount(widget.items.length, widget.pageSize) - 1;
    if (_page > last) _page = last;
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final size = widget.pageSize;
    final rows = [
      for (final item in ybPageSlice(items, _page, size))
        widget.itemBuilder(item),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        KeyedSubtree(
          key: _start,
          child: widget.flat
              ? YbFlatList(children: rows)
              : YbGroup(look: YbCardLook.edged, children: rows),
        ),
        if (items.length > size) ...[
          const SizedBox(height: 14),
          Center(
            child: YbPager(
              page: _page,
              pageCount: ybPageCount(items.length, size),
              onChanged: (p) {
                setState(() => _page = p);
                showListStart(_start);
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Motif jaring net badminton yang sangat samar untuk area kosong (sampul,
/// keadaan kosong, kartu ajakan). Hanya hiasan, tidak dibacakan.
class YbNetPattern extends StatelessWidget {
  const YbNetPattern({
    super.key,
    required this.color,
    this.cell = 14,
    this.fadeOut = false,
    this.fadeInFrom,
  });

  final Color color;
  final double cell;

  /// Memudar dari kiri sampai hilang di tepi kanan.
  final bool fadeOut;

  /// Baru muncul mulai bagian lebar ini (0–1), lalu makin jelas ke kanan.
  final double? fadeInFrom;

  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: CustomPaint(painter: _NetPainter(this)));
}

class _NetPainter extends CustomPainter {
  const _NetPainter(this.net);

  final YbNetPattern net;

  @override
  void paint(Canvas canvas, Size size) {
    final clear = net.color.withValues(alpha: 0);
    // Jaring miring 45°, seperti anyaman net dilihat dari dekat.
    paintNet(
      canvas,
      size,
      cell: net.cell,
      start: net.fadeInFrom == null ? net.color : clear,
      end: net.fadeOut ? clear : net.color,
      left: size.width * (net.fadeInFrom ?? 0),
    );
  }

  @override
  bool shouldRepaint(_NetPainter old) =>
      old.net.color != net.color ||
      old.net.cell != net.cell ||
      old.net.fadeOut != net.fadeOut ||
      old.net.fadeInFrom != net.fadeInFrom;
}
