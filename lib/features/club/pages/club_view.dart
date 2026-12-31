import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/comic.dart' show YbStamp;
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart' show ybStacked, ybWithText;
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/ticket.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart';
import '../../manage/pages/manage_widgets.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/pages/contact_sheet.dart' show askManager, managerShortName;
import '../../pb/pages/fee_cards.dart' show FeeNotes;
import '../data/club_models.dart';
import '../data/payment_info.dart';
import 'bill_slip.dart';
import 'pay_first_sheet.dart';
import 'session_ticket.dart' show TicketDateStub, TicketEmptyStub;

/// Isi halaman PB untuk member (P19–P28 di Final Design v4): iuran yang belum
/// dibayar, sesi berikutnya dengan konfirmasi ikut, riwayat, dan aturan iuran.
/// Dipakai di PB-ku dan di pratinjau "Lihat sebagai member" milik pengurus,
/// jadi tidak membaca provider sendiri. Member hanya menjawab ikut, mengirim
/// bukti transfer, dan mengajukan pengembalian.
///
/// Tiket hanya untuk sesi; urusan uang memakai nota ([BillSlip]).
class ClubMemberView extends ConsumerStatefulWidget {
  const ClubMemberView({
    super.key,
    required this.pb,
    required this.memberId,
    required this.type,
    required this.events,
    required this.now,
    required this.onRsvp,
    required this.onProof,
    required this.onRefundRequest,
    required this.onJoinPaid,
    this.fee,
    this.system = const DuesSystem(),
    this.showContact = true,
    this.paymentInfo,
  });

  final Pb pb;
  final String memberId;
  final MemberType type;
  final List<SessionEvent> events;
  final DateTime now;
  final DuesSystem system;

  /// Iuran per sesi milik keanggotaan ini. Null: dibaca dari [pb].
  final int? fee;

  /// Cara bayar milik keanggotaan ini. Null: dibaca dari [pb].
  final String? paymentInfo;

  /// Hasil ketiganya false kalau gagal terkirim.
  final Future<bool> Function(String eventId, Rsvp rsvp) onRsvp;
  final Future<bool> Function(List<String> eventIds, String path) onProof;
  final Future<bool> Function(String eventId, String reason) onRefundRequest;

  /// Ikut sekaligus mengirim bukti, untuk PB yang meminta bayar dulu.
  final Future<JoinPaid> Function(String eventId, String path) onJoinPaid;

  /// Di pratinjau pengurus, tombol hubungi pengurus disembunyikan.
  final bool showContact;

  @override
  ConsumerState<ClubMemberView> createState() => _ClubMemberViewState();
}

class _ClubMemberViewState extends ConsumerState<ClubMemberView> {
  /// Iuran ditaruh di atas jadwal kalau ada yang belum dibayar. Begitu member
  /// menjawab sesi atau mengirim bukti, urutannya dikunci, supaya isi halaman
  /// tidak pindah dari bawah jarinya.
  bool? _billFirst;

  /// Jawaban yang sedang dikirim, supaya sakelarnya langsung bergerak.
  final _sending = <String, Rsvp>{};
  bool _allSessions = false;

  Pb get _pb => widget.pb;
  String get _me => widget.memberId;

  int get _fee => widget.fee ?? _pb.feePerSession;
  String get _managerShort => managerShortName(_pb);

  /// Yang harus dibayar sebelum bisa ikut [e]. 0 berarti langsung menjawab.
  int _payFirst(SessionEvent e) => e.payFirst(_me, widget.system, _fee);

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _answer(SessionEvent e, Rsvp rsvp) async {
    _billFirst ??= memberDues(widget.events, _me).unpaid.isNotEmpty;
    setState(() => _sending[e.id] = rsvp);
    final sent = await widget.onRsvp(e.id, rsvp);
    if (!mounted) return;
    setState(() => _sending.remove(e.id));
    if (!sent) {
      _say('Jawabanmu belum terkirim. Periksa koneksi, lalu coba lagi.');
    }
  }

