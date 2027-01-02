import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../core/widgets/fit_text.dart' show ybCompact, ybStacked;
import '../../core/widgets/money.dart';
import '../../core/widgets/people.dart';
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../club/data/club_models.dart' show MembershipSummary;
import '../club/pages/membership_empty.dart';
import '../club/pages/pay_first_sheet.dart';
import '../club/pages/session_goers.dart';
import '../club/state/club_providers.dart';
import '../club/state/goers_providers.dart';
import '../manage/data/manage_models.dart';
import '../manage/state/manage_providers.dart' show manageProvider, nowProvider;
import '../pb/data/pb_models.dart' show Pb;
import '../pb/pages/public_members.dart' show PublicMember;
import '../pb/state/providers.dart';
import 'data/activity_feed.dart';
import 'manager_invite_card.dart' show ManagerInviteAnswer;
import 'state/notices.dart';

/// Notifikasi pemain, dari yang paling baru. Tiap kabar satu kartu: yang
/// menunggu jawaban bertepi gelap, yang soal uang berlajur kuning.
///
/// Notifikasi baru juga muncul di HP; mengetuknya membuka halaman ini.
class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(playerNoticesProvider);
    if (notices.isEmpty) return const _Empty();
    final now = ref.watch(nowProvider)();
    final pbs = {
      for (final pb in ref.watch(pbListProvider).value ?? const <Pb>[])
        pb.id: pb,
    };
    final (:recent, :older) = noticeOrder(notices, now);
    Widget card(PlayerNotice n) => Padding(
      key: ValueKey((n.pbId, n.kind, n.event?.id ?? (n.title, n.time))),
      padding: const EdgeInsets.only(bottom: 14),
      child: _NoticeTile(notice: n, pb: pbs[n.pbId], now: now),
    );
    final muted = YbText.body(size: 13, color: YbColors.muted);
    return Scaffold(
      body: YbCollapsingTitle(
        title: 'Notifikasi',
        back: true,
        child: ListView(
          padding: EdgeInsets.only(bottom: ybScrollBottom(context, 0)),
          children: [
            const YbNightHeader(title: 'Notifikasi'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final n in recent) card(n),
                  if (older.isNotEmpty) ...[
                    if (recent.isNotEmpty)
                      Padding(
                        key: const ValueKey('garis-lama'),
                        padding: const EdgeInsets.only(top: 4, bottom: 10),
                        child: Text('Lebih dari seminggu lalu', style: muted),
                      ),
                    for (final n in older) card(n),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Sudah semua.',
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Belum ada kabar: apa saja yang nanti muncul di sini.
class _Empty extends ConsumerWidget {
  const _Empty();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = ref.watch(membershipLoadProvider) == MembershipLoad.ready;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const YbNightHeader(title: 'Notifikasi'),
          Expanded(
            child: ready
                ? const YbCourtEmpty(
                    title: 'Belum ada notifikasi',
                    children: [
                      SizedBox(height: 6),
                      YbFlatList(
                        children: [
                          YbListRow(
                            flat: true,
                            icon: Icons.calendar_month_outlined,
                            title: 'Ajakan main',
                            subtitle: 'Jawab ikut atau tidak bisa',
                          ),
                          YbListRow(
                            flat: true,
                            icon: Icons.payments_outlined,
                            title: 'Iuran',
                            subtitle: 'Tagihan dan batas bayarnya',
                          ),
                        ],
                      ),
                    ],
                  )
                : const SingleChildScrollView(
                    padding: EdgeInsets.all(20),
                    child: MembershipEmpty(child: SizedBox.shrink()),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Satu kabar: PB-nya, waktunya, lalu isinya dan yang bisa dilakukan.
class _NoticeTile extends StatelessWidget {
  const _NoticeTile({
    required this.notice,
    required this.pb,
    required this.now,
  });

  final PlayerNotice notice;
  final Pb? pb;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final n = notice;
    final name = Text(
      pb?.name ?? n.pbName ?? 'PB',
      style: YbText.body(weight: FontWeight.w600),
    );
    final age = switch (noticeAge(n, now)) {
      final age? => Text(
        age,
        style: YbText.body(size: 13, color: YbColors.muted),
      ),
      null => null,
    };
    final asks = const {
      NoticeKind.session,
      NoticeKind.managerInvite,
    }.contains(n.kind);
    final money = const {
      NoticeKind.unpaid,
      NoticeKind.reminder,
      NoticeKind.short,
      NoticeKind.rejected,
    }.contains(n.kind);
    // PB yang belum membalas dan PB yang diurus belum tentu ada di PB-ku, jadi
    // yang dibuka profilnya.
    void open() => context.push(
      const {
            NoticeKind.followUp,
            NoticeKind.newOwner,
            NoticeKind.managerInvite,
            NoticeKind.managerAnswer,
            NoticeKind.pbSuspended,
            NoticeKind.joinDeclined,
          }.contains(n.kind)
          ? '/pb/${n.pbId}'
          : '/pb-ku/${n.pbId}',
    );
    return Material(
      color: YbColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(YbRadius.lg),
        side: asks
            ? BorderSide(color: YbDepth.popEdge, width: 1.5)
            : YbDepth.hairline,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            left: money
                ? const BorderSide(color: YbBrand.dueBar, width: 6)
                : BorderSide.none,
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(money ? 20 : 16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: open,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Semantics(
                    header: true,
                    // Di layar sempit waktunya di bawah, supaya namanya utuh.
                    child: ybCompact(context)
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [name, ?age],
                          )
                        : Row(
                            children: [
                              Expanded(child: name),
                              if (age != null) ...[
                                const SizedBox(width: 12),
                                age,
                              ],
                            ],
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              _NoticeBody(notice: n, now: now),
            ],
          ),
        ),
      ),
    );
  }
}

/// Isi satu kabar, lalu yang bisa dilakukan.
class _NoticeBody extends StatelessWidget {
  const _NoticeBody({required this.notice, required this.now});

  final PlayerNotice notice;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final n = notice;
    void open() => context.push(n.route);
    final text = _Sentence(n, now);

    /// Kalimatnya, lalu satu tombol. [calm]: bukan hal yang mendesak.
    Widget act(String label, {bool calm = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        text,
        const SizedBox(height: 12),
        _ActionButton(label: label, onPressed: open, calm: calm),
      ],
    );
    Widget actOwn(String label, {bool calm = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        text,
        const SizedBox(height: 12),
        _OpenOwnPb(
          n,
          button: (open) =>
              _ActionButton(label: label, onPressed: open, calm: calm),
        ),
      ],
    );

    return switch (n.kind) {
      NoticeKind.session => _Invite(notice: n, now: now),
      NoticeKind.unpaid ||
      NoticeKind.reminder ||
      NoticeKind.short => _Money(notice: n, now: now, onPay: open),
      NoticeKind.rejected => act('Kirim bukti baru'),
      NoticeKind.followUp => act('Lihat PB tersimpan', calm: true),
      NoticeKind.newOwner || NoticeKind.pbSuspended => actOwn(n.action!),
      NoticeKind.managerInvite => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          text,
          const SizedBox(height: 14),
          ManagerInviteAnswer(n.invite!, onNight: false),
        ],
      ),
      NoticeKind.managerAnswer when !n.answer!.accepted => actOwn(
        'Ajak member lain',
        calm: true,
      ),
      NoticeKind.enrolled ||
      NoticeKind.reschedule ||
      NoticeKind.pbClosing => act('Lihat jadwal', calm: true),
      NoticeKind.joinAccepted => act('Lihat jadwal'),
      NoticeKind.joinDeclined => act('Buka halaman PB', calm: true),
      NoticeKind.paid || NoticeKind.managerAnswer => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle_rounded, size: 20, color: YbColors.success),
          const SizedBox(width: 8),
          Expanded(child: text),
        ],
      ),
    };
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.onPressed,
    this.calm = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool calm;

  @override
  Widget build(BuildContext context) => FilledButton(
    style:
        (calm
                ? FilledButton.styleFrom(
                    backgroundColor: YbColors.quiet,
                    foregroundColor: YbColors.ink,
                  )
                : YbButtons.blue)
            .merge(YbButtons.small),
    onPressed: onPressed,
    child: Text(label),
  );
}

