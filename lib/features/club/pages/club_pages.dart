import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/load_state.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/mascot.dart';
import '../../../core/widgets/ticket.dart';
import '../../../core/widgets/yb_brand.dart'
    show YbCollapsingTitle, YbLogoMark, YbNightHeader, YbNightLayout;
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/pages/manage_widgets.dart';
import '../../manage/state/manage_providers.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/state/providers.dart';
import '../data/club_models.dart';
import '../state/club_providers.dart';
import 'club_view.dart';
import 'membership_empty.dart';
import 'session_ticket.dart' show TicketDateStub;

/// Hal yang perlu dikerjakan member, paling penting dulu. Null kalau tidak
/// ada: kartu tidak perlu berkata "beres" untuk sesuatu yang memang kosong.
({String label, IconData icon, bool todo})? clubNextAction(
  Membership m,
  DateTime now,
) {
  final unanswered = m.unansweredCount(now);
  final dues = m.unpaidDues();
  final unpaid = dues.where((d) => !d.$2.awaitingCheck).length;
  final waiting = dues.length - unpaid;
  if (unanswered > 0) {
    return (
      label: 'Jawab $unanswered sesi',
      icon: Icons.how_to_reg_outlined,
      todo: true,
    );
  }
  if (unpaid > 0) {
    return (
      label: 'Bayar $unpaid iuran',
      icon: Icons.payments_outlined,
      todo: true,
    );
  }
  if (waiting > 0) {
    return (
      label: '$waiting bukti menunggu dicek',
      icon: Icons.hourglass_empty,
      todo: false,
    );
  }
  return null;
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
            padding: EdgeInsets.fromLTRB(16, 20, 16, ybScrollBottom(context)),
            children: [
              ...pbs.orFailed.when(
                loading: () => [const YbListSkeleton(itemHeight: 130)],
                error: (_, _) => [
                  YbEmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: 'PB-ku gagal dimuat',
                    message: 'Periksa koneksimu, lalu coba lagi.',
                    actionLabel: 'Coba lagi',
                    onAction: () => ref.invalidate(pbListProvider),
                  ),
                ],
                data: (list) {
                  final rows = [
                    for (final m in memberships)
                      if (list.where((pb) => pb.id == m.pbId).firstOrNull
                          case final pb?)
                        (m, pb),
                  ];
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
    final action = clubNextAction(membership, now);
    final soft = YbColors.onNight.withValues(alpha: 0.78);
    final start = next?.start;
    String two(int v) => v.toString().padLeft(2, '0');

    return Semantics(
      button: true,
      child: YbTicket(
        stubWidth: 78,
        onTap: () => context.push('/pb-ku/${pb.id}'),
        dashColor: next == null ? YbColors.accent.withValues(alpha: 0.6) : null,
        stub: next == null
            ? const _EmptyStub()
            : TicketDateStub(date: next.start),
        body: Stack(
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
                    Text(
                      pb.name,
                      style: YbText.display(size: 19, color: YbColors.onNight),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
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
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (action != null) ...[
                      const SizedBox(height: 10),
                      _ActionPill(action),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ajakan di kartu PB-ku: limau kalau ada yang perlu dikerjakan.
class _ActionPill extends StatelessWidget {
  const _ActionPill(this.action);

  final ({String label, IconData icon, bool todo}) action;

  @override
  Widget build(BuildContext context) {
    final fg = action.todo ? YbColors.onAccent : YbColors.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: action.todo
            ? YbColors.accent
            : YbColors.onNight.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(YbRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(action.icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              action.label,
              style: YbText.body(size: 13, weight: FontWeight.w700, color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

/// Potongan tanggal yang belum terisi: kotak putus-putus berisi kok.
class _EmptyStub extends StatelessWidget {
  const _EmptyStub();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: YbBrand.nightRaised,
    child: Center(
      child: CustomPaint(
        painter: _DashedBox(YbColors.accent),
        child: const SizedBox(
          width: 52,
          height: 60,
          child: Center(child: YbLogoMark(width: 36, onDark: true)),
        ),
      ),
    ),
  );
}

class _DashedBox extends CustomPainter {
  const _DashedBox(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(YbRadius.sm),
        ),
      );
    for (final m in outline.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 11) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBox old) => old.color != color;
}

/// P19 Halaman PB untuk member: jadwal, konfirmasi ikut, dan Iuranku.
class ClubDetailPage extends ConsumerWidget {
  const ClubDetailPage({super.key, required this.pbId});

  final String pbId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final membership = ref
        .watch(membershipProvider)
        .where((m) => m.pbId == pbId)
        .firstOrNull;
    final pb = ref.watch(pbByIdProvider(pbId));
    final now = ref.watch(nowProvider)();
    final notifier = ref.read(membershipProvider.notifier);

    Widget body(String title, List<Widget> children) => Scaffold(
      body: YbCollapsingTitle(
        title: title,
        back: true,
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 12, 20, ybScrollBottom(context)),
            children: [
              PageHeader(
                title: title,
                trailing: pb.value == null
                    ? null
                    : OutlinedButton(
                        onPressed: () => context.push('/pb/$pbId'),
                        child: const Text('Profil PB'),
                      ),
              ),
              const SizedBox(height: 14),
              ...children,
            ],
          ),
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
          onAction: () => ref.invalidate(pbListProvider),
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
          : body(pb.name, [
              ClubMemberView(
                pb: pb,
                memberId: membership.memberId,
                type: membership.type,
                events: membership.events,
                now: now,
                onRsvp: (eventId, r) {
                  HapticFeedback.lightImpact();
                  notifier.setRsvp(pbId, eventId, r);
                },
                onProof: (eventId, path) =>
                    notifier.submitProof(pbId, eventId, path),
                onRefundRequest: (eventId, reason) =>
                    notifier.requestRefund(pbId, eventId, reason),
                system: membership.duesSystem,
              ),
            ]),
    );
  }
}
