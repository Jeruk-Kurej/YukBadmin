import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/court_plan.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/motion.dart' show YbMotion, YbRollingText;
import '../../../core/widgets/nav_area.dart' show YbNavArea;
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/pb_models.dart' show FeeItem;
import '../data/manage_models.dart' show maxDue, maxSessionCourts;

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
  const BottomActionBar({super.key, required this.children, this.form = false});

  final List<Widget> children;

  /// Di formulir tombolnya rata: isiannya yang menonjol.
  final bool form;

  @override
  Widget build(BuildContext context) {
    return YbGlass.blurred(
      child: Container(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          (form ? 12 : 16) + MediaQuery.viewPaddingOf(context).bottom,
        ),
        decoration: BoxDecoration(
          color: YbGlass.fill,
          border: Border(top: BorderSide(color: YbGlass.edge, width: 0.5)),
        ),
        // Tombol utama di bar bawah bertepi tegas dan berbayangan padat. Saat
        // ditekan, bayangannya menyusut.
        child: form
            ? Row(children: children)
            : Theme(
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
        textStyle: YbText.body(size: 15, weight: FontWeight.w700),
      ).copyWith(
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? YbColors.muted
              : YbColors.onAccent,
        ),
        backgroundBuilder: (context, states, child) {
          final disabled = states.contains(WidgetState.disabled);
          final offset = states.contains(WidgetState.pressed)
              ? const Offset(0, 1)
              : const Offset(0, 4);
          return DecoratedBox(
            decoration: disabled
                ? BoxDecoration(
                    color: YbColors.quiet,
                    borderRadius: BorderRadius.circular(YbRadius.button),
                  )
                : YbDepth.pop(
                    YbColors.accent,
                    radius: YbRadius.button,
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
    child: YbStatRow(
      [
        for (final (value, label) in numbers)
          (
            YbRollingText(
              value,
              style: YbText.score(size: 26, color: YbColors.onNight),
            ),
            label,
          ),
      ],
      labelColor: YbColors.onNight.withValues(alpha: 0.75),
      line: YbColors.onNight.withValues(alpha: 0.16),
    ),
  );
}

/// Judul bagian bernomor untuk formulir panjang: nomor besar, lalu judul
/// bagian. Membuat formulir terasa seperti langkah.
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
            YbStepNumber(number),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: YbText.display(size: 18))),
          ],
        ),
      ),
    );
  }
}

/// Nomor bagian formulir.
class YbStepNumber extends StatelessWidget {
  const YbStepNumber(this.number, {super.key});

  final int number;

  @override
  Widget build(BuildContext context) =>
      Text('$number', style: YbText.score(size: 28, color: YbBrand.step));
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
    if (!mounted || size.height == _barHeight) return;
    setState(() => _barHeight = size.height);
    YbNavArea.liftMessages(context, size.height);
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

/// Nama kolom atau kelompok pilihan di formulir. Semua formulir memakai ini
/// supaya bentuknya sama.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.optional = false});

  final String text;

  /// Menampilkan "(opsional)" abu-abu di samping nama, supaya pengguna tahu
  /// kolom ini boleh dilewati.
  final bool optional;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 5,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(text, style: YbText.body(size: 14, weight: FontWeight.w600)),
      if (optional) Text('(opsional)', style: YbText.label()),
    ],
  );
}

/// Label di atas kolom isian, dengan keterangan di bawahnya kalau perlu.
///
/// Pembaca layar membacakan [label] bersama kolom teksnya, jadi yang terdengar
/// "Nama legenda", bukan hanya contoh isiannya.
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
    final typed = child is TextField || child is TextFormField;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            excluding: typed,
            child: FieldLabel(label, optional: optional),
          ),
          const SizedBox(height: 8),
          if (typed)
            Semantics(
              label: optional ? '$label, opsional' : label,
              child: child,
            )
          else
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
    this.icon,
    required this.text,
    required this.onTap,
    this.empty = false,
  });

  final IconData? icon;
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
      side: BorderSide(color: YbColors.edge),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(YbRadius.md),
      ),
    ),
    icon: icon == null ? null : Icon(icon, size: 20, color: YbColors.muted),
    label: Text(
      text,
      textAlign: TextAlign.start,
      style: YbText.body(
        size: 16,
        color: empty ? YbColors.muted : YbColors.ink,
      ),
    ),
  );
}

