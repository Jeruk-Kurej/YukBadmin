import '../../pb_plus/pb_plus_widgets.dart' show PlusHints;

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/tour.dart' show TourBanner;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/tab_back.dart';
import '../../../core/widgets/ticket.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../account/notice_frame.dart' show NoticeBell;
import '../../club/pages/session_ticket.dart' show TicketDateStub;
import '../../pb/data/pb_models.dart' show dayNames;
import '../../pb/state/join_request_providers.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import '../state/manager_notices.dart';
import 'manage_widgets.dart' show PbNumbers;
import 'pb_picker.dart';
import '../../moderation/data/moderation.dart' show ModerationTarget;
import '../../moderation/pages/moderation_widgets.dart';
import '../../moderation/state/moderation_providers.dart';

/// Kerangka lima tab pengurus: Beranda, Member, Jadwal, Iuran, Akun.
class ManageShell extends StatelessWidget {
  const ManageShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  // Garis saat tidak aktif, isi saat aktif.
  static const _tabs = [
    YbTab(
      cupertino: CupertinoIcons.house,
      cupertinoActive: CupertinoIcons.house_fill,
      material: Icons.home_outlined,
      materialActive: Icons.home_rounded,
      label: 'Beranda',
    ),
    YbTab(
      cupertino: CupertinoIcons.person_2,
      cupertinoActive: CupertinoIcons.person_2_fill,
      material: Icons.group_outlined,
      materialActive: Icons.group_rounded,
      label: 'Member',
    ),
    YbTab(
      cupertino: CupertinoIcons.calendar,
      cupertinoActive: CupertinoIcons.calendar,
      material: Icons.calendar_month_outlined,
      materialActive: Icons.calendar_month_rounded,
      label: 'Jadwal',
    ),
    YbTab(
      cupertino: CupertinoIcons.creditcard,
      cupertinoActive: CupertinoIcons.creditcard_fill,
      material: Icons.payments_outlined,
      materialActive: Icons.payments_rounded,
      label: 'Iuran',
    ),
    YbTab(
      cupertino: CupertinoIcons.person_crop_circle,
      cupertinoActive: CupertinoIcons.person_crop_circle_fill,
      material: Icons.account_circle_outlined,
      materialActive: Icons.account_circle_rounded,
      label: 'Akun',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return YbTabBack(
      shell: shell,
      child: Scaffold(
        // Tab bar mengambang: isi tetap terlihat di balik kacanya.
        extendBody: true,
        body: YbTabFade(index: shell.currentIndex, child: shell),
        bottomNavigationBar: YbTabBar(
          tabs: _tabs,
          currentIndex: shell.currentIndex,
          itemKeys: {3: TourKeys.duesTab},
          onTap: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
        ),
      ),
    );
  }
}

/// K4 Dashboard PB (Final Design v4): hero biru tua dengan angka ringkas,
/// kartu sesi berikutnya dengan titik konfirmasi, lalu menu Kelola PB.
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final pb = state.pb;
    if (pb == null) return const SizedBox.shrink();
    final now = ref.watch(nowProvider)();

    final last = state.lastRecorded;
    final next = state.upcoming(now).firstOrNull;
    final paid = state.paidPercent;
    final refundsToHandle = state.refundsToHandle;
    final loadFailed = ref.watch(manageLoadErrorProvider) != null;
    final joins = ref.watch(pendingJoinRequestsProvider).length;
    final managed = ref.watch(managedPbProvider);
    final owner = ref.watch(myPbsProvider).any((p) => p.id == pb.id && p.owner);