  Future<void> _join(SessionEvent e) async {
    if (_payFirst(e) == 0) return _answer(e, Rsvp.ikut);
    _billFirst ??= memberDues(widget.events, _me).unpaid.isNotEmpty;
    await joinWithPayment(
      context,
      pb: _pb,
      event: e,
      memberId: _me,
      system: widget.system,
      fee: _fee,
      now: widget.now,
      paymentInfo: widget.paymentInfo,
      showContact: widget.showContact,
      onSend: (path) => widget.onJoinPaid(e.id, path),
      onWait: () => _answer(e, Rsvp.ikut),
    );
  }

  void _toggle(SessionEvent e, bool on) {
    if (on) {
      _join(e);
    } else if (e.rsvps[_me] == Rsvp.ikut) {
      _cancel(e);
    } else {
      _answer(e, Rsvp.tidak);
    }
  }

  Future<bool> _sendProof(List<String> eventIds, String path) async {
    _billFirst ??= true;
    final sent = await widget.onProof(eventIds, path);
    if (!sent && mounted) {
      _say('Buktimu belum terkirim. Periksa koneksi, lalu coba lagi.');
    }
    return sent;
  }

  Future<void> _ask() => askManager(context, _pb);

  Future<void> _cancel(SessionEvent e) async {
    final due = e.dues[_me];
    final cancelHours = widget.system.cancelHours;
    final hoursLeft = e.start.difference(widget.now).inMinutes / 60;
    final late = hoursLeft < cancelHours;
    // Uang yang baru masuk sebagian juga dikembalikan.
    final paid = (due?.moneyIn ?? 0) > 0;
    final checking = due?.awaitingCheck ?? false;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                late
                    ? 'Sesi mulai dalam ${hoursLeft.ceil()} jam'
                    : 'Batal ikut sesi ${formatFullDate(e.start)}?',
                style: YbText.display(size: 22),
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
                style: FilledButton.styleFrom(
                  backgroundColor: YbColors.error,
                  foregroundColor: YbColors.onError,
                ),
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(late && paid ? 'Tetap batal ikut' : 'Batal ikut'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Tetap ikut'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true && mounted) await _answer(e, Rsvp.tidak);
  }

  Future<void> _requestRefund(SessionEvent e) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      // Menarik lembar turun menutupnya tanpa bertanya (lihat DiscardGuard).
      enableDrag: false,
      builder: (_) => const _RefundSheet(),
    );
    if (reason == null || !mounted) return;
    final sent = await widget.onRefundRequest(e.id, reason);
    if (!mounted) return;
    _say(
      sent
          ? 'Pengajuan terkirim ke pengurus'
          : 'Pengajuan belum terkirim. Periksa koneksi, lalu coba lagi.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final dues = memberDues(widget.events, _me);
    final ways = paymentWays(widget.paymentInfo ?? _pb.paymentInfo);
    final billFirst = _billFirst ?? dues.unpaid.isNotEmpty;
    final settled = dues.unpaid.isEmpty && dues.open.isEmpty;
    // Tanpa cara transfer, nota sudah punya tombol bertanya sendiri.
    final asksInBill = dues.unpaid.isNotEmpty && ways.isEmpty;
    // Tidak ada yang perlu dibayar: iuran terakhir tampil dengan cap lunas,
    // jadi tidak diulang di Riwayat.
    final lastPaid = settled
        ? dues.done
              .where((d) => d.$2.paid && d.$2.refund == null && !d.$2.free)
              .firstOrNull
        : null;
    final history = [
      for (final d in dues.done)
        if (d != lastPaid) d,
    ];

    final money = [
      if (!billFirst || dues.unpaid.isEmpty) ...[
        const YbSectionTitle('Iuran'),
        const SizedBox(height: 12),
      ],
      if (dues.unpaid.isNotEmpty)
        BillSlip(
          dues: dues.unpaid,
          memberId: _me,
          system: widget.system,
          fee: _fee,
          ways: ways,
          now: widget.now,
          pickProof: () async =>
              (await changePhoto(context, ref, title: 'Bukti transfer'))?.path,
          onSend: _sendProof,
          onSent: () {
            if (mounted) showProofSent(context, _pb.name);
          },
          managerName: _managerShort,
          onAsk: widget.showContact ? _ask : null,
        ),
      if (dues.open.isNotEmpty) ...[
        if (dues.unpaid.isNotEmpty) const SizedBox(height: 16),
        YbGroup(
          children: [
            for (final (e, due) in dues.open)
              _OpenDue(
                event: e,
                due: due,
                system: widget.system,
                manager: _managerShort,
                onRequestRefund: () => _requestRefund(e),
              ),
          ],
        ),
      ],
      if (lastPaid case (final e, final due))
        _PaidSlip(event: e, due: due)
      else if (settled)
        Text('Belum ada tagihan', style: YbText.body(color: YbColors.muted)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (billFirst) ...[...money, const SizedBox(height: 32)],
        ..._schedule(pop: dues.unpaid.isEmpty),
        if (!billFirst) ...[const SizedBox(height: 32), ...money],
        if (history.isNotEmpty) ...[
          const SizedBox(height: 32),
          YbSectionTitle(
            'Riwayat',
            action: widget.showContact && history.length > _historyRows
                ? 'Lihat semua'
                : null,
            onAction: () => context.push('/riwayat'),
          ),
          const SizedBox(height: 12),
          YbGroup(
            children: [
              for (final (e, due) in history.take(_historyRows))
                YbListRow(
                  title: formatFullDate(e.start),
                  subtitle: '${e.title} · ${formatRupiah(due.moneyIn)}',
                  trailing: switch (due.refund?.status) {
                    null => const YbStatusText(
                      'Lunas',
                      tone: YbTagTone.success,
                    ),
                    RefundStatus.selesai => const YbStatusText(
                      'Dikembalikan',
                      tone: YbTagTone.neutral,
                    ),
                    _ => const YbStatusText(
                      'Tidak dikembalikan',
                      tone: YbTagTone.neutral,
                    ),
                  },
                ),
            ],
          ),
        ],
        const SizedBox(height: 32),
        const YbSectionTitle('Aturan iuran'),
        const SizedBox(height: 4),
        YbFacts(_rules(ways, billed: dues.unpaid.isNotEmpty)),
        const SizedBox(height: 12),
        Text(
          'Pembayaran di luar app. Jadwal, nominal, dan status iuran diatur pengurus PB.',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
        if (widget.showContact && !asksInBill) ...[
          const SizedBox(height: 20),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: _ask,
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
            label: Text('Tanya $_managerShort'),
          ),
        ],
      ],
    );
  }