/// Iuran: nominalnya besar, lalu telatnya, untuk sesi apa, dan tombol Bayar.
class _Money extends StatelessWidget {
  const _Money({required this.notice, required this.now, required this.onPay});

  final PlayerNotice notice;
  final DateTime now;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final n = notice;
    final short = n.kind == NoticeKind.short;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          dueTitle(n, now),
          style: YbText.body(
            size: 14,
            weight: FontWeight.w700,
            color: YbColors.warning,
          ),
        ),
        const SizedBox(height: 2),
        Text(dueNote(n), style: YbText.body(size: 13, color: YbColors.muted)),
      ],
    );
    final pay = _ActionButton(
      label: short ? 'Bayar sisanya' : 'Bayar',
      onPressed: onPay,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        YbBigMoney(n.amount, size: 36),
        const SizedBox(height: 2),
        if (ybCompact(context)) ...[
          text,
          const SizedBox(height: 10),
          pay,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: text),
              const SizedBox(width: 12),
              pay,
            ],
          ),
      ],
    );
  }
}

class _Sentence extends StatelessWidget {
  const _Sentence(this.notice, this.now);

  final PlayerNotice notice;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = noticeSentence(notice, now).text;
    return Text(
      // Tanggalnya utuh sebaris. Di huruf yang sangat besar tidak muat, jadi
      // boleh turun baris.
      ybStacked(context) ? text.replaceAll('\u00A0', ' ') : text,
      style: YbText.body(),
    );
  }
}

