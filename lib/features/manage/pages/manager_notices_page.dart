import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show ybStacked;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../account/data/activity_feed.dart' show ageText;
import '../../account/manager_invite_card.dart' show NightLineButton;
import '../../account/notice_frame.dart';
import '../../pb/pages/pb_avatar.dart';
import '../data/manage_models.dart';
import '../data/manager_notices.dart';
import '../state/manage_providers.dart';
import '../state/manager_notices.dart';
import 'dues_page.dart' show showProofReviewSheet;
import 'join_requests_section.dart'
    show confirmDeclineJoin, showAcceptJoinSheet;

/// Notifikasi pengurus: siapa yang minta gabung, mengirim bukti transfer, atau
/// batal setelah bayar. Bentuknya sama dengan Notifikasi pemain, tapi kepala
/// kartunya orangnya karena semuanya dari satu PB.
class ManagerNoticesPage extends ConsumerWidget {
  const ManagerNoticesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(managerNoticesProvider);
    final now = ref.watch(nowProvider)();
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
                    const YbEmptyState(
                      icon: Icons.notifications_none_rounded,
                      title: 'Belum ada notifikasi',
                      message: 'Permintaan gabung, bukti transfer, dan pembatalan muncul di sini.',
                    ),
                  for (final n in notices)
                    Padding(
                      key: ValueKey((
                        n.kind,
                        n.request?.id ?? n.event?.id ?? n.title,
                        n.memberId,
                      )),
                      padding: const EdgeInsets.only(bottom: 24),
                      child: _NoticeCard(n, now),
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

class _NoticeCard extends ConsumerWidget {
  const _NoticeCard(this.notice, this.now);

  final ManagerNotice notice;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = notice;
    final state = ref.watch(manageProvider);
    final member = n.memberId == null ? null : state.memberById(n.memberId!);
    void open() => context.push(n.route);
    // Tab Member ada di balik halaman ini, jadi dibuka, bukan ditumpuk.
    void openTab() => context.go(n.route);

    final sentence = Text(
      ybStacked(context) ? n.message.replaceAll('\u00A0', ' ') : n.message,
      style: YbText.body(size: 15, color: YbColors.onNight),
    );
    return NoticeFrame(
      avatar: switch (n.kind) {
        ManagerNoticeKind.news => PbAvatar(name: state.pb!.name, pb: state.pb),
        ManagerNoticeKind.unpaid => const _IconMark(Icons.payments_outlined),
        ManagerNoticeKind.plusEnding => const _IconMark(
          Icons.workspace_premium_outlined,
        ),
        _ => YbAvatar(initialsOf(n.names.first), photoPath: member?.photoPath),
      },
      title: n.title,
      age: n.at == null ? null : ageText(n.at!, now),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 16),
        child: NoticeRows(
          children: [
            sentence,
            switch (n.kind) {
              ManagerNoticeKind.join when n.request != null => Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: NoticeButton(
                      label: 'Terima',
                      onPressed: () => showAcceptJoinSheet(context, n.request!),
                    ),
                  ),
                  Expanded(
                    child: NightLineButton(
                      label: 'Tolak',
                      onPressed: () =>
                          confirmDeclineJoin(context, ref, n.request!),
                    ),
                  ),
                ],
              ),
              ManagerNoticeKind.join => NoticeButton(
                label: 'Lihat ${n.names.length} permintaan',
                onPressed: openTab,
              ),
              ManagerNoticeKind.proof => NoticeAmount(
                amount: formatRupiah(n.amount),
                button: NoticeButton(
                  label: member != null
                      ? 'Cek bukti'
                      : 'Cek ${n.names.length} bukti',
                  onPressed: member == null
                      ? open
                      : () => showProofReviewSheet(
                          context,
                          event: n.event!,
                          member: member,
                        ),
                ),
              ),
              ManagerNoticeKind.refund ||
              ManagerNoticeKind.refundRequest => NoticeAmount(
                amount: formatRupiah(n.amount),
                button: NoticeButton(label: 'Urus', onPressed: open),
              ),
              ManagerNoticeKind.unpaid => NoticeAmount(
                amount: formatRupiah(n.amount),
                button: NoticeButton(label: 'Ingatkan', onPressed: open),
              ),
              ManagerNoticeKind.plusEnding => NoticeButton(
                label: 'Perpanjang',
                onPressed: open,
              ),
              ManagerNoticeKind.news => NightLineButton(
                label: n.news!.action ?? 'Lihat pengurus',
                onPressed: open,
              ),
            },
          ],
        ),
      ),
    );
  }
}

/// Pengganti foto untuk kabar yang bukan dari satu orang.
class _IconMark extends StatelessWidget {
  const _IconMark(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: YbColors.primarySoft,
      shape: BoxShape.circle,
    ),
    child: Icon(icon, size: 22, color: YbColors.primaryDark),
  );
}
