import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/fit_text.dart' show ybCompact;
import '../../../core/widgets/money.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../account/data/activity_feed.dart' show ageText;
import '../data/manage_models.dart';
import '../data/manager_notices.dart';
import '../state/manage_providers.dart';
import '../state/manager_notices.dart';
import 'dues_page.dart' show showProofReviewSheet;
import 'join_requests_section.dart'
    show confirmDeclineJoin, showAcceptJoinSheet;

/// Notifikasi pengurus: siapa yang minta gabung, mengirim bukti transfer, atau
/// batal setelah bayar. Yang menunggu jawaban bertepi gelap.
class ManagerNoticesPage extends ConsumerWidget {
  const ManagerNoticesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(managerNoticesProvider);
    if (notices.isEmpty) return const _Empty();
    final now = ref.watch(nowProvider)();
    // Tombol limau cukup satu: di permintaan gabung teratas.
    final first = notices
        .where((n) => n.kind == ManagerNoticeKind.join)
        .firstOrNull;
    return Scaffold(
      body: YbCollapsingTitle(
        title: 'Notifikasi',
        back: true,
        child: ListView(
          padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
          children: [
            const YbNightHeader(title: 'Notifikasi'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final n in notices)
                    Padding(
                      key: ValueKey((
                        n.kind,
                        n.request?.id ?? n.event?.id ?? n.title,
                        n.memberId,
                      )),
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _NoticeCard(n, now, main: n == first),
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
class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        YbNightHeader(title: 'Notifikasi'),
        Expanded(
          child: YbCourtEmpty(
            title: 'Belum ada notifikasi',
            art: _BellArt(),
            children: [
              SizedBox(height: 6),
              YbFlatList(
                children: [
                  YbListRow(
                    flat: true,
                    icon: Icons.group_outlined,
                    title: 'Minta gabung',
                    subtitle: 'Terima atau tolak',
                  ),
                  YbListRow(
                    flat: true,
                    icon: Icons.receipt_long_outlined,
                    title: 'Bukti transfer',
                    subtitle: 'Cek, lalu tandai lunas',
                  ),
                  YbListRow(
                    flat: true,
                    icon: Icons.undo_rounded,
                    title: 'Pembatalan',
                    subtitle: 'Member yang batal ikut',
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Lonceng limau besar di tengah lapangan.
class _BellArt extends StatelessWidget {
  const _BellArt();

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
    child: CustomPaint(size: Size(224, 182), painter: _BellPainter()),
  );
}

class _BellPainter extends CustomPainter {
  const _BellPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 160);
    final lime = Paint()..color = YbPalette.light.accent;
    canvas
      ..drawPath(
        Path()
          ..moveTo(80, 18)
          ..cubicTo(53, 18, 38, 38, 38, 64)
          ..lineTo(38, 88)
          ..lineTo(26, 108)
          ..lineTo(134, 108)
          ..lineTo(122, 88)
          ..lineTo(122, 64)
          ..cubicTo(122, 38, 107, 18, 80, 18)
          ..close(),
        lime,
      )
      ..drawPath(
        Path()
          ..moveTo(80, 18)
          ..cubicTo(53, 18, 38, 38, 38, 64)
          ..lineTo(38, 88)
          ..lineTo(26, 108)
          ..lineTo(54, 108)
          ..lineTo(54, 60)
          ..cubicTo(54, 38, 63, 24, 80, 18)
          ..close(),
        Paint()..color = Colors.white.withValues(alpha: 0.35),
      )
      ..drawCircle(const Offset(80, 13), 8, lime)
      ..drawArc(
        Rect.fromCircle(center: const Offset(80, 114), radius: 16),
        0,
        3.14159,
        true,
        Paint()..color = Colors.white,
      );
  }

  @override
  bool shouldRepaint(_BellPainter old) => false;
}

class _NoticeCard extends ConsumerWidget {
  const _NoticeCard(this.notice, this.now, {required this.main});

  final ManagerNotice notice;
  final DateTime now;

  /// Tombolnya yang limau di layar ini.
  final bool main;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = notice;
    final member = n.memberId == null
        ? null
        : ref.watch(manageProvider).memberById(n.memberId!);
    void open() => context.push(n.route);
    // Tab Member ada di balik halaman ini, jadi dibuka, bukan ditumpuk.
    void openTab() => context.go(n.route);

    final (String label, Widget body) = switch (n.kind) {
      ManagerNoticeKind.join => ('Minta gabung', _join(context, ref, openTab)),
      ManagerNoticeKind.proof => (
        'Bukti transfer',
        _money(
          context,
          'Dari ${n.title}, ${sessionShort(n.event!)}',
          member != null ? 'Cek bukti' : 'Cek ${n.names.length} bukti',
          member == null
              ? open
              : () => showProofReviewSheet(
                  context,
                  event: n.event!,
                  member: member,
                ),
        ),
      ),
      ManagerNoticeKind.refund || ManagerNoticeKind.refundRequest => (
        '${n.title.split(' ').first} batal ikut',
        _money(context, _refundText(n), 'Urus', open),
      ),
      ManagerNoticeKind.unpaid => (
        'Iuran belum masuk',
        _money(
          context,
          '${n.title}, ${sessionShort(n.event!)}',
          'Ingatkan',
          open,
        ),
      ),
      ManagerNoticeKind.plusEnding => (
        n.title,
        _text(n.message, 'Perpanjang', open),
      ),
      ManagerNoticeKind.news => (
        n.title,
        _text(
          n.message,
          n.news!.action ?? 'Lihat pengurus',
          open,
          calm: !n.news!.needsAction,
        ),
      ),
    };
    final name = Text(label, style: YbText.body(weight: FontWeight.w600));
    final age = n.at == null
        ? null
        : Text(
            ageText(n.at!, now),
            style: YbText.body(size: 13, color: YbColors.muted),
          );
    return YbCard(
      highlight: n.kind == ManagerNoticeKind.join,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            // Di layar sempit waktunya di bawah, supaya judulnya utuh.
            child: ybCompact(context)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [name, ?age],
                  )
                : Row(
                    children: [
                      Expanded(child: name),
                      if (age != null) ...[const SizedBox(width: 12), age],
                    ],
                  ),
          ),
          const SizedBox(height: 6),
          body,
        ],
      ),
    );
  }

  Widget _join(BuildContext context, WidgetRef ref, VoidCallback openTab) {
    final request = notice.request;
    final style = main ? null : YbButtons.blue;
    final who = Text(
      '${notice.title} mau masuk PB-mu',
      style: YbText.display(size: 21),
    );
    if (request == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          who,
          const SizedBox(height: 12),
          FilledButton(
            style: style,
            onPressed: openTab,
            child: Text('Lihat ${notice.names.length} permintaan'),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        who,
        const SizedBox(height: 2),
        Text(
          '${request.level == null ? '' : 'Level ${request.level!.label}, '}'
          '${displayWhatsapp(request.whatsapp).replaceAll(' ', '\u00A0')}',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
        const SizedBox(height: 12),
        YbButtonRow([
          FilledButton(
            style: style,
            onPressed: () => showAcceptJoinSheet(context, request),
            child: const Text('Terima'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: YbColors.quiet,
              foregroundColor: YbColors.ink,
            ),
            onPressed: () => confirmDeclineJoin(context, ref, request),
            child: const Text('Tolak'),
          ),
        ]),
      ],
    );
  }

  String _refundText(ManagerNotice n) {
    final e = n.event!;
    final when = 'Sesi ${formatFullDate(e.start)}, ${e.startTime}.';
    if (n.kind == ManagerNoticeKind.refund) {
      return '$when Uangnya perlu dikembalikan.';
    }
    final reason = e.dues[n.memberId]?.refund?.reason?.trim() ?? '';
    return '$when Minta uangnya kembali.'
        '${reason.isEmpty ? '' : ' Alasannya: $reason.'}';
  }

  /// Nominal besar, keterangannya, dan satu tombol biru.
  Widget _money(
    BuildContext context,
    String text,
    String action,
    VoidCallback onPressed,
  ) {
    final note = Text(
      text,
      style: YbText.body(size: 13, color: YbColors.muted),
    );
    final button = FilledButton(
      style: YbButtons.blue.merge(YbButtons.small),
      onPressed: onPressed,
      child: Text(action),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        YbBigMoney(notice.amount, size: 36),
        const SizedBox(height: 4),
        if (ybCompact(context)) ...[
          note,
          const SizedBox(height: 10),
          button,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: note),
              const SizedBox(width: 12),
              button,
            ],
          ),
      ],
    );
  }

  Widget _text(
    String text,
    String action,
    VoidCallback onPressed, {
    bool calm = false,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(text, style: YbText.body(color: YbColors.muted)),
      const SizedBox(height: 12),
      FilledButton(
        style:
            (calm
                    ? FilledButton.styleFrom(
                        backgroundColor: YbColors.quiet,
                        foregroundColor: YbColors.ink,
                      )
                    : YbButtons.blue)
                .merge(YbButtons.small),
        onPressed: onPressed,
        child: Text(action),
      ),
    ],
  );
}
