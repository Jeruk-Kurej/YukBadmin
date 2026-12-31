import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/action_sheet.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart';
import '../../manage/pages/manage_widgets.dart' show FieldError, YbFormHeader;
import '../../pb/data/pb_models.dart';
import '../../pb/pages/contact_sheet.dart' show askManager, managerShortName;
import '../data/payment_info.dart';
import 'bill_slip.dart';

/// Ikut sesi di PB yang meminta bayar dulu: notanya dibuka, dan member baru
/// tercatat ikut setelah buktinya terkirim.
///
/// Dipakai di halaman PB, Notifikasi, dan pratinjau pengurus, jadi tidak
/// membaca data PB sendiri. [onWait] dipanggil kalau tempatnya keburu penuh dan
/// member memilih daftar tunggu.
Future<void> joinWithPayment(
  BuildContext context, {
  required Pb pb,
  required SessionEvent event,
  required String memberId,
  required DuesSystem system,
  required int fee,
  required DateTime now,
  required Future<JoinPaid> Function(String path) onSend,
  required VoidCallback onWait,
  String? paymentInfo,
  bool showContact = true,
}) async {
  // Setelah terjawab, kartu yang ditekan bisa hilang dari layar. Lanjutannya
  // memakai navigator, yang tetap ada.
  final navigator = Navigator.of(context, rootNavigator: true);
  final result = await showModalBottomSheet<JoinPaid>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    // Menarik lembar turun menutupnya selagi buktinya masih dikirim.
    enableDrag: false,
    builder: (_) => _PayFirstSheet(
      pb: pb,
      event: event,
      memberId: memberId,
      system: system,
      fee: fee,
      now: now,
      onSend: onSend,
      ways: paymentWays(paymentInfo ?? pb.paymentInfo),
      showContact: showContact,
    ),
  );
  if (!navigator.mounted) return;
  switch (result) {
    case JoinPaid.joined:
      await showProofSent(navigator.context, pb.name, joined: true);
    case JoinPaid.full:
      final wait = await showYbActionSheet<bool>(
        navigator.context,
        title: 'Tempatnya baru saja penuh',
        message:
            'Buktimu belum dicatat dan kamu belum tercatat ikut. Kalau sudah '
            'transfer, kabari pengurus.',
        actions: [
          (
            label: 'Masuk daftar tunggu',
            icon: Icons.hourglass_empty_rounded,
            value: true,
          ),
          if (showContact)
            (
              label: 'Tanya ${managerShortName(pb)}',
              icon: Icons.chat_bubble_outline_rounded,
              value: false,
            ),
        ],
      );
      if (wait == true) {
        onWait();
      } else if (wait == false && navigator.mounted) {
        await askManager(navigator.context, pb);
      }
    case JoinPaid.failed || null:
      break;
  }
}

class _PayFirstSheet extends ConsumerStatefulWidget {
  const _PayFirstSheet({
    required this.pb,
    required this.event,
    required this.memberId,
    required this.system,
    required this.fee,
    required this.now,
    required this.onSend,
    required this.ways,
    required this.showContact,
  });

  final Pb pb;
  final SessionEvent event;
  final String memberId;
  final DuesSystem system;
  final int fee;
  final DateTime now;
  final Future<JoinPaid> Function(String path) onSend;
  final List<PaymentWay> ways;
  final bool showContact;

  @override
  ConsumerState<_PayFirstSheet> createState() => _PayFirstSheetState();
}

class _PayFirstSheetState extends ConsumerState<_PayFirstSheet> {
  bool _sending = false;
  bool _failed = false;

  /// Yang harus dibayar. Tagihan lama yang belum beres dipakai apa adanya,
  /// supaya uang yang sudah masuk ikut terhitung.
  late final Due _due = switch (widget.event.dues[widget.memberId]) {
    final old? when old.refund?.status != RefundStatus.selesai => old,
    _ => Due(amount: widget.event.feeFor(widget.fee)),
  };

  Future<bool> _send(String path) async {
    setState(() {
      _sending = true;
      _failed = false;
    });
    final result = await widget.onSend(path);
    if (!mounted) return false;
    setState(() {
      _sending = false;
      _failed = result == JoinPaid.failed;
    });
    if (result == JoinPaid.full) Navigator.of(context).pop(result);
    return result == JoinPaid.joined;
  }

  @override
  Widget build(BuildContext context) {
    final manager = managerShortName(widget.pb);
    return DiscardGuard(
      dirty: false,
      busy: _sending,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              YbFormHeader(
                title: 'Ikut sesi',
                back: false,
                trailing: IconButton(
                  tooltip: 'Tutup',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(Icons.close_rounded, color: YbColors.ink),
                ),
              ),
              const SizedBox(height: 12),
              BillSlip(
                title: 'Bayar dulu, baru ikut',
                sendLabel: 'Kirim bukti & ikut',
                dues: [(widget.event, _due)],
                memberId: widget.memberId,
                system: widget.system,
                fee: widget.fee,
                ways: widget.ways,
                now: widget.now,
                pickProof: () async => (await changePhoto(
                  context,
                  ref,
                  title: 'Bukti transfer',
                ))?.path,
                onSend: (_, path) => _send(path),
                onSent: () => Navigator.of(context).pop(JoinPaid.joined),
                managerName: manager,
                onAsk: widget.showContact
                    ? () => askManager(context, widget.pb)
                    : null,
              ),
              if (_failed) ...[
                const SizedBox(height: 12),
                const FieldError(
                  'Buktimu belum terkirim. Periksa koneksi, lalu coba lagi.',
                ),
              ],
              // Tanpa cara transfer, notanya sudah punya tombol bertanya.
              if (widget.showContact && widget.ways.isNotEmpty) ...[
                const SizedBox(height: 12),
                YbTextLink(
                  lead: 'Mau bayar tunai?',
                  label: 'Tanya $manager',
                  onPressed: () => askManager(context, widget.pb),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
