import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../../core/widgets/court_plan.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/money.dart';
import '../../../core/widgets/people.dart';
import '../../../core/widgets/tour.dart' show TourBanner;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../account/notice_frame.dart' show NoticeBell;
import '../../moderation/data/moderation.dart' show ModerationTarget;
import '../../moderation/pages/moderation_widgets.dart';
import '../../moderation/state/moderation_providers.dart';
import '../../pb_plus/pb_plus_widgets.dart' show PlusHints;
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import '../state/manager_notices.dart';
import 'answer_groups.dart';
import 'pb_picker.dart';
import 'session_page.dart' show SessionClock;
import 'sessions_page.dart' show showCreateSessionSheet;

/// Beranda pengurus: latihan berikutnya dengan jawaban membernya, iuran yang
/// belum masuk, lalu aktivitas PB.
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final pb = state.pb;
    if (pb == null) return const SizedBox.shrink();
    final now = ref.watch(nowProvider)();
    final owner = ref
        .watch(myPbsProvider)
        .where((p) => p.id == pb.id)
        .firstOrNull
        ?.owner;
    final next = state.upcoming(now).firstOrNull;
    final unpaid = state.lastUnpaid(now);
    final notes = _notes(context, ref, state);

    return YbCollapsingTitle(
      title: pb.name,
      child: ListView(
        padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
        children: [
          YbArcHero(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: PbSwitcher(heading: true),
                      ),
                    ),
                    const SizedBox(width: 12),
                    NoticeBell(
                      count: ref.watch(managerWaitingProvider),
                      onPressed: () => context.push('/kelola/notifikasi'),
                    ),
                  ],
                ),
                Text(
                  'Mode Pengurus · ${owner == false ? 'Pengurus' : 'Pemilik'}',
                  style: YbText.body(
                    size: 13,
                    weight: FontWeight.w600,
                    color: YbColors.onNight,
                  ),
                ),
                const SizedBox(height: 14),
                if (next != null)
                  _NextSession(event: next, now: now)
                else
                  _NoSession(noMembers: state.members.isEmpty),
              ],
            ),
          ),
          if (notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: notes,
              ),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: PlusHints(),
          ),
          if (unpaid != null) _Unpaid(unpaid),
          if (state.members.isNotEmpty)
            _Activity(state: state, line: unpaid != null),
        ],
      ),
    );
  }

  /// Hal yang harus dibereskan dulu, dari yang paling penting.
  List<Widget> _notes(BuildContext context, WidgetRef ref, ManageState state) {
    final pb = state.pb!;
    final mine = ref.watch(myPbsProvider).where((p) => p.id == pb.id);
    final owner = mine.any((p) => p.owner);
    final sync = ref.watch(syncStatusProvider);
    void retry() => ref.read(manageProvider.notifier).retrySync();
    return [
      if (ref.watch(managedPbProvider)?.suspendedAt != null)
        SuspendedCard(
          target: ModerationTarget.pb,
          id: pb.id,
          onFix: () => context.push('/kelola/profil'),
        ),
      if (pb.deleteAt case final at?)
        ClosingCard(
          what: 'PB ini',
          deleteAt: at,
          message: owner ? null : 'Pemiliknya masih bisa membatalkan.',
          onCancel: owner
              ? () => ref.read(moderationDeskProvider).cancelClosePb(pb.id)
              : null,
        ),
      if (sync == SyncStatus.tertunda)
        _Note(
          icon: Icons.cloud_off_outlined,
          title: 'Perubahan belum terkirim',
          message:
              'Tersimpan di HP ini. Periksa koneksi internetmu, lalu kirim '
              'lagi.',
          action: 'Coba lagi',
          onTap: retry,
        ),
      if (sync == SyncStatus.ditolak)
        _Note(
          icon: Icons.error_outline_rounded,
          title: 'Ada perubahan yang tidak tersimpan',
          message:
              'Server menolaknya, jadi data di HP ini sudah disamakan lagi '
              'dengan server. Periksa, lalu ulangi perubahan terakhirmu.',
          action: 'Muat ulang',
          onTap: retry,
        ),
      if (ref.watch(manageLoadErrorProvider) != null)
        _Note(
          icon: Icons.sync_problem_outlined,
          title: 'Data PB belum termuat dari server',
          message:
              'Yang tampil adalah data terakhir di HP ini. Periksa koneksi '
              'internetmu, lalu coba lagi.',
          action: 'Coba lagi',
          onTap: retry,
        ),
      // Didahulukan dari tur: sebelum diisi, member tidak tahu harus
      // menghubungi siapa dan membayar ke mana.
      if (mine.any((p) => p.newOwner))
        _Note(
          icon: Icons.badge_outlined,
          title: 'Kamu pemilik baru PB ini',
          message:
              'Isi nomor WhatsApp dan cara bayar supaya member bisa '
              'menghubungimu dan tahu harus transfer ke mana.',
          action: 'Isi sekarang',
          onTap: () => context.push('/kelola/profil'),
        )
      else if (!ref.watch(managerGuideSeenProvider))
        TourBanner(
          title: 'Baru jadi pengurus?',
          message:
              'Tur singkat: tambah member, catat kehadiran, dan tandai iuran.',
          onStart: () => startManagerTour(context, ref),
          onClose: () => ref.read(managerGuideSeenProvider.notifier).markSeen(),
        ),
    ];
  }
}

/// Jam, tanggal, dan jawaban member untuk sesi terdekat.
class _NextSession extends StatelessWidget {
  const _NextSession({required this.event, required this.now});

