import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/date_chip.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart'
    show YbFitLabel, YbFitText, ybCompact, ybStacked;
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
import 'session_goers.dart';
import 'session_reply.dart' show confirmCancelSession;

/// Isi halaman PB untuk member: iuran yang belum dibayar, bukti yang menunggu
/// dicek, latihan berikutnya dengan tombol ikut, sesi lain, riwayat, dan
/// aturan iuran. Pita iuran dan latihan berikutnya selebar layar, jadi taruh
/// tanpa jarak di kiri kanan.
///
/// Member hanya menjawab ikut, mengirim bukti transfer, dan mengajukan
/// pengembalian.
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
      onSend: (path) => widget.onJoinPaid(e.id, path),
      onWait: () => _answer(e, Rsvp.ikut),
    );
  }

  Future<bool> _sendProof(List<String> eventIds, String path) {
    _billFirst ??= true;
    return widget.onProof(eventIds, path);
  }

  Future<void> _ask() => askManager(context, _pb);

  Future<void> _cancel(SessionEvent e) async {
    final ok = await confirmCancelSession(
      context,
      event: e,
      memberId: _me,
      system: widget.system,
      now: widget.now,
    );
    if (ok && mounted) await _answer(e, Rsvp.tidak);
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
    final waiting = [
      for (final d in dues.open)
        if (d.$2.refund == null) d,
    ];
    final refunds = [
      for (final d in dues.open)
        if (d.$2.refund != null) d,
    ];
    final billed = dues.unpaid.isNotEmpty || waiting.isNotEmpty;
    final billFirst = _billFirst ?? billed;
    // Tanpa cara transfer, nota sudah punya tombol bertanya sendiri.
    final asksInBill = dues.unpaid.isNotEmpty && ways.isEmpty;

    final money = [
      if (dues.unpaid.isNotEmpty)
        BillSlip(
          dues: dues.unpaid,
          memberId: _me,
          system: widget.system,
          fee: _fee,
          ways: ways,
          now: widget.now,
          onSend: _sendProof,
          managerName: _managerShort,
          onAsk: _ask,
        ),
      for (final group in proofGroups(waiting))
        ProofSlip(
          key: ValueKey(group.first.$1.id),
          dues: group,
          ways: ways,
          now: widget.now,
          onSend: _sendProof,
        ),
    ];
    final upcoming =
        widget.events.where((e) => e.end.isAfter(widget.now)).toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    final history = dues.done.take(_historyRows);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (billFirst && money.isNotEmpty) ...[
          ...money,
          const SizedBox(height: 14),
        ],
        _NextBand(
          event: upcoming.firstOrNull,
          pb: _pb,
          now: widget.now,
          child: upcoming.isEmpty ? null : _nextAnswer(upcoming.first),
        ),
        if (!billFirst) ...money,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (upcoming.length > 1) ..._others(upcoming.skip(1).toList()),
              if (refunds.isNotEmpty) ...[
                const _Heading('Uang kembali'),
                YbGroup(
                  children: [
                    for (final (e, due) in refunds)
                      _RefundRow(
                        event: e,
                        due: due,
                        system: widget.system,
                        manager: _managerShort,
                        onRequestRefund: () => _requestRefund(e),
                      ),
                  ],
                ),
              ],
              if (history.isNotEmpty) ...[
                _Heading(
                  'Riwayat',
                  action: 'Lihat semua',
                  onAction: () => context.push('/riwayat'),
                ),
                YbGroup(
                  dividerInset: 0,
                  children: [
                    for (final (e, due) in history)
                      _PastDue(event: e, due: due),
                  ],
                ),
              ],
              _Heading(
                'Aturan iuran',
                side: widget.type == MemberType.tetap
                    ? 'Kamu member tetap'
                    : 'Kamu member insidental',
              ),
              _Rules(
                pb: _pb,
                system: widget.system,
                fee: _fee,
                ways: ways,
                // Rekeningnya tidak diulang kalau sudah tertulis di nota.
                showAccounts: dues.unpaid.isEmpty,
              ),
              if (!asksInBill) ...[
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  onPressed: _ask,
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: Text('Tanya $_managerShort'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static const _historyRows = 3;

  /// Sesi selain yang berikutnya, sebelum dilipat.
  static const _laterRows = 3;

  Rsvp? _mine(SessionEvent e) => _sending[e.id] ?? e.rsvps[_me];

  /// Tombol jawaban [e]. [sheet]: ada di lembar daftar yang ikut, yang ditutup
  /// dulu sebelum menjawab.
  Widget _buttons(
    SessionEvent e, {
    BuildContext? sheet,
    bool joinOnly = false,
  }) {
    void then(VoidCallback act) {
      if (sheet != null) Navigator.of(sheet).pop();
      act();
    }

    return SessionAnswerButtons(
      event: e,
      memberId: _me,
      mine: e.rsvps[_me],
      onNight: sheet == null,
      joinOnly: joinOnly,
      sending: _sending.containsKey(e.id),
      onJoin: () => then(() => _join(e)),
      onDecline: () => then(() => _answer(e, Rsvp.tidak)),
      onCancel: () => then(() => _cancel(e)),
    );
  }

  /// Siapa yang ikut latihan berikutnya, dan jawabanku.
  Widget _nextAnswer(SessionEvent e) {
    final mine = _mine(e);
    final started = !e.start.isAfter(widget.now);
    final note = started ? null : _answerNote(e, _me, mine, _payFirst(e));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SessionGoers(
          event: e,
          mine: mine,
          showSeats: false,
          footer: started
              ? null
              : (sheet) => _buttons(e, sheet: sheet, joinOnly: true),
        ),
        const SizedBox(height: 14),
        if (started)
          Text(switch (mine) {
            Rsvp.ikut => 'Sesi sudah dimulai. Kamu ikut.',
            null => 'Sesi sudah dimulai. Kamu belum menjawab.',
            _ => 'Sesi sudah dimulai. Kamu tidak ikut.',
          }, style: YbText.body(size: 14, color: YbColors.onNight))
        else
          _buttons(e),
        if (note != null) ...[
          const SizedBox(height: 10),
          Text(
            note.text,
            style: YbText.body(
              size: 13,
              weight: note.todo ? FontWeight.w600 : FontWeight.w400,
              color: note.todo ? YbColors.accent : YbBrand.nightMuted,
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _others(List<SessionEvent> later) {
    // Satu sesi yang tersisa tidak perlu dilipat.
    final folds = !_allSessions && later.length > _laterRows + 1;
    final shown = folds ? later.take(_laterRows).toList() : later;
    final month = formatMonth(shown.first.start);
    final oneMonth = shown.every((e) => formatMonth(e.start) == month);
    return [
      _Heading('Sesi lain', side: oneMonth ? month : null),
      YbGroup(
        dividerInset: 0,
        highlight: shown.any((e) => _mine(e) == null),
        children: [
          for (final e in shown)
            _LaterSession(
              event: e,
              memberId: _me,
              mine: _mine(e),
              payFirst: _payFirst(e),
              sending: _sending.containsKey(e.id),
              fullDate: !oneMonth,
              onJoin: () => _join(e),
              onOpen: () => showGoersSheet(
                context,
                event: e,
                mine: _mine(e),
                choices: true,
                footer: (sheet) => _buttons(e, sheet: sheet),
              ),
            ),
          if (folds)
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () => setState(() => _allSessions = true),
              child: Text('Lihat ${later.length - _laterRows} sesi lagi'),
            ),
        ],
      ),
    ];
  }
}

/// Jadwal dan iuran satu member, dilihat pengurusnya ("Lihat sebagai member").
/// Susunannya sama dengan [ClubMemberView], tanpa satu pun tombol jawab, bayar,
/// atau kirim bukti.
class ClubMemberPreview extends StatelessWidget {
  const ClubMemberPreview({
    super.key,
    required this.pb,
    required this.memberId,
    required this.events,
    required this.now,
    required this.system,
  });

  final Pb pb;
  final String memberId;
  final List<SessionEvent> events;
  final DateTime now;
  final DuesSystem system;

  @override
  Widget build(BuildContext context) {
    final dues = memberDues(events, memberId);
    final ways = paymentWays(pb.paymentInfo);
    final waiting = [
      for (final d in dues.open)
        if (d.$2.refund == null) d,
    ];
    final upcoming = events.where((e) => e.end.isAfter(now)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dues.unpaid.isNotEmpty)
          BillGlance(dues: dues.unpaid, system: system, ways: ways, now: now),
        for (final (e, due) in waiting)
          MoneyBand(
            color: YbPalette.light.primarySoft,
            ink: YbColors.onAccent,
            icon: Icons.schedule_rounded,
            titleColor: YbPalette.light.primary,
            title: 'Menunggu dicek',
            amount: due.remaining,
            note: '${e.title}, ${formatFullDate(e.start)}',
          ),
        if (dues.unpaid.isNotEmpty || waiting.isNotEmpty)
          const SizedBox(height: 14),
        _NextBand(
          event: upcoming.firstOrNull,
          pb: pb,
          now: now,
          child: upcoming.isEmpty
              ? null
              : SessionGoers(
                  event: upcoming.first,
                  mine: null,
                  showSeats: false,
                ),
        ),
        if (upcoming.isNotEmpty && upcoming.first.rsvps[memberId] != Rsvp.ikut)
          _line(upcoming.first),
        for (final e in upcoming.skip(1)) _line(e),
      ],
    );
  }

  Widget _line(SessionEvent e) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: YbColors.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            SizedBox(
              width: 42,
              child: ExcludeSemantics(
                child: Text(
                  '${e.start.day}',
                  textScaler: TextScaler.noScaling,
                  style: YbText.score(size: 25),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  YbFitText(
                    '${e.title}, ${e.timeRange}',
                    style: YbText.body(weight: FontWeight.w600),
                    minSize: 11,
                    maxLines: 4,
                  ),
                  YbFitText(
                    formatFullDate(e.start),
                    style: YbText.label(),
                    minSize: 11,
                    maxLines: 4,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            switch (e.rsvps[memberId]) {
              Rsvp.ikut => const _Done('Ikut'),
              Rsvp.tunggu => Text(
                'Antrean ke-${e.waitPosition(memberId) ?? 1}',
                style: YbText.label(),
              ),
              Rsvp.tidak => Text('Tidak ikut', style: YbText.label()),
              null => Text('Belum dijawab', style: YbText.label()),
            },
          ],
        ),
      ),
    ),
  );
}

/// "Januari 2027"
String formatMonth(DateTime d) => '${monthNames[d.month - 1]} ${d.year}';

/// Keterangan di bawah jawaban. `todo`: ada yang perlu dikerjakan member.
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
      text: 'Kamu otomatis ikut kalau ada yang batal.',
      todo: false,
    ),
    null when e.isFull => (
      text: 'Kuota penuh. Kamu otomatis ikut kalau ada yang batal.',
      todo: false,
    ),
    null when payFirst > 0 => (
      text: 'Bayar ${formatRupiah(payFirst)} dulu untuk ikut',
      todo: false,
    ),
    null || Rsvp.tidak => null,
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

/// Judul bagian di halaman PB-ku, dengan keterangan atau tautan di kanannya.
class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.side, this.action, this.onAction});

  final String title;
  final String? side;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: YbText.display(size: 20)),
          ),
          if (side case final side?)
            Text(side, style: YbText.body(size: 13, color: YbColors.muted)),
          if (action case final action?)
            TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(44, 44),
              ),
              onPressed: onAction,
              child: Text(action),
            ),
        ],
      ),
    ),
  );
}

