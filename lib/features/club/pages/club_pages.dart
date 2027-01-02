import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/load_state.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/covers.dart' show PbCover;
import '../../../core/widgets/fit_text.dart' show YbFitText, ybWithText;
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/yb_brand.dart'
    show YbCollapsingTitle, YbNightHeader, YbNightTextButton;
import '../../../core/widgets/yb_widgets.dart';
import '../../location/state/location_providers.dart'
    show playerLocationProvider;
import '../../manage/data/manage_models.dart';
import '../../manage/state/manage_providers.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/pages/pb_card.dart' show pbCoverShade, pbVenue;
import '../../pb/state/providers.dart';
import '../data/club_models.dart';
import '../state/club_providers.dart';
import 'club_view.dart';
import 'membership_empty.dart';
import 'session_goers.dart' show SessionFaces;
import '../../moderation/pages/moderation_widgets.dart' show ClosingCard;
import '../../moderation/pages/pb_actions.dart';

/// Satu hal yang perlu diketahui member di PB-ku. `late`: iurannya sudah lewat
/// batas bayar, jadi keterangannya ditegaskan.
typedef ClubAction = ({String label, String note, IconData icon, bool late});

/// Yang perlu dikerjakan member di satu PB, uang dulu. Kosong kalau tidak ada:
/// tidak perlu berkata "beres" untuk sesuatu yang memang kosong.
List<ClubAction> clubActions(Membership m, DateTime now) {
  final unanswered = m.unansweredCount(now);
  final dues = memberDues(m.events, m.memberId);
  final owed = dues.unpaid.fold(0, (sum, d) => sum + d.$2.remaining);
  final deadlines = m.deadlines();
  final late = longestLate(deadlines, now);
  final waiting = proofGroups([
    for (final d in dues.open)
      if (d.$2.awaitingCheck) d,
  ]).length;
  return [
    if (owed > 0)
      (
        label: '${formatRupiah(owed)} belum dibayar',
        note: late != null
            ? lateTitle(late, several: dues.unpaid.length > 1)
            : 'Batas ${deadlines.reduce((a, b) => b.lateFrom.isBefore(a.lateFrom) ? b : a).label}',
        icon: Icons.payments_outlined,
        late: late != null,
      ),
    if (waiting > 0)
      (
        label: '$waiting bukti menunggu dicek',
        note: 'Kamu dikabari setelah dicek pengurus',
        icon: Icons.schedule_rounded,
        late: false,
      ),
    if (unanswered > 0)
      (
        label: '$unanswered sesi belum dijawab',
        note: 'Bilang ikut atau tidak bisa',
        icon: Icons.fact_check_outlined,
        late: false,
      ),
  ];
}

/// PB-ku: PB tempat pengguna tercatat sebagai member. Kalau hanya satu,
/// langsung halaman PB itu.
class ClubListPage extends ConsumerStatefulWidget {
  const ClubListPage({super.key});

  @override
  ConsumerState<ClubListPage> createState() => _ClubListPageState();
}

class _ClubListPageState extends ConsumerState<ClubListPage> {
  @override
  void initState() {
    super.initState();
    // Ambil ulang dari server tiap dibuka, supaya PB yang baru dibuat atau
    // baru menerima kita langsung muncul. Di mode lokal tidak berbuat apa-apa.
    Future.microtask(() => ref.read(membershipProvider.notifier).reload());
  }

