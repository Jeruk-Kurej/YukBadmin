import 'package:flutter/material.dart';

import '../../../core/widgets/action_sheet.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/pages/contact_sheet.dart' show askManager, managerShortName;
import '../data/payment_info.dart';
import 'bill_slip.dart' show dueParts;
import 'proof_sheet.dart';

/// Ikut sesi di PB yang meminta bayar dulu: lembar buktinya dibuka, dan member
/// baru tercatat ikut setelah buktinya terkirim.
///
/// Dipakai di halaman PB dan Notifikasi, jadi tidak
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
}) async {
  // Setelah terjawab, kartu yang ditekan bisa hilang dari layar. Lanjutannya
  // memakai navigator, yang tetap ada.
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  final manager = managerShortName(pb);
  final ways = paymentWays(paymentInfo ?? pb.paymentInfo);
  // Yang harus dibayar. Tagihan lama yang belum beres dipakai apa adanya,
  // supaya uang yang sudah masuk ikut terhitung.
  final due = switch (event.dues[memberId]) {
    final old? when old.refund?.status != RefundStatus.selesai => old,
    _ => Due(amount: event.feeFor(fee)),
  };
  var result = JoinPaid.failed;
  await showProofSheet(
    context,
    title: 'Bayar dulu, baru ikut',
    sendLabel: 'Kirim bukti & ikut',
    hint: ways.isEmpty
        ? 'Cara transfernya belum ditulis pengurus.'
        : 'Kamu tercatat ikut setelah buktinya terkirim.',
    amount: due.remaining,
    note: '${event.title}, ${formatFullDate(event.start)}',
    parts: dueParts((event, due), memberId: memberId, system: system, fee: fee),
    ways: ways,
    foot: YbTextLink(
      lead: ways.isEmpty ? 'Belum tahu rekeningnya?' : 'Mau bayar tunai?',
      label: 'Tanya $manager',
      onPressed: () => askManager(context, pb),
    ),
    onSend: (path) async {
      result = await onSend(path);
      // Tempatnya keburu penuh: lembarnya ditutup, lanjut ke daftar tunggu.
      if (result == JoinPaid.full && navigator.mounted) navigator.pop(false);
      return result == JoinPaid.joined;
    },
  );
  if (!navigator.mounted) return;
  switch (result) {
    case JoinPaid.joined:
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Kamu tercatat ikut. Buktinya dicek pengurus.'),
          ),
        );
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
          (
            label: 'Tanya $manager',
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
    case JoinPaid.failed:
      break;
  }
}