  static const _historyRows = 6;

  /// Sesi selain yang berikutnya, sebelum dilipat.
  static const _laterRows = 3;

  /// [pop]: tiketnya jadi sorotan halaman. Kalau ada nota, notanya yang
  /// menonjol.
  List<Widget> _schedule({required bool pop}) {
    final now = widget.now;
    final upcoming = widget.events.where((e) => e.end.isAfter(now)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    if (upcoming.isEmpty) return [_NoSession(pop: pop)];

    final later = upcoming.skip(1).toList();
    // Satu sesi yang tersisa tidak perlu dilipat.
    final folds = !_allSessions && later.length > _laterRows + 1;
    final shown = folds ? later.take(_laterRows) : later;
    final started = !upcoming.first.start.isAfter(now);
    return [
      YbSectionTitle(started ? 'Sedang berlangsung' : 'Sesi berikutnya'),
      const SizedBox(height: 12),
      _NextSession(
        event: upcoming.first,
        memberId: _me,
        mine: _mine(upcoming.first),
        payFirst: _payFirst(upcoming.first),
        now: now,
        pop: pop,
        onToggle: (on) => _toggle(upcoming.first, on),
        onDecline: () => _answer(upcoming.first, Rsvp.tidak),
      ),
      if (later.isNotEmpty) ...[
        const SizedBox(height: 16),
        YbGroup(
          children: [
            for (final e in shown)
              _LaterSession(
                event: e,
                memberId: _me,
                mine: _mine(e),
                payFirst: _payFirst(e),
                onToggle: (on) => _toggle(e, on),
                onDecline: () => _answer(e, Rsvp.tidak),
              ),
            if (folds)
              InkWell(
                onTap: () => setState(() => _allSessions = true),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Center(
                    child: Text(
                      'Lihat ${later.length - _laterRows} sesi lagi',
                      style: YbText.body(
                        weight: FontWeight.w600,
                        color: YbColors.primary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    ];
  }

  Rsvp? _mine(SessionEvent e) => _sending[e.id] ?? e.rsvps[_me];

  /// Aturan iuran PB ini. Rekeningnya tidak diulang kalau sudah tertulis di
  /// nota ([billed]).
  List<YbFact> _rules(List<PaymentWay> ways, {required bool billed}) {
    final sys = widget.system;
    YbFact fact(String label, String value, [Widget? action]) =>
        (label: label, value: value, action: action);
    return [
      fact(
        'Kamu',
        widget.type == MemberType.tetap ? 'Member tetap' : 'Member insidental',
      ),
      fact(
        'Iuran',
        [
          if (sys.timing == DuesTiming.perOrang)
            '${formatRupiah(sys.matchPrice)} per match, '
                '${formatRupiah(sys.shuttlePrice)} per shuttlecock'
          else
            '${formatRupiah(_fee)} per sesi',
          ..._pb.feeNotes,
        ].join('\n'),
      ),
      if (sys.asksPaymentFirst)
        fact('Cara ikut', 'Kirim bukti bayar dulu, baru tercatat ikut'),
      if (sys.timing == DuesTiming.setelahTetap)
        fact('Dibayar', 'Setelah main, kalau kamu hadir'),
      fact('Batas bayar', sys.deadlineRule),
      if (sys.timing == DuesTiming.sebelum)
        fact(
          'Batal ikut',
          'Uang kembali kalau batal paling lambat ${sys.cancelHours} jam sebelum sesi',
        ),
      if (!billed)
        if (ways.isEmpty)
          fact('Transfer', 'Belum ditulis pengurus')
        else
          for (final way in ways)
            fact(
              way.title,
              way.number == null || way.holder == null
                  ? way.detail
                  : '${way.number}\na.n. ${way.holder}',
              way.copy == null ? null : CopyButton(way.copy!),
            ),
    ];
  }
}

/// Keterangan di bawah sakelar ikut. `todo`: ada yang perlu dikerjakan member.
/// [payFirst]: yang harus dibayar sebelum bisa ikut.
({String text, bool todo})? _answerNote(
  SessionEvent e,
  String memberId,
  Rsvp? mine,
  int payFirst,
) {
  final due = e.dues[memberId];
  return switch (mine) {
    Rsvp.tunggu => (
      text:
          'Daftar tunggu ke-${e.waitPosition(memberId) ?? 1}. Kamu otomatis '
          'ikut kalau ada yang batal.',
      todo: false,
    ),
    null || Rsvp.tidak when e.isFull => (
      text: 'Kuota penuh. Kalau dinyalakan, kamu masuk daftar tunggu.',
      todo: false,
    ),
    null when payFirst > 0 => (
      text: 'Bayar ${formatRupiah(payFirst)} dulu untuk ikut',
      todo: false,
    ),
    null => (text: 'Belum dijawab', todo: false),
    Rsvp.tidak => (text: 'Kamu tidak ikut', todo: false),
    Rsvp.ikut when due == null || !due.billable =>
      e.enrolled.containsKey(memberId)
          ? (text: 'Kamu diikutkan pengurus', todo: false)
          : null,
    Rsvp.ikut when due!.paid => (text: 'Iuran sudah lunas', todo: false),
    Rsvp.ikut when due!.awaitingCheck => (
      text: 'Bukti iuran sedang dicek',
      todo: false,
    ),
    Rsvp.ikut => (
      text:
          '${due!.isShort ? 'Sisa iuran' : 'Iuran'} '
          '${formatRupiah(due.remaining)} belum dibayar',
      todo: true,
    ),
  };
}

/// Jawaban "tidak" untuk sesi yang belum dijawab. Sakelar yang mati belum
/// berarti tidak ikut, jadi perlu tombolnya sendiri.
class _DeclineButton extends StatelessWidget {
  const _DeclineButton({required this.onPressed, this.onNight = false});

  final VoidCallback onPressed;
  final bool onNight;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      style: TextButton.styleFrom(
        foregroundColor: onNight ? YbColors.accent : YbColors.primary,
        padding: const EdgeInsets.fromLTRB(0, 10, 4, 10),
        minimumSize: const Size(44, 44),
        alignment: Alignment.centerLeft,
      ),
      onPressed: onPressed,
      child: const Text('Tidak bisa ikut'),
    ),
  );
}

/// Tiket sesi berikutnya, sama dengan tiket yang ditekan di Beranda dan PB-ku,
/// ditambah sakelar ikut.
class _NextSession extends StatelessWidget {
  const _NextSession({
    required this.event,
    required this.memberId,
    required this.mine,
    required this.payFirst,
    required this.now,
    required this.pop,
    required this.onToggle,
    required this.onDecline,
  });

  final SessionEvent event;
  final String memberId;
  final Rsvp? mine;
  final int payFirst;
  final DateTime now;
  final bool pop;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final soft = YbColors.onNight.withValues(alpha: 0.78);
    final started = !event.start.isAfter(now);
    final going = event.goingCount;
    final quota = event.quota;
    final count = quota == null ? '$going' : '$going/$quota';
    final people = switch (mine) {
      Rsvp.ikut => '$count pemain ikut, termasuk kamu',
      _ when event.isFull => 'Kuota penuh ($count pemain ikut)',
      _ when going == 0 => 'Belum ada yang ikut',
      _ => '$count pemain ikut',
    };
    final note = _answerNote(event, memberId, mine, payFirst);

    return YbTicket(
      stubWidth: 84,
      stub: TicketDateStub(date: event.start, large: true),
      pop: pop,
      body: Padding(
        padding: EdgeInsets.fromLTRB(18, 16, 14, started ? 18 : 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              event.title,
              style: YbText.body(
                size: 16,
                weight: FontWeight.w600,
                color: YbColors.onNight,
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                event.timeRange,
                style: YbText.score(size: 36, color: YbColors.onNight),
                softWrap: false,
              ),
            ),
            Text(
              '${event.venue}, ${event.courts}\u00A0lapangan',
              style: YbText.body(size: 14, color: soft),
            ),
            Text(people, style: YbText.body(size: 14, color: soft)),
            const SizedBox(height: 12),
            Container(
              height: 1.5,
              color: YbColors.onNight.withValues(alpha: 0.24),
            ),
            if (started)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(switch (mine) {
                  Rsvp.ikut => 'Sesi sudah dimulai. Kamu ikut.',
                  null => 'Sesi sudah dimulai. Kamu belum menjawab.',
                  _ => 'Sesi sudah dimulai. Kamu tidak ikut.',
                }, style: YbText.body(size: 14, color: YbColors.onNight)),
              )
            else ...[
              // Sakelar: menyala berarti ikut. Mematikannya berarti batal ikut.
              YbSwitchTile(
                onNight: true,
                contentPadding: EdgeInsets.only(
                  top: 8,
                  bottom: mine == null ? 0 : 8,
                ),
                title: Text(
                  'Ikut sesi ini',
                  style: YbText.body(
                    weight: FontWeight.w600,
                    color: YbColors.onNight,
                  ),
                ),
                subtitle: note == null
                    ? null
                    : Text(
                        note.text,
                        style: YbText.body(
                          size: 14,
                          weight: note.todo ? FontWeight.w600 : FontWeight.w400,
                          color: note.todo ? YbColors.accent : soft,
                        ),
                      ),
                value: mine == Rsvp.ikut || mine == Rsvp.tunggu,
                onChanged: onToggle,
              ),
              if (mine == null)
                _DeclineButton(onPressed: onDecline, onNight: true),
            ],
          ],
        ),
      ),
    );
  }
}

/// Belum ada jadwal: tiket dengan potongan tanggal yang masih kosong, sama
/// seperti di PB-ku.
class _NoSession extends StatelessWidget {
  const _NoSession({required this.pop});

  final bool pop;

  @override
  Widget build(BuildContext context) => YbTicket(
    stubWidth: 84,
    pop: pop,
    dashColor: YbColors.accent.withValues(alpha: 0.6),
    stub: const TicketEmptyStub(),
    body: Padding(
      padding: const EdgeInsets.fromLTRB(18, 20, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Jadwal belum keluar',
              style: YbText.display(size: 19, color: YbColors.onNight),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Sesi baru muncul di sini setelah pengurus membuatnya.',
            style: YbText.body(
              size: 14,
              color: YbColors.onNight.withValues(alpha: 0.78),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Satu sesi setelah yang berikutnya: tanggal di kiri, sakelar ikut di kanan.
class _LaterSession extends StatelessWidget {
  const _LaterSession({
    required this.event,
    required this.memberId,
    required this.mine,
    required this.payFirst,
    required this.onToggle,
    required this.onDecline,
  });

  final SessionEvent event;
  final String memberId;
  final Rsvp? mine;
  final int payFirst;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final start = event.start;
    final small = YbText.body(size: 14, color: YbColors.muted);
    final label = YbText.body(
      size: 11,
      weight: FontWeight.w800,
      color: YbColors.muted,
      height: 1.2,
    ).copyWith(letterSpacing: 1);
    final on = mine == Rsvp.ikut || mine == Rsvp.tunggu;
    final note = _answerNote(event, memberId, mine, payFirst);
    // Huruf HP sangat besar: sakelarnya turun ke bawah keterangan sesi.
    final stacked = ybStacked(context);
    final join = MergeSemantics(
      child: Semantics(
        label: 'Ikut ${event.title}, ${formatFullDate(start)}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onToggle(!on),
          child: Flex(
            direction: stacked ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min,
            spacing: stacked ? 8 : 0,
            children: [
              YbSwitch(value: on, onChanged: onToggle),
              ExcludeSemantics(
                child: Text(
                  'Ikut',
                  style: YbText.body(
                    size: 13,
                    weight: FontWeight.w600,
                    color: on ? YbColors.ink : YbColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 8, mine == null ? 4 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: formatFullDate(start),
            excludeSemantics: true,
            // Lebarnya sama untuk semua tanggal, supaya tulisan di kanannya
            // sejajar antarbaris.
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: ybWithText(context, 32)),
              child: Column(
                children: [
                  Text(dayShort[start.weekday]!.toUpperCase(), style: label),
                  Text('${start.day}', style: YbText.score(size: 28)),
                  Text(
                    monthNames[start.month - 1].substring(0, 3).toUpperCase(),
                    style: label,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  style: YbText.body(size: 16, weight: FontWeight.w600),
                ),
                Text(
                  '${event.timeRange}, ${event.venue}, '
                  '${event.courts}\u00A0lapangan',
                  style: small,
                ),
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      note.text,
                      style: note.todo
                          ? YbText.body(
                              size: 14,
                              weight: FontWeight.w700,
                              color: YbColors.warning,
                            )
                          : small,
                    ),
                  ),
                if (stacked) join,
                if (mine == null) _DeclineButton(onPressed: onDecline),
              ],
            ),
          ),
          if (!stacked) ...[const SizedBox(width: 8), join],
        ],
      ),
    );
  }
}

/// Iuran yang masih diurus pengurus: bukti yang menunggu dicek, atau uang yang
/// sedang dikembalikan.
class _OpenDue extends StatelessWidget {
  const _OpenDue({
    required this.event,
    required this.due,
    required this.system,
    required this.manager,
    required this.onRequestRefund,
  });

  final SessionEvent event;
  final Due due;
  final DuesSystem system;
  final String manager;
  final VoidCallback onRequestRefund;

  @override
  Widget build(BuildContext context) {
    final refund = due.refund;
    final (status, tone, note) = switch (refund?.status) {
      RefundStatus.perlu => (
        'Akan dikembalikan',
        YbTagTone.pending,
        refund!.requested
            ? 'Pengajuanmu disetujui. $manager akan mentransfer balik.'
            : 'Kamu batal tepat waktu. $manager akan mentransfer balik.',
      ),
      RefundStatus.diajukan => (
        'Pengembalian diajukan',
        YbTagTone.pending,
        'Alasan: ${refund!.reason?.toLowerCase() ?? '-'}. $manager akan memutuskan dan bisa menghubungimu.',
      ),
      RefundStatus.tidakKembali => (
        'Tidak dikembalikan',
        YbTagTone.neutral,
        'Kamu batal kurang dari ${system.cancelHours} jam sebelum sesi. Ada alasan mendesak? Ajukan ke pengurus.',
      ),
      _ => (
        'Menunggu dicek',
        YbTagTone.pending,
        due.cancelledAt != null
            ? 'Kamu batal ikut. Kalau buktinya disetujui, uangnya mengikuti aturan pembatalan.'
            : due.received > 0
            ? '${formatRupiah(due.received)} sudah masuk. Statusnya jadi lunas setelah $manager mengecek bukti tambahanmu.'
            : 'Statusnya jadi lunas setelah $manager mengecek buktimu.',
      ),
    };
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AmountLine(
            event.title,
            amount: refund == null ? due.remaining : due.moneyIn,
          ),
          Text(
            '${formatFullDate(event.start)}, ${event.timeRange}',
            style: YbText.body(size: 14, color: YbColors.muted),
          ),
          const SizedBox(height: 8),
          YbStatusText(status, tone: tone, size: 14),
          Text(note, style: YbText.body(size: 14, color: YbColors.muted)),
          if (refund?.status == RefundStatus.tidakKembali) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: onRequestRefund,
              child: const Text('Ajukan pengembalian'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Iuran terakhir yang sudah lunas, dengan cap seperti di kuitansi.
class _PaidSlip extends StatelessWidget {
  const _PaidSlip({required this.event, required this.due});

  final SessionEvent event;
  final Due due;

  @override
  Widget build(BuildContext context) => YbCard(
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatRupiah(due.amount),
                  style: YbText.score(size: 34),
                ),
              ),
              Text(
                '${event.title}, ${formatFullDate(event.start)}',
                style: YbText.body(size: 14, color: YbColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        const YbStamp('Lunas'),
      ],
    ),
  );
}

/// P28b: alasan mengajukan pengembalian setelah batal mendadak.
class _RefundSheet extends StatefulWidget {
  const _RefundSheet();

  @override
  State<_RefundSheet> createState() => _RefundSheetState();
}

class _RefundSheetState extends State<_RefundSheet> {
  static const _reasons = [
    'Sakit',
    'Keperluan mendadak',
    'Cuaca atau transportasi',
    'Lainnya',
  ];
  String? _reason;
  final _other = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  void _submit() {
    if (_reason == null) {
      setState(
        () => _error = 'Pilih alasan dulu supaya pengurus bisa memutuskan.',
      );
      return;
    }
    if (_reason == 'Lainnya' && _other.text.trim().isEmpty) {
      setState(
        () => _error = 'Tulis alasannya singkat, misalnya "anak sakit".',
      );
      return;
    }
    Navigator.of(context)
        .pop(_reason == 'Lainnya' ? _other.text.trim() : _reason);
  }

  @override
  Widget build(BuildContext context) =>
      DiscardGuard(dirty: _reason != null, child: _sheet(context));

  Widget _sheet(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          24,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Ajukan pengembalian', style: YbText.display(size: 22)),
              const SizedBox(height: 16),
              const FieldLabel('Alasan'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in _reasons)
                    YbChoiceChip(
                      label: r,
                      selected: _reason == r,
                      onTap: () => setState(() {
                        _reason = r;
                        _error = null;
                      }),
                    ),
                ],
              ),
              if (_reason == 'Lainnya') ...[
                const SizedBox(height: 12),
                Semantics(
                  label: 'Alasan lain',
                  child: TextField(
                    controller: _other,
                    decoration: const InputDecoration(
                      hintText: 'Tulis alasannya',
                    ),
                  ),
                ),
              ],
              if (_error != null) FieldError(_error!),
              const SizedBox(height: 12),
              Text(
                'Pengurus bisa menyetujui atau menolak. Uang belum tentu kembali.',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _submit,
                child: const Text('Kirim pengajuan'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Batal'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