  @override
  Widget build(BuildContext context) {
    final memberships = ref.watch(membershipProvider);
    final pbs = ref.watch(pbListProvider).orFailed;
    final now = ref.watch(nowProvider)();
    const header = YbNightHeader(
      title: 'PB-ku',
      bottom: Center(child: Text('PB yang kamu ikuti atau urus.')),
    );
    Widget page(Widget body) => Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          Expanded(child: body),
        ],
      ),
    );

    return pbs.when(
      loading: () => page(
        const Padding(
          padding: EdgeInsets.all(20),
          child: YbListSkeleton(itemHeight: 130),
        ),
      ),
      error: (_, _) => page(YbOffline(onRetry: () => reloadPbs(ref))),
      data: (list) {
        final rows = [
          for (final m in memberships)
            if (list.where((pb) => pb.id == m.pbId).firstOrNull case final pb?)
              (m, pb),
        ];
        if (rows.isEmpty) {
          return page(
            MembershipEmpty(
              child: YbCourtEmpty(
                title: 'Belum jadi member PB mana pun',
                message: 'PB-mu muncul di sini setelah pengurusnya menerimamu.',
                actionLabel: 'Cari PB',
                actionIcon: Icons.search_rounded,
                onAction: () => context.go('/cari'),
              ),
            ),
          );
        }
        if (rows case [(_, final only)]) return ClubDetailPage(pbId: only.id);
        // Yang mainnya paling dekat di atas; tanpa jadwal di bawah.
        DateTime? next((Membership, Pb) r) =>
            r.$1.upcoming(now).firstOrNull?.start;
        rows.sort(
          (a, b) => switch ((next(a), next(b))) {
            (final x?, final y?) => x.compareTo(y),
            (null, null) => 0,
            (null, _) => 1,
            (_, null) => -1,
          },
        );
        return Scaffold(
          body: YbCollapsingTitle(
            title: 'PB-ku',
            back: true,
            child: ListView(
              padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
              children: [
                header,
                for (final (membership, pb) in rows)
                  _ClubPanel(membership: membership, pb: pb, now: now),
                const SizedBox(height: 8),
                Center(
                  child: TextButton(
                    onPressed: () => context.go('/cari'),
                    child: const Text('Cari PB lain'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Satu PB di PB-ku: fotonya selebar layar, lalu apa yang perlu dikerjakan di
/// sana.
class _ClubPanel extends ConsumerWidget {
  const _ClubPanel({
    required this.membership,
    required this.pb,
    required this.now,
  });

  final Membership membership;
  final Pb pb;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final next = membership.upcoming(now).firstOrNull;
    final white = YbText.body(size: 13, color: Colors.white);
    return YbSharedSource(
      builder: (context, tag) {
        void open() => context.push('/pb-ku/${pb.id}', extra: tag);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              child: GestureDetector(
                onTap: open,
                child: SizedBox(
                  height: 220 + (ybWithText(context, 60) - 60),
                  child: YbShared(
                    tag: tag,
                    picture: PbCover(pb: pb, showLamps: false),
                    shades: [pbCoverShade()],
                    over: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 18,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            membership.type == MemberType.tetap
                                ? 'Member tetap'
                                : 'Member insidental',
                            style: white.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const Spacer(),
                          YbSharedMark(
                            child: YbFitText(
                              pb.name,
                              minSize: 26,
                              maxLines: 2,
                              style: YbText.score(
                                size: 42,
                                color: Colors.white,
                              ).copyWith(height: 0.95),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            pbVenue(pb, ref.watch(playerLocationProvider)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: white,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
              child: YbGroup(
                children: [
                  if (next == null)
                    YbListRow(
                      icon: Icons.calendar_month_outlined,
                      title: 'Jadwal belum keluar',
                      subtitle: 'Muncul setelah pengurus membuatnya',
                      onTap: open,
                    )
                  else
                    YbListRow(
                      icon: Icons.calendar_month_outlined,
                      title: _when(next),
                      subtitle:
                          '${formatLongDate(next.start)} · '
                          '${next.goingCount == 0 ? 'belum ada yang ikut' : '${next.goingCount} orang ikut'}',
                      footer: next.goingCount == 0
                          ? null
                          : Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: SessionFaces(
                                event: next,
                                mine: next.rsvps[membership.memberId],
                                size: 30,
                                onNight: false,
                              ),
                            ),
                      onTap: open,
                    ),
                  for (final action in clubActions(membership, now))
                    YbListRow(
                      icon: action.icon,
                      title: action.label,
                      subtitle: action.late ? null : action.note,
                      footer: action.late
                          ? Text(
                              action.note,
                              style: YbText.body(
                                size: 13,
                                weight: FontWeight.w600,
                                color: YbColors.warning,
                              ),
                            )
                          : null,
                      onTap: open,
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  /// "Main lagi Sabtu, 08.00"
  String _when(SessionEvent e) => e.start.isAfter(now)
      ? 'Main lagi ${dayNames[e.start.weekday]}, ${SessionEvent.hmOf(e.start)}'
      : 'Sedang main sampai ${SessionEvent.hmOf(e.end)}';
}

/// Halaman satu PB untuk member: iuran, jadwal, dan jawaban ikut.
class ClubDetailPage extends ConsumerWidget {
  const ClubDetailPage({super.key, required this.pbId, this.heroTag});

  final String pbId;

  /// Penanda tiket yang dibuka (lihat [YbShared]). Dipakai lagi saat kepala
  /// halaman ini membesar menjadi foto di Profil PB.
  final String? heroTag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final membership = ref
        .watch(membershipProvider)
        .where((m) => m.pbId == pbId)
        .firstOrNull;
    final pb = ref.watch(pbByIdProvider(pbId));
    final now = ref.watch(nowProvider)();
    final notifier = ref.read(membershipProvider.notifier);

    Widget body(String title, List<Widget> children, {Pb? of}) => Scaffold(
      body: YbCollapsingTitle(
        title: title,
        back: true,
        child: ListView(
          padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
          children: [
            if (of == null)
              YbNightHeader(title: title)
            else
              YbSharedSource(
                tag: heroTag,
                builder: (context, tag) => YbNightHeader(
                  tag: tag,
                  title: title,
                  trailing: YbNightTextButton(
                    label: 'Info PB',
                    onPressed: () => context.push('/pb/$pbId', extra: tag),
                  ),
                ),
              ),
            ...children,
          ],
        ),
      ),
    );

    return pb.when(
      loading: () => body('PB-ku', [const Center(child: YbLoading())]),
      error: (_, _) =>
          body('PB-ku', [YbOffline(onRetry: () => reloadPbs(ref))]),
      data: (pb) => pb == null || membership == null
          ? body('PB-ku', [
              MembershipEmpty(
                child: YbEmptyState(
                  icon: Icons.group_off_outlined,
                  title: 'Kamu tidak tercatat di PB ini',
                  message: 'Mungkin pengurus sudah mengeluarkanmu dari daftar member. Hubungi pengurusnya kalau ini keliru.',
                  actionLabel: 'Kembali',
                  onAction: () => context.pop(),
                ),
              ),
            ])
          : body(pb.name, of: pb, [
              if (pb.deleteAt case final at?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: ClosingCard(
                    what: 'PB ini',
                    deleteAt: at,
                    message: 'Catatan iuranmu bisa dilihat sampai saat itu.',
                  ),
                )
              else if (closedPbText(pb) case final text?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                  child: YbStatusText(text, tone: YbTagTone.warning, size: 14),
                ),
              ClubMemberView(
                pb: pb,
                memberId: membership.memberId,
                type: membership.type,
                events: membership.events,
                now: now,
                onRsvp: (eventId, r) {
                  HapticFeedback.lightImpact();
                  return notifier.setRsvp(pbId, eventId, r);
                },
                onProof: (eventIds, path) =>
                    notifier.submitProof(pbId, eventIds, path),
                onRefundRequest: (eventId, reason) =>
                    notifier.requestRefund(pbId, eventId, reason),
                onJoinPaid: (eventId, path) =>
                    notifier.joinPaid(pbId, eventId, path),
                fee: membership.fee,
                system: membership.duesSystem,
                paymentInfo: membership.paymentInfo,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: LeavePbRow(pb: pb, membership: membership),
              ),
            ]),
    );
  }
}
