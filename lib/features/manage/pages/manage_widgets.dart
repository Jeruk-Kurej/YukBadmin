import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/motion.dart' show YbRollingText;
import '../../../core/widgets/yb_widgets.dart';

/// Membaca isian nominal. Null kalau kosong atau bukan angka.
int? parseRupiah(String input) {
  final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.isEmpty ? null : int.tryParse(digits);
}

/// Menulis nominal dengan titik ribuan saat diketik: "12000" jadi "12.000".
class RupiahInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final text = groupRupiah(int.parse(digits));
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Hiasan kolom nominal. "Rp" selalu terlihat; `prefixText` bawaan Flutter
/// baru muncul setelah kolomnya diisi dan sebelum itu meninggalkan ruang
/// kosong.
InputDecoration rupiahDecoration({String? hint, String? helper}) =>
    InputDecoration(
      hintText: hint,
      helperText: helper,
      helperMaxLines: 2,
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 16, right: 8),
        child: Text(
          'Rp',
          style: YbText.body(weight: FontWeight.w600, color: YbColors.muted),
        ),
      ),
      prefixIconConstraints: const BoxConstraints(),
    );

/// 12000 jadi "12.000" (tanpa "Rp").
String groupRupiah(int amount) {
  final s = amount.toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write('.');
    out.write(s[i]);
  }
  return out.toString();
}

/// "19.00"
String formatTimeOfDay(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

/// Membuka tautan di app lain. False kalau tautan tidak sah atau tidak ada app
/// yang bisa membukanya.
Future<bool> openExternal(Uri? uri) async {
  if (uri == null) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// Alamat web dari isian pengguna. Null kalau bukan alamat http atau https.
Uri? webUri(String input) {
  final text = input.trim();
  final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  if (uri == null ||
      !(uri.scheme == 'https' || uri.scheme == 'http') ||
      !uri.host.contains('.') ||
      text.contains(' ')) {
    return null;
  }
  return uri;
}

/// Membuka WhatsApp ke [number] (format 62...) dengan pesan terisi.
/// Mengembalikan false kalau WhatsApp tidak bisa dibuka.
Future<bool> openWhatsApp(String number, String message) =>
    openExternal(Uri.https('wa.me', '/$number', {'text': message}));

/// Bar tombol di bawah layar, kaca buram sampai tepi bawah seperti tab bar.
/// Pasang lewat [YbGlassBottomLayout] supaya isi lewat di baliknya.
class BottomActionBar extends StatelessWidget {
  const BottomActionBar({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return YbGlass.blurred(
      child: Container(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          12 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        decoration: BoxDecoration(
          color: YbGlass.fill,
          border: Border(top: BorderSide(color: YbGlass.edge, width: 0.5)),
        ),
        // Tombol utama di bar bawah bergaya stiker limau. Saat ditekan,
        // bayangannya menyusut seperti stiker yang ditekan.
        child: Theme(
          data: Theme.of(context).copyWith(
            filledButtonTheme: FilledButtonThemeData(
              style: _stickerButton.merge(
                Theme.of(context).filledButtonTheme.style,
              ),
            ),
          ),
          child: Row(children: children),
        ),
      ),
    );
  }

  static final _stickerButton =
      FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        disabledBackgroundColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        textStyle: YbText.body(size: 16, weight: FontWeight.w700),
      ).copyWith(
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? YbColors.muted
              : YbColors.onAccent,
        ),
        backgroundBuilder: (context, states, child) {
          final disabled = states.contains(WidgetState.disabled);
          final offset = disabled
              ? Offset.zero
              : states.contains(WidgetState.pressed)
              ? const Offset(1, 1)
              : const Offset(3, 4);
          return DecoratedBox(
            decoration: YbDepth.pop(
              disabled ? YbColors.line : YbColors.accent,
              radius: YbRadius.pill,
              offset: offset,
            ),
            child: child,
          );
        },
      );
}

/// Angka ringkas PB di Beranda pengurus: angkanya besar, artinya di bawahnya.
/// Pengenalan app memakai kotak yang sama sebagai contoh.
class PbNumbers extends StatelessWidget {
  const PbNumbers(this.numbers, {super.key});

  /// Angka dan artinya, dari kiri ke kanan.
  final List<(String, String)> numbers;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: YbBrand.nightRaised,
      borderRadius: BorderRadius.circular(YbRadius.lg),
      border: Border.all(color: YbColors.onNight.withValues(alpha: 0.12)),
    ),
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: IntrinsicHeight(
      child: Row(
        children: [
          for (final (i, (value, label)) in numbers.indexed) ...[
            if (i > 0)
              VerticalDivider(
                width: 1,
                color: YbColors.onNight.withValues(alpha: 0.16),
              ),
            Expanded(child: _number(value, label)),
          ],
        ],
      ),
    ),
  );

  Widget _number(String value, String label) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: YbRollingText(
          value,
          style: YbText.score(size: 26, color: YbColors.onNight),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: YbText.body(
              size: 13,
              color: YbColors.onNight.withValues(alpha: 0.75),
            ),
            softWrap: false,
          ),
        ),
      ),
    ],
  );
}