    return YbCollapsingTitle(
      title: pb.name,
      child: ListView(
        padding: EdgeInsets.only(bottom: ybScrollBottom(context, 0)),
        children: [
          YbArcHero(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 64),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: YbFitText(
                              pb.name,
                              style: YbText.hero(
                                size: 32,
                                color: YbColors.onNight,
                              ),
                              minSize: 18,
                              maxLines: 2,
                            ),
                          ),
                          const PbModeLine(showName: false),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    NoticeBell(
                      count: ref.watch(managerWaitingProvider),
                      onPressed: () => context.push('/kelola/notifikasi'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                PbNumbers([
                  ('${state.members.length}', 'Member'),
                  (
                    last == null ? '–' : '${last.attendees.length}',
                    last == null
                        ? 'Hadir'
                        : 'Hadir ${dayNames[last.start.weekday]}',
                  ),
                  (paid == null ? '–' : '$paid%', 'Iuran lunas'),
                ]),
              ],
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (managed?.suspendedAt != null) ...[
                    SuspendedCard(
                      target: ModerationTarget.pb,
                      id: pb.id,
                      onFix: () => context.push('/kelola/profil'),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (pb.deleteAt case final at?) ...[
                    ClosingCard(
                      what: 'PB ini',
                      deleteAt: at,
                      message: owner
                          ? null
                          : 'Pemiliknya masih bisa membatalkan.',
                      onCancel: owner
                          ? () => ref
                                .read(moderationDeskProvider)
                                .cancelClosePb(pb.id)
                          : null,
                    ),
                    const SizedBox(height: 14),
                  ],
                  // Didahulukan dari tur: sebelum diisi, member tidak tahu harus
                  // menghubungi siapa dan membayar ke mana.
                  if (ref
                      .watch(myPbsProvider)
                      .any((p) => p.id == pb.id && p.newOwner)) ...[
                    _Alert(
                      icon: Icons.badge_outlined,
                      title: 'Kamu pemilik baru PB ini',
                      message:
                          'Isi nomor WhatsApp dan cara bayar supaya member '
                          'bisa menghubungimu dan tahu harus transfer ke mana.',
                      action: 'Isi sekarang',
                      onTap: () => context.push('/kelola/profil'),
                    ),
                    const SizedBox(height: 14),
                  ] else if (!ref.watch(managerGuideSeenProvider)) ...[
                    TourBanner(
                      title: 'Baru jadi pengurus?',
                      message: 'Tur singkat: tambah member, catat kehadiran, dan tandai iuran.',
                      onStart: () => startManagerTour(context, ref),
                      onClose: () => ref
                          .read(managerGuideSeenProvider.notifier)
                          .markSeen(),
                    ),
                    const SizedBox(height: 14),
                  ],
                  // Data yang gagal dimuat bukan berarti kosong.
                  if (state.members.isEmpty && !loadFailed)
                    _ImportBanner(onTap: () => context.push('/impor'))
                  else if (next != null)
                    _NextSessionCard(
                      event: next,
                      members: state.members.length,
                      now: now,
                    )
                  else if (!loadFailed)
                    YbEmptyState(
                      look: YbCardLook.edged,
                      icon: Icons.event_available_outlined,
                      title: 'Belum ada sesi mendatang',
                      message: 'Buat sesi supaya member bisa konfirmasi ikut.',
                      actionLabel: 'Buka jadwal',
                      onAction: () => context.go('/kelola/jadwal'),
                    ),
                  if (ref.watch(syncStatusProvider) == SyncStatus.tertunda) ...[
                    const SizedBox(height: 14),
                    _Alert(
                      icon: Icons.cloud_off_outlined,
                      title: 'Perubahan belum terkirim',
                      message: 'Tersimpan di HP ini. Periksa koneksi internetmu, lalu kirim lagi.',
                      action: 'Coba lagi',
                      onTap: () =>
                          ref.read(manageProvider.notifier).retrySync(),
                    ),
                  ],
                  if (ref.watch(syncStatusProvider) == SyncStatus.ditolak) ...[
                    const SizedBox(height: 14),
                    _Alert(
                      icon: Icons.error_outline_rounded,
                      title: 'Ada perubahan yang tidak tersimpan',
                      message:
                          'Server menolaknya, jadi data di HP ini sudah '
                          'disamakan lagi dengan server. Periksa, lalu ulangi '
                          'perubahan terakhirmu.',
                      action: 'Muat ulang',
                      onTap: () =>
                          ref.read(manageProvider.notifier).retrySync(),
                    ),
                  ],
                  if (loadFailed) ...[
                    const SizedBox(height: 14),
                    _Alert(
                      icon: Icons.sync_problem_outlined,
                      title: 'Data PB belum termuat dari server',
                      message:
                          'Yang tampil adalah data terakhir di HP ini. Periksa '
                          'koneksi internetmu, lalu coba lagi.',
                      action: 'Coba lagi',
                      onTap: () =>
                          ref.read(manageProvider.notifier).retrySync(),
                    ),
                  ],
                  const PlusHints(),
                  if (joins > 0) ...[
                    const SizedBox(height: 14),
                    _Alert(
                      icon: Icons.group_add_outlined,
                      title: '$joins permintaan gabung menunggu',
                      message: 'Terima atau tolak di tab Member.',
                      onTap: () => context.go('/kelola/member'),
                    ),
                  ],
                  if (state.proofsToCheck > 0) ...[
                    const SizedBox(height: 14),
                    _Alert(
                      icon: Icons.receipt_long_outlined,
                      title: '${state.proofsToCheck} bukti transfer menunggu',
                      message: 'Periksa supaya iurannya tercatat lunas.',
                      onTap: () => context.go('/kelola/iuran'),
                    ),
                  ],
                  if (refundsToHandle > 0) ...[
                    const SizedBox(height: 14),
                    _Alert(
                      icon: Icons.undo_rounded,
                      title: '$refundsToHandle pembatalan perlu diurus',
                      message: 'Kembalikan uang atau putuskan pengajuan.',
                      onTap: () => context.push('/kelola/pembatalan'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kartu sesi berikutnya: titik per member (ikut, tidak ikut, belum jawab).
class _NextSessionCard extends StatelessWidget {
  const _NextSessionCard({
    required this.event,
    required this.members,
    required this.now,
  });

  final SessionEvent event;
  final DateTime now;
  final int members;

  @override
  Widget build(BuildContext context) {
    final going = event.goingCount;
    final notGoing = event.notGoingCount;
    final unanswered = (members - going - notGoing).clamp(0, 999);
    final dots = (going + notGoing + unanswered).clamp(0, 36);

    Widget dot(int i) {
      final (fill, border) = i < going
          ? (YbColors.success, YbColors.success)
          : i < going + notGoing
          ? (YbColors.control, YbColors.control)
          : (Colors.transparent, YbColors.control);
      return Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: fill,
          shape: BoxShape.circle,
          border: Border.all(color: border, width: 1.5),
        ),
      );
    }

    Widget legend(Color c, String text, {bool hollow = false}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: hollow ? Colors.transparent : c,
            shape: BoxShape.circle,
            border: Border.all(color: c, width: 1.5),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
        ),
      ],
    );

    // Tiket yang sama dengan milik member, tapi putih dan polos supaya angka
    // dan tombolnya cepat terbaca.
    return YbTicket(
      stubWidth: 74,
      fill: YbColors.surface,
      edge: YbDepth.popEdge,
      stub: TicketDateStub(date: event.start),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(event.title, style: YbText.display(size: 18)),
            Text(
              '${SessionEvent.hmOf(event.start)} · ${event.venue}',
              style: YbText.body(size: 14, color: YbColors.muted),
            ),
            const SizedBox(height: 14),
            Semantics(
              label:
                  '$going ikut, $notGoing tidak ikut, $unanswered belum jawab',
              excludeSemantics: true,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (var i = 0; i < dots; i++) dot(i)],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: [
                legend(YbColors.success, '$going ikut'),
                legend(YbColors.control, '$notGoing tidak ikut'),
                legend(
                  YbColors.control,
                  '$unanswered belum jawab',
                  hollow: true,
                ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.push('/sesi/${event.id}/kehadiran'),
              child: YbFitLabel(attendanceAction(event, now)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Alert extends StatelessWidget {
  const _Alert({
    required this.icon,
    required this.title,
    required this.message,
    required this.onTap,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;

  /// Tulisan aksi di bawah pesan, pengganti panah. Seluruh kartu tetap bisa
  /// ditekan.
  final String? action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: YbColors.warningSoft,
      borderRadius: BorderRadius.circular(YbRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(YbRadius.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: YbColors.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: YbColors.warning),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: YbText.body(size: 16, weight: FontWeight.w600),
                    ),
                    Text(
                      message,
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                    if (action != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        action!,
                        style: YbText.body(
                          size: 15,
                          weight: FontWeight.w600,
                          color: YbColors.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (action == null)
                Icon(Icons.chevron_right_rounded, color: YbColors.ink),
            ],
          ),
        ),
      ),
    );
  }
}

/// "6 ikut · 1 tidak ikut" untuk kartu sesi pengurus, atau
/// "16/16 ikut · 3 menunggu · 1 tidak ikut" kalau sesinya berkuota.
String rsvpSummary(SessionEvent e) => [
  e.quota == null ? '${e.goingCount} ikut' : '${e.goingCount}/${e.quota} ikut',
  if (e.waitingCount > 0) '${e.waitingCount} menunggu',
  if (e.notGoingCount > 0) '${e.notGoingCount} tidak ikut',
].join(' · ');

/// "Latihan rutin · Sabtu, 19 Des · 08.00", untuk kepala halaman satu sesi.
/// Tanggal dan jamnya tidak terpisah baris.
String sessionHeadline(SessionEvent e, DateTime now) {
  final time = '${formatSessionDate(e.start, now)} · ${e.startTime}';
  return '${e.title} · ${time.replaceAll(' ', '\u00A0')}';
}

/// "Rabu, 18 Nov", atau "Hari ini" / "Besok" kalau dekat. Tahunnya disebut
/// kalau bukan tahun ini: "Rabu, 6 Jan 2027".
String formatSessionDate(DateTime start, [DateTime? now]) {
  final today = now ?? DateTime.now();
  final a = DateTime(today.year, today.month, today.day);
  final b = DateTime(start.year, start.month, start.day);
  final diff = b.difference(a).inDays;
  if (diff == 0) return 'Hari ini';
  if (diff == 1) return 'Besok';
  const days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  final year = start.year == today.year ? '' : ' ${start.year}';
  return '${days[start.weekday - 1]}, ${start.day} '
      '${months[start.month - 1]}$year';
}

class _ImportBanner extends StatelessWidget {
  const _ImportBanner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Ajakan pertama pengurus baru: kartu stiker limau bermotif net samar.
    return Container(
      margin: const EdgeInsets.only(right: 3, bottom: 5),
      decoration: YbDepth.pop(YbColors.accent),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: YbNetPattern(
              color: YbColors.onAccent.withValues(alpha: 0.07),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Punya catatan member lama?',
                  style: YbText.display(size: 20, color: YbColors.onAccent),
                ),
                const SizedBox(height: 6),
                Text(
                  'Tempel daftar dari chat atau Sheets. Kami rapikan jadi daftar member, kamu periksa dulu sebelum disimpan.',
                  style: YbText.body(
                    size: 14,
                    color: YbColors.onAccent.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  // Tombol gelap di atas limau, seperti panah kartu toko di Akun.
                  style: FilledButton.styleFrom(
                    backgroundColor: YbColors.onAccent,
                    foregroundColor: YbColors.accent,
                  ),
                  onPressed: onTap,
                  icon: const Icon(Icons.upload_outlined, size: 20),
                  label: const Text('Impor catatan'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
