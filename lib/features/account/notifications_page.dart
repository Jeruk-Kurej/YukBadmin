import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/widgets/fit_text.dart' show YbFitText, ybCompact, ybStacked;
import '../../core/widgets/yb_brand.dart';
import '../../core/widgets/yb_widgets.dart';
import '../club/pages/membership_empty.dart';
import '../club/state/club_providers.dart';
import '../manage/data/ask_server.dart' show RequestFailure;
import '../manage/data/manage_models.dart';
import '../manage/state/manage_providers.dart' show manageProvider, nowProvider;
import '../manage/state/manager_invites.dart' show managerNewsProvider;
import '../pb/data/pb_models.dart' show Pb;
import '../pb/pages/pb_avatar.dart';
import '../pb/state/providers.dart';
import 'data/activity_feed.dart';
import 'state/notices.dart';

/// Notifikasi pemain, dari yang paling baru, seperti pesan dari tiap PB: foto
/// PB di kiri, namanya sebagai kepala, lalu isinya. Kabar berurutan dari PB
/// yang sama jadi satu kartu; tiga kabar atau lebih dilipat.
///
/// Notifikasi baru juga muncul di HP; mengetuknya membuka halaman ini.
class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(playerNoticesProvider);
    final now = ref.watch(nowProvider)();
    final pbs = {
      for (final pb in ref.watch(pbListProvider).value ?? const <Pb>[])
        pb.id: pb,
    };
    final (:recent, :older) = noticeCards(notices, now);

    // Kartu ke-n dari satu PB tetap kartu yang sama walau isinya berkurang,
    // jadi yang sedang dibuka tidak tertutup sendiri setelah dijawab.
    final seen = <String, int>{};
    Widget card(NoticeCard c) {
      final nth = seen.update(c.pbId, (n) => n + 1, ifAbsent: () => 0);
      return Padding(
        key: ValueKey('${c.pbId}#$nth'),
        padding: const EdgeInsets.only(bottom: 24),
        child: _NoticeCardView(card: c, pb: pbs[c.pbId], now: now),
      );
    }

    return Scaffold(
      body: YbCollapsingTitle(
        title: 'Notifikasi',
        back: true,
        child: ListView(
          padding: EdgeInsets.only(bottom: ybScrollBottom(context, 0)),
          children: [
            const YbNightHeader(title: 'Notifikasi'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (notices.isEmpty)
                    const MembershipEmpty(
                      child: YbEmptyState(
                        icon: Icons.notifications_none_rounded,
                        title: 'Belum ada notifikasi',
                        message: 'Undangan sesi dan kabar iuran dari PB-mu muncul di sini.',
                      ),
                    ),
                  for (final c in recent) card(c),
                  if (recent.isNotEmpty && older.isNotEmpty)
                    const _OlderLine(key: ValueKey('garis-lama')),
                  for (final c in older) card(c),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Batas antara kabar minggu ini dan yang lebih lama.
class _OlderLine extends StatelessWidget {
  const _OlderLine({super.key});

  @override
  Widget build(BuildContext context) {
    final line = Expanded(
      child: Divider(color: YbColors.line, height: 1.5, thickness: 1.5),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        children: [
          line,
          Flexible(
            flex: 0,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Lebih dari seminggu lalu',
                style: YbText.body(
                  size: 13,
                  weight: FontWeight.w600,
                  color: YbColors.muted,
                ),
              ),
            ),
          ),
          line,
        ],
      ),
    );
  }
}

/// Dasar gelembung kabar di mode terang dan gelap.
Color get _night => YbColors.isDark ? YbBrand.nightRaised : YbColors.night;
Color get _soft => YbColors.onNight.withValues(alpha: 0.78);
Color get _line => YbColors.onNight.withValues(alpha: 0.24);

/// Satu kartu: siapa pengirimnya, lalu gelembung berisi kabarnya.
class _NoticeCardView extends StatefulWidget {
  const _NoticeCardView({
    required this.card,
    required this.pb,
    required this.now,
  });

  final NoticeCard card;
  final Pb? pb;
  final DateTime now;

  @override
  State<_NoticeCardView> createState() => _NoticeCardViewState();
}

class _NoticeCardViewState extends State<_NoticeCardView> {
  /// Tiga kabar atau lebih: false hanya menampilkan yang terbaru.
  bool _open = false;

  void _toggle() {
    setState(() => _open = !_open);
    if (_open) return;
    // Kartu panjang yang ditutup dari ujung bawahnya: kepalanya digulir
    // kembali ke layar kalau sudah lewat.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = context.findRenderObject()! as RenderBox;
      final top = box.localToGlobal(Offset.zero).dy;
      final bar = MediaQuery.paddingOf(context).top + kToolbarHeight + 12;
      if (top >= bar) return;
      final position = Scrollable.of(context).position;
      final target = (position.pixels + top - bar).clamp(
        position.minScrollExtent,
        position.pixels,
      );
      if (MediaQuery.disableAnimationsOf(context)) {
        position.jumpTo(target);
      } else {
        position.animateTo(
          target,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final now = widget.now;
    final name = widget.pb?.name ?? card.latest.pbName ?? 'PB';
    final age = noticeAge(card.latest, now);
    final shown = card.folds && !_open ? [card.latest] : card.notices;
    final hidden = card.notices.length - 1;
    final title = YbFitText(
      name,
      style: YbText.display(size: 19),
      minSize: 16,
      maxLines: 3,
    );
    final when = age == null
        ? null
        : Text(age, style: YbText.body(size: 13, color: YbColors.muted));
    // PB yang belum membalas dan PB yang diurus belum tentu ada di PB-ku, jadi
    // yang dibuka profilnya.
    void open() => context.push(
      const {
            NoticeKind.followUp,
            NoticeKind.newOwner,
            NoticeKind.managerInvite,
            NoticeKind.managerAnswer,
            NoticeKind.pbSuspended,
          }.contains(card.latest.kind)
          ? '/pb/${card.pbId}'
          : '/pb-ku/${card.pbId}',
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: GestureDetector(
            onTap: open,
            child: PbAvatar(name: name, pb: widget.pb),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GestureDetector(
                onTap: open,
                behavior: HitTestBehavior.opaque,
                child: Semantics(
                  header: true,
                  // Di layar sempit waktunya di bawah, supaya nama PB utuh.
                  child: ybCompact(context)
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [title, ?when],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Flexible(child: title),
                            if (when != null) ...[
                              const SizedBox(width: 8),
                              when,
                            ],
                          ],
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Material(
                color: _night,
                clipBehavior: Clip.antiAlias,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(4),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(18),
                  ),
                ),
                child: AnimatedSize(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 13, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (i, n) in shown.indexed) ...[
                              if (i > 0)
                                _Between(
                                  age: noticeAge(n, now),
                                  previous: noticeAge(shown[i - 1], now),
                                ),
                              _NoticeRow(
                                // Tanpa sesi, misalnya jawaban dua orang atas
                                // ajakan jadi pengurus.
                                key: ValueKey((
                                  n.kind,
                                  n.event?.id ?? (n.title, n.time),
                                )),
                                notice: n,
                                now: now,
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (card.folds)
                        _Fold(
                          open: _open,
                          label: _open ? 'Tutup' : 'Lihat $hidden kabar lagi',
                          contents: _open
                              ? null
                              : noticeContents(card.notices.skip(1)),
                          onTap: _toggle,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Garis di antara dua kabar. Waktunya hanya ditulis kalau berbeda dari kabar
/// di atasnya.
class _Between extends StatelessWidget {
  const _Between({required this.age, required this.previous});

  final String? age;
  final String? previous;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          Expanded(child: Container(height: 1.5, color: _line)),
          if (age case final age? when age != previous) ...[
            const SizedBox(width: 10),
            // Huruf HP yang sangat besar: turun baris, tidak meluber.
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.8),
              child: Text(age, style: YbText.body(size: 13, color: _soft)),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Baris paling bawah kartu yang dilipat. Isinya disebut supaya tagihan tidak
/// tersembunyi.
class _Fold extends StatelessWidget {
  const _Fold({
    required this.open,
    required this.label,
    required this.contents,
    required this.onTap,
  });

  final bool open;
  final String label;
  final String? contents;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: open,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: _line, width: 1.5)),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: YbText.body(
                            size: 15,
                            weight: FontWeight.w700,
                            color: YbColors.onNight,
                          ),
                        ),
                        if (contents case final contents?)
                          Text(
                            contents,
                            style: YbText.body(size: 13, color: _soft),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    open
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: YbColors.onNight,
                    size: 24,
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

/// Satu kabar: kalimatnya, lalu yang bisa dilakukan.
class _NoticeRow extends StatelessWidget {
  const _NoticeRow({super.key, required this.notice, required this.now});

  final PlayerNotice notice;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final n = notice;
    void open() => context.push(n.route);
    return switch (n.kind) {
      NoticeKind.session => _Rows(
        gap: 12,
        children: [
          _Sentence(n, now),
          _Answer(notice: n),
        ],
      ),
      NoticeKind.unpaid || NoticeKind.reminder || NoticeKind.short => _Rows(
        gap: 10,
        children: [
          _Sentence(n, now),
          // HP kecil atau huruf besar: tombolnya turun ke bawah nominal.
          OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            spacing: 10,
            overflowSpacing: 10,
            children: [
              Text(
                formatRupiah(n.amount),
                softWrap: false,
                style: YbText.score(size: 30, color: YbColors.onNight),
              ),
              _LimeButton(
                label: n.kind == NoticeKind.short ? 'Bayar sisanya' : 'Bayar',
                onPressed: open,
              ),
            ],
          ),
        ],
      ),
      NoticeKind.rejected => _Rows(
        gap: 12,
        children: [
          _Sentence(n, now),
          _LimeButton(label: 'Kirim bukti baru', onPressed: open),
        ],
      ),
      NoticeKind.followUp => _Rows(
        gap: 12,
        children: [
          _Sentence(n, now),
          _LineButton(label: 'Lihat PB tersimpan', onPressed: open),
        ],
      ),
      NoticeKind.newOwner => _Rows(
        gap: 12,
        children: [
          _Sentence(n, now),
          _OpenOwnPb(
            n,
            button: (open) => _LimeButton(label: n.action!, onPressed: open),
          ),
        ],
      ),
      NoticeKind.managerInvite => _Rows(
        gap: 12,
        children: [
          _Sentence(n, now),
          _InviteAnswer(notice: n),
        ],
      ),
      NoticeKind.managerAnswer when !n.answer!.accepted => _Rows(
        gap: 12,
        children: [
          _Sentence(n, now),
          _OpenOwnPb(
            n,
            button: (open) =>
                _LineButton(label: 'Ajak member lain', onPressed: open),
          ),
        ],
      ),
      NoticeKind.reschedule || NoticeKind.pbClosing => _Rows(
        gap: 12,
        children: [
          _Sentence(n, now),
          _LineButton(label: 'Lihat jadwal', onPressed: open),
        ],
      ),
      NoticeKind.pbSuspended => _Rows(
        gap: 12,
        children: [
          _Sentence(n, now),
          _OpenOwnPb(
            n,
            button: (open) => _LimeButton(label: n.action!, onPressed: open),
          ),
        ],
      ),
      NoticeKind.paid || NoticeKind.managerAnswer => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle_rounded, size: 20, color: YbColors.accent),
          const SizedBox(width: 8),
          Expanded(child: _Sentence(n, now)),
        ],
      ),
    };
  }
}

class _Rows extends StatelessWidget {
  const _Rows({required this.gap, required this.children});

  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: gap,
    children: children,
  );
}

class _Sentence extends StatelessWidget {
  const _Sentence(this.notice, this.now);

  final PlayerNotice notice;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final (:text, :overdue) = noticeSentence(notice, now);
    return Text.rich(
      TextSpan(
        style: YbText.body(size: 15, color: YbColors.onNight),
        children: [
          // Tanggalnya utuh sebaris. Di huruf yang sangat besar tidak muat,
          // jadi boleh turun baris.
          TextSpan(
            text: ybStacked(context) ? text.replaceAll('\u00A0', ' ') : text,
          ),
          if (overdue != null) ...[
            const TextSpan(text: ' '),
            TextSpan(
              text: '$overdue.',
              style: YbText.body(
                size: 15,
                weight: FontWeight.w700,
                color: YbColors.accent,
              ),
            ),
          ],
        ],
      ),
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

/// Menjawab ajakan jadi pengurus. Tombolnya sama dengan jawaban ajakan main.
class _InviteAnswer extends ConsumerStatefulWidget {
  const _InviteAnswer({required this.notice});

  final PlayerNotice notice;

  @override
  ConsumerState<_InviteAnswer> createState() => _InviteAnswerState();
}

class _InviteAnswerState extends ConsumerState<_InviteAnswer> {
  /// Jawaban yang sedang dikirim.
  bool? _sending;

  Future<void> _answer(bool accept) async {
    // Setelah terjawab kabar ini hilang, jadi semuanya diambil sebelum
    // menunggu.
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final manage = ref.read(manageProvider.notifier);
    final (:pbId, :pbName, from: _, at: _) = widget.notice.invite!;
    HapticFeedback.lightImpact();
    setState(() => _sending = accept);
    var text = accept
        ? 'Kamu sekarang pengurus $pbName.'
        : 'Kamu menolak ajakan $pbName.';
    String? opened;
    try {
      opened = await ref
          .read(managerNewsProvider.notifier)
          .answer(pbId, accept: accept);
    } on RequestFailure catch (error) {
      text = error.message;
    }
    if (mounted) setState(() => _sending = null);

    void say(String text, {SnackBarAction? action}) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(text), action: action, persist: false),
      );
    say(
      text,
      action: opened == null
          ? null
          : SnackBarAction(
              label: 'Buka',
              onPressed: () async {
                final error = await manage.switchPb(opened!);
                error == null ? router.go('/kelola/beranda') : say(error);
              },
            ),
    );
  }

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      for (final (accept, label) in [(true, 'Terima'), (false, 'Tolak')])
        Expanded(
          child: _LineButton(
            label: label,
            chosen: _sending == accept,
            onPressed: _sending == null ? () => _answer(accept) : null,
          ),
        ),
    ],
  );
}

class _LimeButton extends StatelessWidget {
  const _LimeButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: YbColors.accent,
      foregroundColor: YbColors.onAccent,
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 22),
    ),
    onPressed: onPressed,
    child: Text(label),
  );
}

