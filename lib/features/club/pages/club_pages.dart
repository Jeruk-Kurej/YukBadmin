import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/load_state.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/fit_text.dart' show ybCompact;
import '../../../core/widgets/mascot.dart';
import '../../../core/widgets/shared.dart';
import '../../../core/widgets/ticket.dart';
import '../../../core/widgets/yb_brand.dart'
    show YbCollapsingTitle, YbNightHeader, YbNightLayout, YbNightTextButton;
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/data/manage_models.dart'
    show DueStage, lateText, longestLate;
import '../../manage/state/manage_providers.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/state/providers.dart';
import '../data/club_models.dart';
import '../state/club_providers.dart';
import 'bill_slip.dart' show DueStageLook;
import 'club_view.dart';
import 'membership_empty.dart';
import 'session_ticket.dart' show TicketDateStub, TicketEmptyStub;
import '../../moderation/pages/moderation_widgets.dart' show ClosingCard;
import '../../moderation/pages/pb_actions.dart';

/// Satu hal yang perlu diketahui member di kartu PB-ku. `todo`: perlu
/// dikerjakan. `stage`: seberapa lewat batas bayarnya, untuk warna pilnya.
typedef ClubAction = ({String label, IconData icon, bool todo, DueStage stage});

/// Yang perlu dikerjakan member di satu PB, uang dulu. Kosong kalau tidak ada:
/// kartu tidak perlu berkata "beres" untuk sesuatu yang memang kosong.
List<ClubAction> clubActions(Membership m, DateTime now) {
  final unanswered = m.unansweredCount(now);
  final dues = memberDues(m.events, m.memberId);
  final owed = dues.unpaid.fold(0, (sum, d) => sum + d.$2.remaining);
  final late = longestLate(m.deadlines(), now);
  final waiting = dues.open.where((d) => d.$2.awaitingCheck).length;
  return [
    if (owed > 0)
      (
        label: [
          'Bayar ${formatRupiahShort(owed)}',
          if (late != null) lateText(late),
        ].join(', '),
        icon: Icons.payments_outlined,
        todo: true,
        stage: DueStage.of(late),
      ),
    if (unanswered > 0)
      (
        label: 'Jawab $unanswered sesi',
        icon: Icons.how_to_reg_outlined,
        todo: true,
        stage: DueStage.onTime,
      ),
    if (owed == 0 && waiting > 0)
      (
        label: '$waiting bukti menunggu dicek',
        icon: Icons.hourglass_empty_rounded,
        todo: false,
        stage: DueStage.onTime,
      ),
  ];
}