/// Judul bagian bernomor untuk formulir panjang: nomor di lingkaran stiker
/// limau, lalu judul bagian. Membuat formulir terasa seperti langkah.
class FormSection extends StatelessWidget {
  const FormSection(this.number, this.title, {super.key, this.first = false});

  final int number;
  final String title;

  /// Bagian pertama tidak butuh jarak tambahan di atasnya.
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 12, bottom: 14),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: YbDepth.pop(
                YbColors.accent,
                circle: true,
                offset: Offset.zero,
              ),
              child: Text(
                '$number',
                style: YbText.score(size: 16, color: YbColors.onAccent),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: YbText.display(size: 18))),
          ],
        ),
      ),
    );
  }
}

/// Isi halaman dengan bar bawah kaca ([bar]) yang mengambang di atasnya.
///
/// Tinggi bar dimasukkan ke `MediaQuery.padding.bottom` untuk [body], jadi
/// daftar di dalamnya cukup memakai `ybScrollBottom(context)` (dengan context
/// di bawah layout ini, misalnya lewat `Builder`) supaya item terakhir bisa
/// digulir sampai di atas bar. [bar] boleh null; susunan pohon tetap sama
/// supaya isian tidak hilang saat bar muncul atau hilang.
class YbGlassBottomLayout extends StatefulWidget {
  const YbGlassBottomLayout({super.key, required this.body, this.bar});

  final Widget body;
  final Widget? bar;

  @override
  State<YbGlassBottomLayout> createState() => _YbGlassBottomLayoutState();
}

class _YbGlassBottomLayoutState extends State<YbGlassBottomLayout> {
  double _barHeight = 0;

  void _onBarSize(Size size) {
    if (mounted && size.height != _barHeight) {
      setState(() => _barHeight = size.height);
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final height = widget.bar == null ? 0.0 : _barHeight;
    return Stack(
      children: [
        Positioned.fill(
          child: MediaQuery(
            data: mq.copyWith(
              padding: mq.padding.copyWith(
                bottom: math.max(mq.padding.bottom, height),
              ),
            ),
            child: widget.body,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _SizeReporter(
            onSize: _onBarSize,
            child: widget.bar ?? const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}

/// Melaporkan ukuran anaknya setelah tata letak (sekali per perubahan).
class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required this.onSize, super.child});

  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onSize);

  @override
  void updateRenderObject(BuildContext context, _RenderSizeReporter r) =>
      r.onSize = onSize;
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onSize);

  ValueChanged<Size> onSize;
  Size? _last;

  @override
  void performLayout() {
    super.performLayout();
    if (size == _last) return;
    _last = size;
    final s = size;
    WidgetsBinding.instance.addPostFrameCallback((_) => onSize(s));
  }
}

/// Label di atas kolom isian, dengan keterangan opsional di bawahnya.
/// Nama kolom atau kelompok pilihan di formulir. Semua formulir memakai ini
/// supaya bentuknya sama.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.optional = false});

  final String text;

  /// Menampilkan "(opsional)" abu-abu di samping nama, supaya pengguna tahu
  /// kolom ini boleh dilewati.
  final bool optional;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: Text(
          text,
          style: YbText.body(size: 14, weight: FontWeight.w600),
        ),
      ),
      if (optional) ...[
        const SizedBox(width: 5),
        Text('(opsional)', style: YbText.label()),
      ],
    ],
  );
}

class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.child,
    this.helper,
    this.optional = false,
  });

  final String label;
  final Widget child;
  final String? helper;

  final bool optional;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FieldLabel(label, optional: optional),
          const SizedBox(height: 8),
          child,
          if (helper != null) ...[
            const SizedBox(height: 4),
            Text(helper!, style: YbText.label()),
          ],
        ],
      ),
    );
  }
}