/// Tombol bergaris di atas gelembung gelap. [chosen]: baru saja ditekan.
class _LineButton extends StatelessWidget {
  const _LineButton({
    required this.label,
    required this.onPressed,
    this.chosen = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final ink = chosen ? YbColors.onAccent : YbColors.onNight;
    final fill = chosen ? YbColors.accent : Colors.transparent;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        backgroundColor: fill,
        disabledBackgroundColor: fill,
        foregroundColor: ink,
        disabledForegroundColor: chosen ? ink : ink.withValues(alpha: 0.6),
        side: BorderSide(
          color: chosen
              ? YbColors.accent
              : YbColors.onNight.withValues(alpha: 0.6),
          width: 1.5,
        ),
      ),
      onPressed: onPressed,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(label, softWrap: false),
      ),
    );
  }
}

/// Dua tombol jawaban. Keduanya sama polosnya sampai salah satu ditekan,
/// supaya tidak terlihat seolah sudah dijawab.
class _Answer extends ConsumerStatefulWidget {
  const _Answer({required this.notice});

  final PlayerNotice notice;

  @override
  ConsumerState<_Answer> createState() => _AnswerState();
}

class _AnswerState extends ConsumerState<_Answer> {
  /// Jawaban yang sedang dikirim.
  Rsvp? _sending;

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
    final full = widget.notice.event!.isFull;
    final buttons = [
      for (final (rsvp, label) in [
        (Rsvp.ikut, full ? 'Daftar tunggu' : 'Ikut'),
        (Rsvp.tidak, 'Tidak bisa'),
      ])
        _LineButton(
          label: label,
          chosen: _sending == rsvp,
          onPressed: _sending == null ? () => _answer(rsvp) : null,
        ),
    ];
    // HP kecil dengan huruf besar: ditumpuk, supaya tulisan salah satu tombol
    // tidak mengecil sendiri.
    if (full &&
        MediaQuery.textScalerOf(context).scale(1) *
                (390 / MediaQuery.sizeOf(context).width) >
            1.25) {
      return _Rows(gap: 8, children: buttons);
    }
    return Row(
      spacing: 8,
      children: [for (final b in buttons) Expanded(child: b)],
    );
  }
}
