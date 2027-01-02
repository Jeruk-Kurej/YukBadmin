import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/action_sheet.dart';
import '../../../core/widgets/dashed.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart' show ybCompact;
import '../../../core/widgets/half_sheet.dart';
import '../../../core/widgets/money.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/pages/manage_widgets.dart'
    show BottomActionBar, FieldError;
import '../data/payment_info.dart';
import 'bill_slip.dart' show CopyButton, MoneyRow;

/// Lembar Kirim bukti transfer: nominal dan rekeningnya, foto buktinya, baru
/// tombol kirim. Fotonya dilihat dulu sebelum dikirim. Hasilnya true kalau
/// [onSend] berhasil.
Future<bool> showProofSheet(
  BuildContext context, {
  String title = 'Kirim bukti transfer',
  String sendLabel = 'Kirim bukti',
  String hint = 'Lunas setelah dicek pengurus.',
  required int amount,
  required String note,
  List<(String, int)> parts = const [],
  required List<PaymentWay> ways,
  Widget? foot,
  required Future<bool> Function(String path) onSend,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      // Menarik lembar turun menutupnya tanpa bertanya (lihat DiscardGuard).
      enableDrag: false,
      showDragHandle: false,
      builder: (_) => _ProofSheet(
        title: title,
        sendLabel: sendLabel,
        hint: hint,
        amount: amount,
        note: note,
        parts: parts,
        ways: ways,
        foot: foot,
        onSend: onSend,
      ),
    ) ??
    false;

class _ProofSheet extends ConsumerStatefulWidget {
  const _ProofSheet({
    required this.title,
    required this.sendLabel,
    required this.hint,
    required this.amount,
    required this.note,
    required this.parts,
    required this.ways,
    required this.foot,
    required this.onSend,
  });

  final String title;
  final String sendLabel;
  final String hint;
  final int amount;
  final String note;

  /// Rincian nominalnya: (nama, rupiah).
  final List<(String, int)> parts;
  final List<PaymentWay> ways;
  final Widget? foot;
  final Future<bool> Function(String path) onSend;

  @override
  ConsumerState<_ProofSheet> createState() => _ProofSheetState();
}

class _ProofSheetState extends ConsumerState<_ProofSheet> {
  String? _photo;
  bool _sending = false;

  /// Ditulis di lembarnya sendiri: pesan di tepi bawah layar tertutup lembar
  /// ini.
  String? _error;

  Future<void> _pick(PhotoSource source) async {
    String? path;
    String? error;
    try {
      path = await ref.read(photoPickerProvider).pick(source);
    } on Object {
      error = photoDenied;
    }
    if (!mounted) return;
    setState(() {
      _photo = path ?? _photo;
      _error = error;
    });
  }

  Future<void> _change() async {
    final source = await showYbActionSheet<PhotoSource>(
      context,
      title: 'Ganti foto bukti',
      message: 'Foto yang sekarang diganti.',
      actions: const [
        (
          label: 'Pilih dari galeri',
          icon: Icons.photo_library_outlined,
          value: PhotoSource.gallery,
        ),
        (
          label: 'Ambil foto',
          icon: Icons.photo_camera_outlined,
          value: PhotoSource.camera,
        ),
      ],
    );
    if (source != null && mounted) await _pick(source);
  }

  Future<bool> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final sent = await widget.onSend(_photo!);
    if (mounted) {
      setState(() {
        _sending = false;
        _error = sent
            ? null
            : 'Buktimu belum terkirim. Periksa koneksi, lalu coba lagi.';
      });
    }
    return sent;
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    final small = YbText.body(size: 13, color: YbColors.muted);
    final transfers = widget.ways.where((w) => !w.cash);
    return DiscardGuard(
      dirty: photo != null,
      busy: _sending,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const YbSheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 8, 6),
            child: YbSheetTitle(widget.title),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  YbGroup(
                    dividerInset: 0,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            YbBigMoney(widget.amount),
                            const SizedBox(height: 2),
                            Text(widget.note, style: small),
                            if (widget.parts.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              for (final (name, amount) in widget.parts)
                                MoneyRow(name, amount),
                            ],
                          ],
                        ),
                      ),
                      for (final way in transfers) _Account(way),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (photo == null)
                    _PickPhoto(onPick: _pick)
                  else
                    _Chosen(
                      path: photo,
                      onChange: _sending ? null : _change,
                      onRemove: _sending
                          ? null
                          : () => setState(() => _photo = null),
                    ),
                  const SizedBox(height: 12),
                  if (_error case final error?)
                    FieldError(error)
                  else
                    Text(widget.hint, style: small),
                  ?widget.foot,
                ],
              ),
            ),
          ),
          BottomActionBar(
            // Tepi tegasnya baru muncul setelah ada yang bisa dikirim.
            form: photo == null,
            children: [
              Expanded(
                child: YbSubmitButton(
                  onSubmit: photo == null ? null : _send,
                  onDone: () {
                    if (mounted) Navigator.of(context).pop(true);
                  },
                  child: Text(widget.sendLabel),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Rekening tujuan dan tombol salinnya.
class _Account extends StatelessWidget {
  const _Account(this.way);

  final PaymentWay way;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                way.account,
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
              if (way.number case final number?)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(number, style: YbText.score(size: 24)),
                )
              else
                Text(way.detail, style: YbText.body(weight: FontWeight.w600)),
            ],
          ),
        ),
        if (way.copy case final copy?) ...[
          const SizedBox(width: 12),
          CopyButton(copy),
        ],
      ],
    ),
  );
}