/// Kolom yang isinya dipilih, bukan diketik (tanggal, jam). Bentuknya sama
/// dengan kolom isian lain supaya satu formulir terlihat satu keluarga.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.icon,
    required this.text,
    required this.onTap,
    this.empty = false,
  });

  final IconData icon;
  final String text;
  final VoidCallback onTap;

  /// Belum dipilih: [text] tampil abu-abu seperti contoh isian.
  final bool empty;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onTap,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(52),
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      backgroundColor: YbColors.surface,
      foregroundColor: YbColors.ink,
      side: BorderSide(color: YbColors.control),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(YbRadius.md),
      ),
    ),
    icon: Icon(icon, size: 20, color: YbColors.muted),
    label: Text(
      text,
      style: YbText.body(
        size: 16,
        color: empty ? YbColors.muted : YbColors.ink,
      ),
    ),
  );
}

/// Pesan galat untuk pilihan yang bukan kolom teks (chip, jadwal).
class FieldError extends StatelessWidget {
  const FieldError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      // Dibacakan begitu muncul.
      child: Semantics(
        liveRegion: true,
        child: Row(
          children: [
            Icon(Icons.error_outline, size: 16, color: YbColors.error),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                message,
                style: YbText.body(size: 13, color: YbColors.error),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bar atas halaman (Final Design v4): tombol kembali bulat di kiri, judul
/// kecil di tengah, aksi opsional di kanan. Tanpa tombol kembali, judul
/// tampil besar di kiri.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.trailing,
    this.back = true,
  });

  final String title;
  final Widget? trailing;
  final bool back;

  @override
  Widget build(BuildContext context) {
    if (!back) return YbPageTitle(title, trailing: trailing);
    // Kembali di kiri, judul di tengah, tombol aksi rapat ke kanan.
    return SizedBox(
      height: _headerHeight(context),
      child: NavigationToolbar(
        leading: const YbBackButton(),
        middle: Semantics(
          header: true,
          child: Text(
            title,
            style: YbText.body(size: 17, weight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        trailing: trailing,
        middleSpacing: 8,
      ),
    );
  }
}

/// Tinggi bilah atas: 52, atau lebih kalau teks HP besar.
double _headerHeight(BuildContext context, {int lines = 1}) =>
    math.max(52, MediaQuery.textScalerOf(context).scale(17) * 1.4 * lines + 4);

/// Kepala formulir terang (DESIGN.md §5a): judul di tengah, sejajar
/// tombol kembali, dan subjudul opsional di bawahnya. Tanpa ikon di atas judul.
class YbFormHeader extends StatelessWidget {
  const YbFormHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.back = true,
    this.onBack,
    this.trailing,
  });

  final String title;
  final String? subtitle;

  /// Tampilkan tombol kembali bulat di kiri.
  final bool back;

  /// Pengganti aksi kembali bawaan, misalnya kembali ke langkah sebelumnya.
  final VoidCallback? onBack;

  /// Aksi di kanan, misalnya "Lewati" atau tombol hapus.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _headerHeight(context, lines: 2),
          child: NavigationToolbar(
            leading: back ? YbBackButton(onPressed: onBack) : null,
            middle: Semantics(
              header: true,
              child: YbFitText(
                title,
                style: YbText.body(size: 17, weight: FontWeight.w600),
                minSize: 15,
                maxLines: 2,
                textAlign: TextAlign.center,
              ),
            ),
            trailing: trailing,
            middleSpacing: 8,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: YbText.body(color: YbColors.muted),
          ),
        ],
      ],
    );
  }
}