/// Jumlah lapangan: judul dengan pengaturnya di kanan, lalu gambar tiap
/// lapangan dari atas dengan tempat pemainnya.
class CourtsField extends StatelessWidget {
  const CourtsField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.helper,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    final fewer = value > 1 ? () => onChanged(value - 1) : null;
    final more = value < maxSessionCourts ? () => onChanged(value + 1) : null;
    final columns = value <= 2
        ? 2
        : value <= 6
        ? 3
        : value <= 12
        ? 4
        : 5;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(label, style: YbText.display(size: 18)),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Kurangi lapangan',
                    onPressed: fewer,
                    icon: const Icon(Icons.remove_rounded, size: 22),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 30),
                    child: Text(
                      '$value',
                      semanticsLabel: '$value lapangan',
                      textAlign: TextAlign.center,
                      style: YbText.score(size: 28),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tambah lapangan',
                    onPressed: more,
                    icon: const Icon(Icons.add_rounded, size: 22),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 4),
          ExcludeSemantics(
            child: LayoutBuilder(
              builder: (context, box) {
                const gap = 10.0;
                final width = (box.maxWidth - gap * (columns - 1)) / columns;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (var i = 0; i < value; i++)
                      SizedBox(
                        width: width.floorToDouble(),
                        child: const YbCourtPlan(label: 'Lapangan'),
                      ),
                  ],
                );
              },
            ),
          ),
          if (helper case final helper?) ...[
            const SizedBox(height: 8),
            Text(helper, style: YbText.body(size: 13, color: YbColors.muted)),
          ],
        ],
      ),
    );
  }
}

/// Kuota member PB. [note] disebut di bawahnya, misalnya batas PB Gratis.
class MemberQuotaField extends StatelessWidget {
  const MemberQuotaField({
    super.key,
    required this.controller,
    this.note,
    this.validator = memberQuotaError,
  });

  final TextEditingController controller;
  final String? note;
  final FormFieldValidator<String> validator;

  @override
  Widget build(BuildContext context) => LabeledField(
    label: 'Kuota member',
    helper: note,
    child: TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(4),
      ],
      decoration: const InputDecoration(
        hintText: 'Misal: 30',
        suffixText: 'orang',
      ),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: validator,
    ),
  );
}

/// Kuota member harus diisi, 1 sampai 1.000. Batas atasnya sama dengan di
/// server.
String? memberQuotaError(String? text) {
  final n = int.tryParse((text ?? '').trim());
  if (n == null) return 'Isi kuota member.';
  if (n < 1) return 'Isi angka minimal 1.';
  if (n > 1000) return 'Maksimal 1.000 member.';
  return null;
}

/// Isi iuran per sesi, dipilih pengurus. Boleh kosong: halaman PB lalu tidak
/// menyebut apa-apa, bukan menebak.
class FeeCoversField extends StatelessWidget {
  const FeeCoversField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final Set<FeeItem> value;
  final ValueChanged<Set<FeeItem>> onChanged;

  @override
  Widget build(BuildContext context) => LabeledField(
    label: 'Iuran sudah termasuk',
    optional: true,
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in FeeItem.values)
          YbChoiceChip(
            label: item.label,
            selected: value.contains(item),
            onTap: () => onChanged(
              value.contains(item)
                  ? ({...value}..remove(item))
                  : {...value, item},
            ),
          ),
      ],
    ),
  );
}

/// Pelatih, dinyalakan hanya oleh PB yang memakainya, dengan biaya yang
/// ditambahkan ke iuran tiap pemain.
class CoachField extends StatefulWidget {
  const CoachField({
    super.key,
    required this.value,
    required this.onChanged,
    this.fee,
  });

  /// Null: tidak ada pelatih. 0: ada, dan sudah termasuk iuran.
  final int? value;
  final ValueChanged<int?> onChanged;

  /// Iuran per sesi tanpa pelatihnya, untuk menulis berapa yang dibayar
  /// pemain. Null kalau iurannya belum diisi atau dihitung per orang.
  final int? fee;

  @override
  State<CoachField> createState() => _CoachFieldState();
}