/// Latihan berikutnya di atas biru malam, selebar layar. Tanpa jadwal, pitanya
/// menyebut kapan jadwalnya muncul.
class _NextBand extends StatelessWidget {
  const _NextBand({
    required this.event,
    required this.pb,
    required this.now,
    required this.child,
  });

  final SessionEvent? event;
  final Pb pb;
  final DateTime now;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final soft = YbText.body(color: YbBrand.nightMuted);
    final e = event;
    return Material(
      color: YbColors.night,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: e == null
              ? [
                  Semantics(
                    header: true,
                    child: Text(
                      'Jadwal belum keluar',
                      style: YbText.display(size: 20, color: YbColors.onNight),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Sesi baru muncul di sini setelah pengurus membuatnya.',
                    style: soft,
                  ),
                ]
              : [
                  Semantics(
                    header: true,
                    child: Text(
                      _title(e),
                      style: YbText.body(
                        weight: FontWeight.w600,
                        color: YbColors.accent,
                      ),
                    ),
                  ),
                  Text(
                    [
                      formatFullDate(e.start),
                      if (e.venue != pb.venue) e.venue,
                    ].join(', '),
                    style: soft,
                  ),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: 12,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          e.timeRange,
                          softWrap: false,
                          style: YbText.score(
                            size: 36,
                            color: YbColors.onNight,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text.rich(
                          TextSpan(
                            text: '${e.goingCount}',
                            style: YbText.body(
                              weight: FontWeight.w600,
                              color: YbColors.onNight,
                            ),
                            children: [
                              TextSpan(
                                text: switch (e.quota) {
                                  final quota? => ' dari $quota pemain',
                                  null => ' pemain',
                                },
                                style: soft,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  child!,
                ],
        ),
      ),
    );
  }

  /// "Latihan berikutnya", atau nama sesinya kalau pengurus menulis sendiri.
  String _title(SessionEvent e) => !e.start.isAfter(now)
      ? '${e.title}, sedang berlangsung'
      : e.title == 'Latihan rutin'
      ? 'Latihan berikutnya'
      : '${e.title} berikutnya';
}

/// Satu sesi setelah yang berikutnya: tanggalnya di kiri, tombol ikut di
/// kanan. Barisnya ditekan untuk melihat siapa yang ikut, menolak, atau
/// mengubah jawaban.
class _LaterSession extends StatelessWidget {
  const _LaterSession({
    required this.event,
    required this.memberId,
    required this.mine,
    required this.payFirst,
    required this.sending,
    required this.fullDate,
    required this.onJoin,
    required this.onOpen,
  });

  final SessionEvent event;
  final String memberId;
  final Rsvp? mine;
  final int payFirst;
  final bool sending;

  /// Sesinya tidak sebulan, jadi bulannya ditulis di tiap baris.
  final bool fullDate;
  final VoidCallback onJoin;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final small = YbText.body(size: 13, color: YbColors.muted);
    final note = _answerNote(event, memberId, mine, payFirst);
    final Widget end = switch (mine) {
      _ when sending => const SizedBox(
        width: 64,
        height: 40,
        child: Center(child: YbLoading(radius: 10)),
      ),
      null => Semantics(
        label:
            '${event.isFull ? 'Antre' : 'Ikut'} ${event.title}, '
            '${formatFullDate(event.start)}',
        excludeSemantics: true,
        child: FilledButton(
          style: YbButtons.blue.merge(YbButtons.small),
          onPressed: onJoin,
          child: Text(event.isFull ? 'Antre' : 'Ikut'),
        ),
      ),
      Rsvp.ikut => const _Done('Kamu ikut'),
      Rsvp.tunggu => Text(
        'Antrean ke-${event.waitPosition(memberId) ?? 1}',
        style: YbText.body(size: 13, weight: FontWeight.w600),
      ),
      Rsvp.tidak => Text('Tidak ikut', style: small),
    };
    return _SessionLine(
      date: event.start,
      night: true,
      title: event.title,
      subtitle: fullDate
          ? '${formatLongDate(event.start)}, ${event.timeRange}'
          : event.timeRange,
      note: note == null
          ? null
          : Text(
              note.text,
              style: note.todo
                  ? YbText.body(
                      size: 13,
                      weight: FontWeight.w600,
                      color: YbColors.warning,
                    )
                  : small,
            ),
      hint: 'Lihat siapa yang ikut',
      onTap: onOpen,
      end: end,
    );
  }
}

/// Iuran yang sudah selesai di Riwayat.
class _PastDue extends StatelessWidget {
  const _PastDue({required this.event, required this.due});

  final SessionEvent event;
  final Due due;

  @override
  Widget build(BuildContext context) {
    final (label, tone) = switch (due.refund?.status) {
      null => ('Lunas', YbTagTone.success),
      RefundStatus.selesai => ('Dikembalikan', YbTagTone.neutral),
      _ => ('Tidak dikembalikan', YbTagTone.neutral),
    };
    final amount = formatRupiahShort(due.moneyIn);
    return _SessionLine(
      date: event.start,
      title: event.title,
      subtitle: formatLongDate(event.start),
      end: Flex(
        // Di layar sempit ujungnya ada di bawah nama, jadi cukup sebaris.
        direction: ybCompact(context) ? Axis.horizontal : Axis.vertical,
        mainAxisSize: MainAxisSize.min,
        spacing: ybCompact(context) ? 10 : 0,
        crossAxisAlignment: ybCompact(context)
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.end,
        children: [
          Text(
            amount.replaceFirst('Rp', ''),
            semanticsLabel: amount,
            style: YbText.score(size: 21),
          ),
          if (tone == YbTagTone.success)
            _Done(label)
          else
            YbStatusText(label, tone: tone),
        ],
      ),
    );
  }
}

/// Status beres: centang dan tulisan hijau.
class _Done extends StatelessWidget {
  const _Done(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.check_rounded, size: 16, color: YbColors.success),
      const SizedBox(width: 4),
      Text(
        label,
        style: YbText.body(
          size: 13,
          weight: FontWeight.w600,
          color: YbColors.success,
        ),
      ),
    ],
  );
}