/// P18 PB-ku: daftar PB tempat pengguna tercatat sebagai member.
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
    final pbs = ref.watch(pbListProvider);
    final now = ref.watch(nowProvider)();

    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(
          title: 'PB-ku',
          bottom: Text(
            'PB tempat kamu tercatat sebagai member, termasuk PB yang kamu urus.',
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
            children: [
              ...pbs.orFailed.when(
                loading: () => [const YbListSkeleton(itemHeight: 130)],
                error: (_, _) => [
                  YbEmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: 'PB-ku gagal dimuat',
                    message: 'Periksa koneksimu, lalu coba lagi.',
                    actionLabel: 'Coba lagi',
                    onAction: () => reloadPbs(ref),
                  ),
                ],
                data: (list) {
                  final rows = [
                    for (final m in memberships)
                      if (list.where((pb) => pb.id == m.pbId).firstOrNull
                          case final pb?)
                        (m, pb),
                  ];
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
                  if (rows.isEmpty) {
                    return [
                      MembershipEmpty(
                        child: YbEmptyState(
                          icon: Icons.groups_outlined,
                          title: 'Belum jadi member PB mana pun',
                          message: 'Cari PB yang cocok, lalu hubungi pengurusnya. Setelah kamu ditambahkan sebagai member, PB-nya muncul di sini.',
                          actionLabel: 'Cari PB',
                          onAction: () => context.go('/cari'),
                        ),
                      ),
                    ];
                  }
                  // Tidak ada maskot selama masih ada iuran yang belum dibayar.
                  final waiting = rows.any((r) => r.$1.unpaidDues().isNotEmpty)
                      ? null
                      : rows
                            .where((r) => r.$1.upcoming(now).isEmpty)
                            .firstOrNull;
                  return [
                    for (final row in rows) ...[
                      _ClubCard(
                        membership: row.$1,
                        pb: row.$2,
                        now: now,
                        mascot: row == waiting,
                      ),
                      const SizedBox(height: 16),
                    ],
                  ];
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kartu PB-ku berbentuk tiket, sama dengan tiket sesi di Beranda. Kalau
/// jadwalnya belum keluar, potongan tanggalnya kosong.
class _ClubCard extends StatelessWidget {
  const _ClubCard({
    required this.membership,
    required this.pb,
    required this.now,
    required this.mascot,
  });

  final Membership membership;
  final Pb pb;
  final DateTime now;

  /// Maskot mengintip di kartu tanpa jadwal; paling banyak satu per layar.
  final bool mascot;

  @override
  Widget build(BuildContext context) {
    final next = membership.upcoming(now).firstOrNull;
    final actions = clubActions(membership, now);
    final soft = YbColors.onNight.withValues(alpha: 0.78);
    final start = next?.start;
    String two(int v) => v.toString().padLeft(2, '0');

    return Semantics(
      button: true,
      child: YbSharedSource(
        builder: (context, tag) => YbTicket(
          stubWidth: 78,
          onTap: () => context.push('/pb-ku/${pb.id}', extra: tag),
          dashColor: next == null
              ? YbColors.accent.withValues(alpha: 0.6)
              : null,
          stub: next == null
              ? const TicketEmptyStub()
              : TicketDateStub(date: next.start),
          body: YbShared(
            tag: tag,
            radius: YbTicket.bodyRadius,
            back: ColoredBox(color: YbColors.night),
            over: Stack(
              children: [
                const Positioned.fill(child: TicketPrintFrame()),
                if (mascot)
                  const Positioned(
                    right: 12,
                    bottom: -30,
                    child: Mascot(
                      pose: MascotPose.sapa,
                      height: 112,
                      outline: true,
                    ),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 116),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(18, 18, mascot ? 104 : 18, 18),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        YbSharedMark(
                          child: Text(
                            pb.name,
                            style: YbText.display(
                              size: 19,
                              color: YbColors.onNight,
                            ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (start == null)
                          Text(
                            'Jadwal belum keluar',
                            style: YbText.body(size: 14, color: soft),
                          )
                        else ...[
                          Text(
                            'Main jam ${two(start.hour)}.${two(start.minute)}',
                            style: YbText.body(
                              size: 14,
                              weight: FontWeight.w600,
                              color: YbColors.onNight,
                            ),
                          ),
                          Text(
                            'di ${next!.venue}',
                            style: YbText.body(size: 14, color: soft),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        if (actions.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          for (final (i, action) in actions.indexed)
                            Padding(
                              padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                              child: _ActionLabel(action, first: i == 0),
                            ),
                        ],
                      ],
                    ),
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

/// Ajakan di kartu PB-ku. Hanya yang paling penting yang berupa pil; sisanya
/// tulisan biasa. Pil iuran yang telat sewarna dengan kartu tagihannya.
class _ActionLabel extends StatelessWidget {
  const _ActionLabel(this.action, {required this.first});

  final ClubAction action;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final pill = first && action.todo;
    final color = pill
        ? action.stage.ink
        : action.todo
        ? YbColors.accent
        : YbColors.onNight.withValues(alpha: 0.78);
    // Mengecil sedikit supaya tetap satu baris. Dengan huruf besar, turun
    // baris.
    final wrap = ybCompact(context);
    final label = Text(
      action.label,
      // Tanpa ini tinggi tiketnya tetap dihitung untuk dua baris.
      softWrap: wrap,
      style: YbText.body(size: 13, weight: FontWeight.w700, color: color),
    );
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(action.icon, size: 16, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: wrap ? label : FittedBox(fit: BoxFit.scaleDown, child: label),
        ),
      ],
    );
    if (!pill) return row;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: action.stage.fill,
        borderRadius: BorderRadius.circular(YbRadius.pill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: row,
      ),
    );
  }
}

/// P19 Halaman PB untuk member: jadwal, konfirmasi ikut, dan Iuranku.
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
                  large: true,
                  photo: of.photoPaths.firstOrNull,
                  trailing: YbNightTextButton(
                    label: 'Profil PB',
                    onPressed: () => context.push('/pb/$pbId', extra: tag),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ],
        ),
      ),
    );

    return pb.when(
      loading: () => body('PB-ku', [const Center(child: YbLoading())]),
      error: (_, _) => body('PB-ku', [
        YbEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Data PB gagal dimuat',
          message: 'Periksa koneksimu, lalu coba lagi.',
          actionLabel: 'Coba lagi',
          onAction: () => reloadPbs(ref),
        ),
      ]),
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
                  padding: const EdgeInsets.only(bottom: 20),
                  child: ClosingCard(
                    what: 'PB ini',
                    deleteAt: at,
                    message: 'Catatan iuranmu bisa dilihat sampai saat itu.',
                  ),
                )
              else if (closedPbText(pb) case final text?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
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
              LeavePbRow(pb: pb, membership: membership),
            ]),
    );
  }
}