class _CoachFieldState extends State<CoachField> {
  late final _amount = TextEditingController(
    text: switch (widget.value) {
      final value? when value > 0 => groupRupiah(value),
      _ => '',
    },
  );

  int get _typed => parseRupiah(_amount.text) ?? 0;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.value != null;
    final total = switch (widget.fee) {
      final fee? when _typed > 0 && _typed <= maxDue => math.min(
        fee + _typed,
        maxDue,
      ),
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YbSwitchTile(
          title: Text(
            'Ada pelatih',
            style: YbText.body(size: 15, weight: FontWeight.w700),
          ),
          subtitle: Text(
            'Nyalakan kalau sesinya dipandu pelatih.',
            style: YbText.label(),
          ),
          value: on,
          onChanged: (v) => widget.onChanged(v ? _typed : null),
        ),
        const SizedBox(height: 14),
        if (on)
          LabeledField(
            label: 'Biaya pelatih per orang',
            optional: true,
            helper: [
              if (total != null)
                'Tiap pemain bayar ${formatRupiah(total)} per sesi.',
              'Kosongkan kalau sudah termasuk iuran.',
            ].join('\n'),
            child: TextFormField(
              key: const Key('biaya-pelatih'),
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahInputFormatter()],
              decoration: rupiahDecoration(hint: 'Misal: 15.000'),
              onChanged: (_) => widget.onChanged(_typed),
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              validator: (v) => (parseRupiah(v ?? '') ?? 0) > maxDue
                  ? 'Nominal terlalu besar, cek lagi.'
                  : null,
            ),
          ),
      ],
    );
  }
}

/// Menggulir ke galat pertama di [form], supaya tombol simpan tidak terasa
/// mati saat galatnya di luar layar. Dipanggil setelah galatnya dipasang.
void showFirstError(GlobalKey<FormState> form) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    BuildContext? first;
    void visit(Element e) {
      if (first != null) return;
      final failed =
          e.widget is FieldError ||
          (e is StatefulElement &&
              switch (e.state) {
                final FormFieldState<Object?> field => field.hasError,
                _ => false,
              });
      if (failed) {
        first = e;
      } else {
        e.visitChildren(visit);
      }
    }

    form.currentContext?.visitChildElements(visit);
    final target = first;
    if (target == null) return;
    // Tanpa pesan mengambang: pesan itu menutupi tombol simpan.
    Scrollable.ensureVisible(
      target,
      alignment: 0.3,
      duration: YbMotion.of(target, YbMotion.enter),
    );
  });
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
            Icon(Icons.error_outline_rounded, size: 16, color: YbColors.error),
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
                style: YbText.display(size: 18),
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

/// Papan skor angka ringkasan: satu angka besar, angka asalnya di bawah, lalu
/// baris tambahan. Untuk uang pakai [MoneyBoard].
class ScoreBoard extends StatelessWidget {
  const ScoreBoard({
    super.key,
    required this.label,
    required this.value,
    this.short = false,
    this.parts = const [],
    this.notes = const [],
  });

  final String label;
  final String value;

  /// Angka besarnya kekurangan, bukan sisa: warnanya kuning, bukan limau.
  final bool short;

  /// Angka asalnya, berdampingan: (nama, isi).
  final List<(String, String)> parts;

  /// Baris tambahan di bawah, satu hal per baris: (nama, isi).
  final List<(String, String)> notes;