/// Susunan baris sesi: kotak tanggal, namanya, dan isi di ujung kanan. Di
/// layar kecil berhuruf besar, ujungnya turun ke bawah nama.
class _SessionLine extends StatelessWidget {
  const _SessionLine({
    required this.date,
    required this.title,
    required this.subtitle,
    required this.end,
    this.night = false,
    this.note,
    this.hint,
    this.onTap,
  });

  final DateTime date;
  final bool night;
  final String title;
  final String subtitle;
  final Widget? note;
  final Widget end;
  final String? hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final below = ybCompact(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            YbDateChip(date, night: night),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    button: onTap != null,
                    hint: hint,
                    child: Text(title, style: YbText.display(size: 16)),
                  ),
                  Text(
                    subtitle,
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                  ?note,
                  if (below) ...[
                    const SizedBox(height: 8),
                    FittedBox(fit: BoxFit.scaleDown, child: end),
                  ],
                ],
              ),
            ),
            if (!below) ...[
              const SizedBox(width: 12),
              // Paling lebar separuh baris, supaya nama sesinya tetap muat.
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * 0.36,
                ),
                child: FittedBox(fit: BoxFit.scaleDown, child: end),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Aturan iuran PB ini dalam kotak-kotak pendek: nominal, batas bayar, dan apa