/// Tombol ke halaman pengurus PB yang dikabarkan.
class _OpenOwnPb extends ConsumerStatefulWidget {
  const _OpenOwnPb(this.notice, {required this.button});

  final PlayerNotice notice;
  final Widget Function(VoidCallback? open) button;

  @override
  ConsumerState<_OpenOwnPb> createState() => _OpenOwnPbState();
}

class _OpenOwnPbState extends ConsumerState<_OpenOwnPb> {
  bool _opening = false;

  Future<void> _open() async {
    setState(() => _opening = true);
    // Yang sedang dibuka di Mode Pengurus bisa PB lain.
    final error = await ref
        .read(manageProvider.notifier)
        .switchPb(widget.notice.pbId);
    if (!mounted) return;
    setState(() => _opening = false);
    if (error == null) {
      context.push(widget.notice.route);
    } else {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) => widget.button(_opening ? null : _open);
}

/// Ajakan main: kapan, siapa saja yang ikut, lalu dua tombol jawabannya.
class _Invite extends ConsumerStatefulWidget {
  const _Invite({required this.notice, required this.now});

  final PlayerNotice notice;
  final DateTime now;

  @override
  ConsumerState<_Invite> createState() => _InviteState();
}

class _InviteState extends ConsumerState<_Invite> {
  /// Jawaban yang sedang dikirim.
  Rsvp? _sending;