  @override
  Widget build(BuildContext context) {
    final soft = YbColors.onNight.withValues(alpha: 0.75);
    // Mengecil kalau panjang, tidak pernah patah atau terpotong.
    Widget fit(Widget child) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: child,
    );
    final rule = Container(
      height: 1.5,
      margin: const EdgeInsets.symmetric(vertical: 12),
      color: YbColors.onNight.withValues(alpha: 0.24),
    );
    return YbCard(
      look: YbCardLook.board,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(label, style: YbText.body(size: 14, color: soft)),
                fit(
                  YbRollingText(
                    value,
                    style: YbText.score(
                      size: 48,
                      color: short ? YbBrand.dueLate : YbColors.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (parts.isNotEmpty) ...[
            rule,
            LayoutBuilder(
              builder: (context, box) {
                const gap = 16.0;
                final width =
                    (box.maxWidth - gap * (parts.length - 1)) / parts.length;
                final style = YbText.score(size: 24, color: YbColors.onNight);
                // Sama besar, mengikuti angka yang paling panjang.
                final size = ybFitSize(
                  context,
                  [for (final (_, value) in parts) value],
                  style,
                  width,
                  min: 12,
                );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: gap,
                  children: [
                    for (final (name, value) in parts)
                      Expanded(
                        child: MergeSemantics(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              fit(
                                Text(
                                  name,
                                  style: YbText.body(size: 13, color: soft),
                                ),
                              ),
                              MediaQuery.withNoTextScaling(
                                child: YbRollingText(
                                  value,
                                  style: style.copyWith(fontSize: size),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
          if (notes.isNotEmpty) rule,
          for (final (i, (name, value)) in notes.indexed)
            MergeSemantics(
              child: Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
                child: LayoutBuilder(
                  builder: (context, box) => Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: YbText.body(size: 14, color: soft),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: box.maxWidth * 0.6,
                        ),
                        child: fit(
                          Text(
                            value,
                            style: YbText.score(
                              size: 20,
                              color: YbColors.onNight,
                            ),
                            softWrap: false,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// [ScoreBoard] untuk uang.
class MoneyBoard extends StatelessWidget {
  const MoneyBoard({
    super.key,
    required this.label,
    required this.amount,
    this.short = false,
    this.parts = const [],
    this.notes = const [],
  });

  final String label;
  final int amount;

  /// Lihat [ScoreBoard.short].
  final bool short;

  /// Angka asalnya: (nama, rupiah).
  final List<(String, int)> parts;

  /// Baris tambahan di bawah: (nama, rupiah).
  final List<(String, int)> notes;

  @override
  Widget build(BuildContext context) => ScoreBoard(
    label: label,
    value: formatRupiah(amount),
    short: short,
    parts: [for (final (name, value) in parts) (name, formatRupiah(value))],
    notes: [for (final (name, value) in notes) (name, formatRupiah(value))],
  );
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

/// Pita merah muda selebar layar untuk satu hal yang menunggu jawaban
/// pengurus, misalnya bukti transfer atau permintaan gabung.
class AttentionBand extends StatelessWidget {
  const AttentionBand({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.action,
    this.actionLabel,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String action;

  /// Yang dibacakan untuk tombolnya, kalau [action] saja belum jelas.
  final String? actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
    decoration: BoxDecoration(
      color: YbColors.errorSoft,
      border: Border(
        bottom: BorderSide(color: YbColors.error.withValues(alpha: 0.12)),
      ),
    ),
    child: Row(
      children: [
        Icon(icon, size: 23, color: YbColors.error),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: YbText.body(size: 15, weight: FontWeight.w600),
              ),
              Text(
                subtitle,
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        FilledButton(
          style: YbButtons.blue.merge(YbButtons.small),
          onPressed: onPressed,
          child: Text(action, semanticsLabel: actionLabel),
        ),
      ],
    ),
  );
}

/// Seberapa penuh sesinya: satu kotak per pemain. Kuota yang besar jadi satu
/// batang menyambung.
class FillBar extends StatelessWidget {
  const FillBar({
    super.key,
    required this.filled,
    required this.of,
    this.color,
    this.rest,
  });

  final int filled;
  final int of;

  /// Warna yang terisi dan sisanya. Bawaannya hijau dan abu.
  final Color? color;
  final Color? rest;

  @override
  Widget build(BuildContext context) {
    Widget part(Color color) => Container(
      height: 9,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
    );
    final on = filled.clamp(0, of);
    return ExcludeSemantics(
      child: of <= 32
          ? Row(
              spacing: of > 20 ? 2 : 4,
              children: [
                for (var i = 0; i < of; i++)
                  Expanded(
                    child: part(
                      i < on
                          ? (color ?? YbColors.success)
                          : (rest ?? YbColors.edge),
                    ),
                  ),
              ],
            )
          : Row(
              children: [
                if (on > 0)
                  Expanded(flex: on, child: part((color ?? YbColors.success))),
                if (on < of)
                  Expanded(flex: of - on, child: part((rest ?? YbColors.edge))),
              ],
            ),
    );
  }
}