/// yang terjadi kalau batal.
class _Rules extends StatelessWidget {
  const _Rules({
    required this.pb,
    required this.system,
    required this.fee,
    required this.ways,
    required this.showAccounts,
  });

  final Pb pb;
  final DuesSystem system;
  final int fee;
  final List<PaymentWay> ways;
  final bool showAccounts;

  @override
  Widget build(BuildContext context) {
    final perPerson = system.timing == DuesTiming.perOrang;
    final notes = pb.feeNotes;
    final covers = notes.where((n) => n.startsWith('Termasuk')).firstOrNull;
    final rest = notes.where((n) => n != covers);
    final cash = ways.any((w) => w.cash);
    final transfer = ways.any((w) => !w.cash);
    final facts = [
      _Fact(
        icon: Icons.payments_outlined,
        label: 'Iuran',
        value: formatRupiah(perPerson ? system.matchPrice : fee),
        note: [
          [
            if (perPerson)
              'Per match, ${formatRupiah(system.shuttlePrice)} per shuttlecock'
            else
              'Per sesi',
            if (covers != null)
              covers
                  .replaceFirst('Termasuk', 'termasuk')
                  .replaceFirst(RegExp(r'\.$'), ''),
          ].join(', '),
          ...rest,
        ].join('. '),
      ),
      _Fact(
        icon: Icons.calendar_month_outlined,
        label: 'Batas bayar',
        value: system.afterPlay ? system.deadlineRule : 'Sebelum main',
        note: switch ((transfer, cash)) {
          (true, true) => 'Transfer atau tunai',
          (true, false) => 'Lewat transfer',
          (false, true) => 'Tunai',
          _ => 'Cara bayarnya tanya pengurus',
        },
      ),
    ];
    Widget wide(IconData icon, String title, String note) => YbCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Icon(icon, size: 22, color: YbColors.primary),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: YbText.display(size: 16)),
                Text(note, style: YbText.body(size: 13, color: YbColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (ybStacked(context))
          ...facts
        else
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [for (final fact in facts) Expanded(child: fact)],
            ),
          ),
        if (system.asksPaymentFirst)
          wide(
            Icons.receipt_long_outlined,
            'Bayar dulu, baru ikut',
            'Kamu tercatat ikut setelah buktinya terkirim',
          ),
        if (system.timing == DuesTiming.setelahTetap)
          wide(
            Icons.how_to_reg_outlined,
            'Bayar setelah main',
            'Hanya kalau kamu hadir',
          ),
        if (!system.afterPlay)
          wide(
            Icons.undo_rounded,
            'Batal? Uang kembali',
            'Paling lambat ${system.cancelHours} jam sebelum sesi',
          ),
        if (showAccounts)
          for (final way in ways)
            if (!way.cash)
              YbCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: PayAccount(way),
              ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({
    required this.icon,
    required this.label,
    required this.value,
    required this.note,
  });

  final IconData icon;
  final String label;
  final String value;
  final String note;

  @override
  Widget build(BuildContext context) => YbCard(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    child: MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: YbColors.primary),
          const SizedBox(height: 7),
          Text(label, style: YbText.body(size: 13, color: YbColors.muted)),
          // Nominal tidak pernah patah; kalimat boleh turun baris.
          if (value.contains(' '))
            Text(value, style: YbText.display(size: 17))
          else
            YbFitLabel(value, style: YbText.display(size: 17)),
          const SizedBox(height: 4),
          Text(note, style: YbText.body(size: 13, color: YbColors.muted)),
        ],
      ),
    ),
  );
}

/// Uang yang sedang dikembalikan pengurus, atau yang belum tentu kembali.
class _RefundRow extends StatelessWidget {
  const _RefundRow({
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
      _ => (
        'Tidak dikembalikan',
        YbTagTone.neutral,
        'Kamu batal kurang dari ${system.cancelHours} jam sebelum sesi. Ada alasan mendesak? Ajukan ke pengurus.',
      ),
    };
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AmountLine(event.title, amount: due.moneyIn),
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
          20,
          24,
          20,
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