  /// PB yang meminta bayar dulu membuka notanya, bukan langsung tercatat.
  Future<void> _join() async {
    final pbId = widget.notice.pbId;
    final event = widget.notice.event!;
    final m = ref
        .read(membershipProvider)
        .where((m) => m.pbId == pbId)
        .firstOrNull;
    if (m == null || m.payFirst(event.id) == 0) return _answer(Rsvp.ikut);
    final pb = ref.read(pbByIdProvider(pbId)).value;
    if (pb == null) {
      unawaited(context.push(widget.notice.route));
      return;
    }
    final notifier = ref.read(membershipProvider.notifier);
    await joinWithPayment(
      context,
      pb: pb,
      event: event,
      memberId: m.memberId,
      system: m.duesSystem,
      fee: m.fee,
      now: ref.read(nowProvider)(),
      paymentInfo: m.paymentInfo,
      onSend: (path) => notifier.joinPaid(pbId, event.id, path),
      onWait: () => notifier.setRsvp(pbId, event.id, Rsvp.ikut),
    );
  }

  Future<void> _answer(Rsvp rsvp) async {
    if (_sending != null) return;
    final notice = widget.notice;
    final e = notice.event!;
    final full = e.isFull;
    // Setelah terjawab kabar ini hilang dari kartu, jadi keduanya diambil
    // sebelum menunggu.
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    HapticFeedback.lightImpact();
    setState(() => _sending = rsvp);
    final sent = await ref
        .read(membershipProvider.notifier)
        .setRsvp(notice.pbId, e.id, rsvp);
    if (!sent && mounted) setState(() => _sending = null);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          persist: false,
          content: Text(
            !sent
                ? 'Jawabanmu belum terkirim. Periksa koneksi, lalu coba lagi.'
                : rsvp == Rsvp.tidak
                ? 'Kamu tidak ikut ${e.title}.'
                : full
                ? 'Kamu masuk daftar tunggu ${e.title}.'
                : 'Kamu ikut ${e.title}.',
          ),
          action: sent
              ? SnackBarAction(
                  label: 'Ubah',
                  onPressed: () => router.push(notice.route),
                )
              : null,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.notice.event!;
    final (when: day, :ask) = inviteTitle(e, widget.now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ybStacked(context)
              ? '$day $ask'.replaceAll('\u00A0', ' ')
              : '$day\n$ask',
          style: YbText.display(size: 22),
        ),
        const SizedBox(height: 12),
        if (e.goingCount > 0) ...[_Goers(event: e), const SizedBox(height: 14)],
        SessionAnswerButtons(
          event: e,
          memberId: '',
          mine: null,
          onNight: false,
          sending: _sending != null,
          onJoin: _join,
          onDecline: () => _answer(Rsvp.tidak),
          onCancel: () {},
        ),
      ],
    );
  }
}

/// Wajah yang ikut, jumlahnya, dan sisa tempat. Ditekan untuk melihat
/// daftarnya.
class _Goers extends ConsumerWidget {
  const _Goers({required this.event});

  final SessionEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final going = event.goingCount;
    final goers =
        ref
            .watch(sessionGoersProvider((eventId: event.id, going: going)))
            .value ??
        const <PublicMember>[];
    final seats = seatsLeft(event);
    void open() => showGoersSheet(context, event: event, mine: null);
    return Semantics(
      button: true,
      hint: 'Lihat siapa yang ikut',
      child: Material(
        color: YbColors.bg,
        borderRadius: BorderRadius.circular(YbRadius.button),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: goers.isEmpty
                        ? Icon(Icons.group_outlined, color: YbColors.primary)
                        : FittedBox(
                            fit: BoxFit.scaleDown,
                            child: YbFaces(
                              initials: [
                                for (final g in goers) initialsOf(g.name),
                              ],
                              photos: [for (final g in goers) g.avatarUrl],
                              total: going,
                              size: 36,
                              ring: YbColors.bg,
                            ),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: ybCompact(context) ? 3 : 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '$going orang ikut',
                        textAlign: TextAlign.end,
                        style: YbText.body(size: 13, weight: FontWeight.w600),
                      ),
                      if (seats != null)
                        Text(
                          seats,
                          textAlign: TextAlign.end,
                          style: YbText.body(size: 13, color: YbColors.muted),
                        ),
                    ],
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