/// Kotak angka ringkasan, misalnya "24 Member".
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return YbCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(value, style: YbText.display(size: 24)),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: YbText.body(size: 13, color: YbColors.muted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// Dialog tanya untuk semua layar. iOS: kartu gaya iOS 26 bersudut 32 dengan
/// tombol pil berdampingan (bertumpuk kalau tulisannya panjang). Android:
/// dialog Material dengan tombol teks di kanan bawah. Parameternya sama
/// dengan `AlertDialog`, jadi tombol di [actions] cukup `TextButton` biasa.
class YbAlertCard extends StatelessWidget {
  const YbAlertCard({
    super.key,
    required this.title,
    this.content,
    this.actions = const [],
  });

  final Widget title;
  final Widget? content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    if (!ybIos) {
      return AlertDialog(
        title: title,
        content: content == null ? null : SingleChildScrollView(child: content),
        actions: actions,
      );
    }
    return Dialog(
      backgroundColor: YbColors.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: DefaultTextStyle(
                style: YbText.body(size: 18, weight: FontWeight.w700),
                child: title,
              ),
            ),
            if (content != null) ...[
              const SizedBox(height: 6),
              Flexible(
                child: SingleChildScrollView(
                  child: DefaultTextStyle(
                    style: YbText.body(size: 15, color: YbColors.muted),
                    child: content!,
                  ),
                ),
              ),
            ],
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 20),
              TextButtonTheme(
                data: TextButtonThemeData(
                  style: TextButton.styleFrom(
                    backgroundColor: YbColors.ink.withValues(alpha: 0.08),
                    foregroundColor: YbColors.primary,
                    minimumSize: const Size.fromHeight(48),
                    shape: const StadiumBorder(),
                    textStyle: YbText.body(size: 16, weight: FontWeight.w600),
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, box) => _fitsInRow(context, box.maxWidth)
                      ? Row(
                          children: [
                            for (final (i, a) in actions.indexed) ...[
                              if (i > 0) const SizedBox(width: 10),
                              Expanded(child: a),
                            ],
                          ],
                        )
                      // Bertumpuk: tindakan utama di atas, seperti alert iOS.
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, a) in actions.reversed.indexed) ...[
                              if (i > 0) const SizedBox(height: 8),
                              a,
                            ],
                          ],
                        ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Tombol di [YbAlertCard] muat berdampingan dalam satu baris tulisan.
extension on YbAlertCard {
  bool _fitsInRow(BuildContext context, double width) {
    final each = (width - 10 * (actions.length - 1)) / actions.length;
    for (final a in actions) {
      if (a is! ButtonStyleButton) continue;
      final child = a.child;
      if (child is! Text) continue;
      final painter = TextPainter(
        text: TextSpan(
          text: child.data,
          style: YbText.body(size: 16, weight: FontWeight.w600),
        ),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: TextDirection.ltr,
      )..layout();
      final needed = painter.width + 24;
      painter.dispose();
      if (needed > each) return false;
    }
    return true;
  }
}

Future<bool> _ybAlert(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Batal',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.4),
    // Alert iOS hanya ditutup lewat tombolnya.
    barrierDismissible: !ybIos,
    builder: (context) => YbAlertCard(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelLabel, textAlign: TextAlign.center),
        ),
        TextButton(
          style: destructive
              ? TextButton.styleFrom(foregroundColor: YbColors.error)
              : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel, textAlign: TextAlign.center),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Tanya ulang sebelum tindakan yang tidak bisa dibatalkan.
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Batal',
}) => _ybAlert(
  context,
  title: title,
  message: message,
  confirmLabel: confirmLabel,
  cancelLabel: cancelLabel,
  destructive: true,
);

/// Tanya dulu sebelum membuka alur besar (misalnya mendaftarkan PB).
/// Mengembalikan true kalau pengguna memilih lanjut.
Future<bool> confirmProceed(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Batal',
}) => _ybAlert(
  context,
  title: title,
  message: message,
  confirmLabel: confirmLabel,
  cancelLabel: cancelLabel,
);

/// Memeriksa isian tahun berdiri. Kosong boleh; kalau diisi harus tahun
/// yang masuk akal dan tidak melewati [thisYear].
String? foundedYearError(String input, int thisYear) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final year = int.tryParse(text);
  if (year == null || year < 1950 || year > thisYear) {
    return 'Isi tahun antara 1950 dan $thisYear, atau kosongkan.';
  }
  return null;
}

/// Kuota pemain sesi: boleh kosong (tanpa batas), selain itu 1 sampai 200.
String? quotaError(String? text) {
  final v = (text ?? '').trim();
  if (v.isEmpty) return null;
  final n = int.tryParse(v);
  if (n == null || n < 1) return 'Isi angka minimal 1, atau kosongkan.';
  if (n > 200) return 'Maksimal 200 pemain. Kosongkan kalau tanpa batas.';
  return null;
}

/// Kuota dari isian yang sudah lolos [quotaError]. Kosong berarti null.
int? parseQuota(String text) => int.tryParse(text.trim());

/// Memegang satu [TextEditingController] untuk dialog atau sheet. Controller
/// baru dibuang setelah animasi tutupnya selesai; membuangnya tepat setelah
/// `showDialog` kembali membuat app galat.
class TextControllerScope extends StatefulWidget {
  const TextControllerScope({
    super.key,
    required this.initialText,
    required this.builder,
  });

  final String initialText;
  final Widget Function(BuildContext context, TextEditingController controller)
  builder;

  @override
  State<TextControllerScope> createState() => _TextControllerScopeState();
}

class _TextControllerScopeState extends State<TextControllerScope> {
  late final _controller = TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controller);
}
