import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../data/club_models.dart';
import '../state/club_providers.dart';
import 'pay_first_sheet.dart';
import 'session_goers.dart';
import 'session_ticket.dart' show TicketEntry;

/// Memastikan sebelum batal ikut [e], dengan akibatnya untuk uangnya. True
/// kalau jadi batal.
Future<bool> confirmCancelSession(
  BuildContext context, {
  required SessionEvent event,
  required String memberId,
  required DuesSystem system,
  required DateTime now,
}) async {
  // Keluar dari antrean: belum ada tempat, tagihan, atau uang yang dilepas.
  if (event.rsvps[memberId] == Rsvp.tunggu) return true;
  final due = event.dues[memberId];
  final hoursLeft = event.start.difference(now).inMinutes / 60;
  final late = hoursLeft < system.cancelHours;
  // Uang yang baru masuk sebagian juga dikembalikan.
  final paid = (due?.moneyIn ?? 0) > 0;
  final checking = due?.awaitingCheck ?? false;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              late
                  ? 'Sesi mulai dalam ${hoursLeft.ceil()} jam'
                  : 'Batal ikut sesi ${formatFullDate(event.start)}?',
              style: YbText.display(size: 21),
            ),
            const SizedBox(height: 8),
            Text(
              checking
                  ? 'Bukti transfermu tetap dicek pengurus. Kalau disetujui, uangnya mengikuti aturan pembatalan.'
                  : !paid
                  ? 'Kamu belum bayar, jadi tagihannya ikut dihapus.'
                  : late
                  ? 'Uang tidak otomatis dikembalikan. Kamu bisa mengajukan ke pengurus.'
                  : 'Kamu sudah bayar, jadi uangmu dikembalikan pengurus.',
              style: YbText.body(color: YbColors.muted),
            ),
            const SizedBox(height: 20),
            FilledButton(
              style: YbButtons.danger,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(late && paid ? 'Tetap batal ikut' : 'Batal ikut'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Tetap ikut'),
            ),
          ],
        ),
      ),
    ),
  );
  return ok == true;
}

/// Siapa yang ikut dan tombol jawabannya, untuk satu sesi dari PB-ku. Dipakai
/// di Beranda.
class SessionReply extends ConsumerStatefulWidget {
  const SessionReply({super.key, required this.entry});

  final TicketEntry entry;

  @override
  ConsumerState<SessionReply> createState() => _SessionReplyState();
}

class _SessionReplyState extends ConsumerState<SessionReply> {
  Rsvp? _sending;

  SessionEvent get _event => widget.entry.event;
  Membership get _m => widget.entry.membership;

  Future<void> _answer(Rsvp rsvp) async {
    if (_sending != null) return;
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = rsvp);
    final sent = await ref
        .read(membershipProvider.notifier)
        .setRsvp(_m.pbId, _event.id, rsvp);
    if (mounted) setState(() => _sending = null);
    if (sent) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Jawabanmu belum terkirim. Periksa koneksi, lalu coba lagi.',
          ),
        ),
      );
  }

  Future<void> _join() async {
    if (_m.payFirst(_event.id) == 0) return _answer(Rsvp.ikut);
    final notifier = ref.read(membershipProvider.notifier);
    final event = _event;
    await joinWithPayment(
      context,
      pb: widget.entry.pb,
      event: event,
      memberId: _m.memberId,
      system: _m.duesSystem,
      fee: _m.fee,
      now: ref.read(nowProvider)(),
      paymentInfo: _m.paymentInfo,
      onSend: (path) => notifier.joinPaid(_m.pbId, event.id, path),
      onWait: () => _answer(Rsvp.ikut),
    );
  }

  Future<void> _cancel() async {
    final ok = await confirmCancelSession(
      context,
      event: _event,
      memberId: _m.memberId,
      system: _m.duesSystem,
      now: ref.read(nowProvider)(),
    );
    if (ok && mounted) await _answer(Rsvp.tidak);
  }

  @override
  Widget build(BuildContext context) {
    final e = _event;
    final mine = e.rsvps[_m.memberId];
    final started = !e.start.isAfter(ref.watch(nowProvider)());
    final payFirst = mine == null ? _m.payFirst(e.id) : 0;
    Widget buttons({BuildContext? sheet}) {
      void then(VoidCallback act) {
        if (sheet != null) Navigator.of(sheet).pop();
        act();
      }

      return SessionAnswerButtons(
        event: e,
        memberId: _m.memberId,
        mine: mine,
        onNight: sheet == null,
        joinOnly: sheet != null,
        sending: _sending != null,
        onJoin: () => then(_join),
        onDecline: () => then(() => _answer(Rsvp.tidak)),
        onCancel: () => then(_cancel),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SessionGoers(
          event: e,
          mine: mine,
          footer: started ? null : (sheet) => buttons(sheet: sheet),
        ),
        const SizedBox(height: 14),
        if (started)
          Text(switch (mine) {
            Rsvp.ikut => 'Sesi sudah dimulai. Kamu ikut.',
            null => 'Sesi sudah dimulai. Kamu belum menjawab.',
            _ => 'Sesi sudah dimulai. Kamu tidak ikut.',
          }, style: YbText.body(size: 14, color: YbColors.onNight))
        else
          buttons(),
        if (payFirst > 0) ...[
          const SizedBox(height: 8),
          Text(
            'Bayar ${formatRupiah(payFirst)} dulu untuk ikut',
            style: YbText.body(size: 13, color: YbBrand.nightMuted),
          ),
        ],
      ],
    );
  }
}