  final SessionEvent event;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final started = !event.start.isAfter(now);
    final what = event.title.toLowerCase().startsWith('latihan')
        ? 'Latihan berikutnya'
        : '${event.title} berikutnya';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          hint: 'Buka sesi',
          child: InkWell(
            onTap: () => context.push('/sesi/${event.id}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  started ? 'Sedang berlangsung' : what,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: YbText.body(
                    weight: FontWeight.w600,
                    color: YbColors.accent,
                  ),
                ),
                SessionClock(event, note: event.venue),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        AnswerGroups(event),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: () => context.push(attendancePath(event, now)),
          child: YbFitLabel(attendanceAction(event, now)),
        ),
      ],
    );
  }
}

/// Belum ada sesi mendatang, atau PB-nya belum punya member sama sekali.
class _NoSession extends StatelessWidget {
  const _NoSession({required this.noMembers});

  final bool noMembers;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        noMembers ? 'Masukkan member PB-mu' : 'Belum ada latihan berikutnya',
        style: YbText.display(size: 26, color: YbColors.onNight),
      ),
      const SizedBox(height: 6),
      Text(
        noMembers
            ? 'Tempel daftar dari chat atau Sheets. Kamu periksa dulu sebelum '
                  'disimpan.'
            : 'Buat sesi supaya member bisa menjawab ikut atau tidak.',
        style: YbText.body(size: 14, color: YbBrand.nightMuted),
      ),
      const SizedBox(height: 18),
      if (noMembers) ...[
        FilledButton.icon(
          onPressed: () => context.push('/impor'),
          icon: const Icon(Icons.upload_outlined, size: 20),
          label: const Text('Impor catatan'),
        ),
        const SizedBox(height: 10),
        FilledButton(
          style: YbButtons.onNight,
          onPressed: () => context.push('/member/baru'),
          child: const Text('Tambah satu per satu'),
        ),
      ] else
        FilledButton.icon(
          onPressed: () => showCreateSessionSheet(context),
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text('Buat sesi'),
        ),
    ],
  );
}

/// Iuran latihan terakhir yang belum masuk, dan siapa yang belum bayar.
class _Unpaid extends ConsumerWidget {
  const _Unpaid(this.event);

  final SessionEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final who = [
      for (final MapEntry(key: id, value: due) in event.dues.entries)
        if (due.billable && !due.paid) ?state.memberById(id),
    ];
    return InkWell(
      onTap: () => context.push('/sesi/${event.id}/iuran'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Iuran belum masuk',
              style: YbText.body(color: YbColors.muted),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 12,
              runSpacing: 6,
              children: [
                YbBigMoney(event.outstanding, size: 46),
                YbFaces(
                  initials: [for (final m in who) m.initials],
                  photos: [for (final m in who) m.photoPath],
                  max: who.length > 4 ? 3 : 4,
                  size: 36,
                  ring: YbColors.bg,
                ),
              ],
            ),
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              overflowSpacing: 4,
              children: [
                Text(
                  '${event.unpaidCount} orang, ${sessionShort(event)}',
                  style: YbText.body(
                    size: 13,
                    weight: FontWeight.w700,
                    color: YbColors.warning,
                  ),
                ),
                if (event.remindableCount > 0)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.only(left: 12),
                      minimumSize: Size(48, ybMinTap),
                    ),
                    onPressed: () =>
                        context.push('/sesi/${event.id}/pengingat'),
                    child: const Text('Ingatkan'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Jumlah member dan kehadiran latihan terakhir.
class _Activity extends StatelessWidget {
  const _Activity({required this.state, required this.line});

  final ManageState state;

  /// Garis pemisah dari bagian di atasnya.
  final bool line;

  @override
  Widget build(BuildContext context) {
    final members = state.members;
    final last = state.lastRecorded;
    final narrow = ybNarrow(context);
    Widget number(String value, String label) => Text.rich(
      TextSpan(
        text: value,
        style: YbText.score(size: 54),
        children: [
          TextSpan(
            text: ' $label',
            style: YbText.body(size: 15, weight: FontWeight.w600),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (line) Divider(height: 1, color: YbColors.line),
          const SizedBox(height: 20),
          const YbSectionTitle('Aktivitas PB'),
          InkWell(
            onTap: () => context.go('/kelola/member'),
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  number('${members.length}', 'member'),
                  YbFaces(
                    initials: [for (final m in members) m.initials],
                    photos: [for (final m in members) m.photoPath],
                    size: 38,
                    ring: YbColors.bg,
                  ),
                ],
              ),
            ),
          ),
          if (last != null)
            InkWell(
              onTap: () => context.push('/sesi/${last.id}'),
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Flex(
                  direction: narrow ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: narrow
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.center,
                  mainAxisSize: narrow ? MainAxisSize.min : MainAxisSize.max,
                  spacing: 12,
                  children: [
                    Flexible(
                      flex: narrow ? 0 : 1,
                      fit: narrow ? FlexFit.loose : FlexFit.tight,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          number(
                            '${last.attendees.length}',
                            'dari ${members.length} hadir',
                          ),
                          Text(
                            formatFullDate(last.start),
                            style: YbText.body(size: 13, color: YbColors.muted),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 158,
                      child: YbCourtPlan(
                        filled: last.attendees.length,
                        slots: members.length,
                        label:
                            '${last.attendees.length} dari ${members.length} '
                            'member hadir',
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Hal yang perlu ditindak pengurus, ditekan seluruh kartunya.
class _Note extends StatelessWidget {
  const _Note({
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String message;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => YbCard(
    highlight: true,
    onTap: onTap,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 23, color: YbColors.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: YbText.body(weight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                message,
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
              const SizedBox(height: 6),
              Text(
                action,
                style: YbText.body(
                  size: 14,
                  weight: FontWeight.w700,
                  color: YbColors.primary,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