class _PickPhoto extends StatelessWidget {
  const _PickPhoto({required this.onPick});

  final void Function(PhotoSource source) onPick;

  @override
  Widget build(BuildContext context) => YbDashedBox(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      child: Column(
        children: [
          const ExcludeSemantics(
            child: CustomPaint(
              size: Size(132, 107),
              painter: _ReceiptPainter(),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Foto bukti transfermu',
            textAlign: TextAlign.center,
            style: YbText.display(size: 17),
          ),
          const SizedBox(height: 12),
          YbButtonRow([
            FilledButton.icon(
              style: YbButtons.blue,
              onPressed: () => onPick(PhotoSource.gallery),
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
              label: const Text('Galeri'),
            ),
            OutlinedButton.icon(
              onPressed: () => onPick(PhotoSource.camera),
              icon: const Icon(Icons.photo_camera_outlined, size: 20),
              label: const Text('Kamera'),
            ),
          ]),
        ],
      ),
    ),
  );
}

/// Kertas nota dengan tanda tambah.
class _ReceiptPainter extends CustomPainter {
  const _ReceiptPainter();

  @override
  void paint(Canvas canvas, Size size) {
    // Ukuran gambar aslinya 160 × 130.
    canvas.scale(size.width / 160, size.height / 130);
    final paper = Path()
      ..moveTo(42, 10)
      ..lineTo(118, 10)
      ..lineTo(118, 126)
      ..lineTo(105.3, 117)
      ..lineTo(92.6, 126)
      ..lineTo(80, 117)
      ..lineTo(67.3, 126)
      ..lineTo(54.6, 117)
      ..lineTo(42, 126)
      ..close();
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    final text = line(YbPalette.light.edge, 6);
    canvas
      ..drawPath(paper, Paint()..color = Colors.white)
      ..drawPath(paper, line(YbPalette.light.edge, 2))
      ..drawLine(const Offset(56, 34), const Offset(90, 34), text)
      ..drawLine(const Offset(56, 52), const Offset(104, 52), text)
      ..drawLine(const Offset(56, 70), const Offset(104, 70), text)
      ..drawCircle(const Offset(118, 94), 24, Paint()..color = YbColors.accent);
    final plus = line(YbColors.onAccent, 6);
    canvas
      ..drawLine(const Offset(107, 94), const Offset(129, 94), plus)
      ..drawLine(const Offset(118, 83), const Offset(118, 105), plus);
  }

  @override
  bool shouldRepaint(_ReceiptPainter old) => false;
}

/// Foto yang dipilih, dilihat dulu sebelum dikirim.
class _Chosen extends StatelessWidget {
  const _Chosen({
    required this.path,
    required this.onChange,
    required this.onRemove,
  });

  final String path;
  final VoidCallback? onChange;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final compact = ybCompact(context);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.check_rounded, size: 20, color: YbColors.success),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                'Foto siap dikirim',
                style: YbText.body(
                  weight: FontWeight.w600,
                  color: YbColors.success,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Nominal dan tanggalnya terbaca?',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
      ],
    );
    final buttons = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 4,
      children: [
        OutlinedButton(
          style: YbButtons.small,
          onPressed: onChange,
          child: const Text('Ganti foto'),
        ),
        YbDeleteButton(tooltip: 'Hapus foto', onPressed: onRemove),
      ],
    );
    final photo = ZoomablePhoto(
      paths: [path],
      label: 'Lihat foto bukti',
      place: const PhotoPlace(corner: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: compact ? 90 : 120,
          height: compact ? 132 : 176,
          child: YbPhoto(
            path: path,
            fallback: ColoredBox(
              color: YbColors.primarySoft,
              child: Icon(
                Icons.receipt_long_outlined,
                color: YbColors.primary,
                size: 32,
              ),
            ),
          ),
        ),
      ),
    );
    return YbCard(
      padding: const EdgeInsets.all(14),
      // Layar sempit: tombolnya turun ke bawah foto, supaya tulisannya tidak
      // mengecil.
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    photo,
                    const SizedBox(width: 14),
                    Expanded(child: text),
                  ],
                ),
                const SizedBox(height: 10),
                buttons,
              ],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(alignment: Alignment.topLeft, child: photo),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [text, buttons],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
