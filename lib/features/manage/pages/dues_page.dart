import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/photo_upload.dart';
import '../../../core/data/supabase_config.dart';
import '../../../core/widgets/fit_text.dart' show ybCompact;
import '../../../core/widgets/action_sheet.dart';
import '../../../core/widgets/motion.dart';
import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_controls.dart';
import 'manage_shell.dart' show formatSessionDate, sessionHeadline;
import 'pb_picker.dart';
import 'reminder_page.dart' show fillReminder, reminderTemplate;
import 'reminder_sheet.dart';
import '../../pb_plus/pb_plus_widgets.dart' show PlusListRow;
import 'manage_widgets.dart';
import 'sessions_page.dart' show MissingSession;

/// Tab Iuran (Final Design v4): ringkasan uang masuk, hal yang perlu
/// ditindak, lalu daftar sesi yang iurannya sudah tercatat.
class DuesTabPage extends ConsumerWidget {
  const DuesTabPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final now = ref.watch(nowProvider)();
    final sys = state.duesSystem;
    final sessions = state.events.where((e) => e.dues.isNotEmpty).toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    final collected = sessions.fold(0, (sum, e) => sum + e.collected);
    final outstanding = sessions.fold(0, (sum, e) => sum + e.outstanding);
    final refunds = state.refundsToHandle;
    // Sistem per orang: sesi yang sudah lewat dan belum ditagih.
    final toBill = sys.timing == DuesTiming.perOrang
        ? state
              .past(now)
              .where((e) => !e.billsSent && e.attendees.isNotEmpty)
              .toList()
        : const <SessionEvent>[];
    // Setelah main harga tetap: yang hadir tapi belum ditagih.
    final unbilled = sys.timing == DuesTiming.setelahTetap
        ? state.events
              .where((e) => e.attendanceSaved && e.unbilledAttendees.isNotEmpty)
              .toList()
        : const <SessionEvent>[];

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Iuran',
        back: false,
        trailing: YbNightIconButton(
          icon: Icons.tune_rounded,
          tooltip: 'Sistem iuran',
          onPressed: () => context.push('/kelola/sistem-iuran'),
        ),
        bottom: PbModeLine(detail: sys.summary(state.pb?.feePerSession ?? 0)),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 0, 16, ybScrollBottom(context)),
          children: [
            if (state.events.isEmpty &&
                ref.watch(manageLoadErrorProvider) != null)
              const ManageLoadFailed()
            else if (sessions.isEmpty && toBill.isEmpty && unbilled.isEmpty)
              YbEmptyState(
                look: YbCardLook.edged,
                icon: Icons.payments_outlined,
                title: 'Belum ada iuran tercatat',
                message: sys.timing == DuesTiming.sebelum
                    ? 'Iuran muncul saat member konfirmasi ikut atau setelah kamu mencatat kehadiran.'
                    : 'Iuran muncul setelah kamu mencatat kehadiran sebuah sesi.',
                actionLabel: 'Buka jadwal',
                onAction: () => context.go('/kelola/jadwal'),
              )
            else ...[
              _DuesSummary(collected: collected, outstanding: outstanding),
              if (toBill.isNotEmpty || unbilled.isNotEmpty || refunds > 0) ...[
                const SizedBox(height: 24),
                YbSectionTitle('Perlu ditindak'),
                const SizedBox(height: 10),
                YbGroup(
                  look: YbCardLook.edged,
                  children: [
                    for (final e in toBill)
                      YbListRow(
                        icon: Icons.edit_note_rounded,
                        title: 'Catat pemakaian ${e.title.toLowerCase()}',
                        subtitle:
                            '${formatSessionDate(e.start, now)} · ${e.attendees.length} hadir, belum ditagih',
                        onTap: () => context.push('/sesi/${e.id}/pemakaian'),
                      ),
                    for (final e in unbilled)
                      YbListRow(
                        icon: Icons.receipt_long_outlined,
                        title: 'Tagih ${e.title.toLowerCase()}',
                        subtitle:
                            '${formatSessionDate(e.start, now)} · ${e.unbilledAttendees.length} hadir, belum ditagih',
                        onTap: () => context.push('/sesi/${e.id}/iuran'),
                      ),
                    if (refunds > 0)
                      YbListRow(
                        icon: Icons.undo_rounded,
                        title: '$refunds pembatalan perlu diurus',
                        subtitle: 'Kembalikan uang atau putuskan pengajuan',
                        onTap: () => context.push('/kelola/pembatalan'),
                      ),
                  ],
                ),
              ],
              if (sessions.isNotEmpty) ...[
                const SizedBox(height: 24),
                YbSectionTitle('Per sesi'),
                const SizedBox(height: 10),
                YbPagedGroup(
                  items: sessions,
                  itemBuilder: (e) => YbListRow(
                    title: e.title,
                    subtitle:
                        '${formatSessionDate(e.start, now)} · ${e.timeRange}',
                    onTap: () => context.push('/sesi/${e.id}/iuran'),
                    chevron: true,
                    trailing: e.proofsToCheck > 0
                        ? YbStatusText(
                            '${e.proofsToCheck} bukti baru',
                            tone: YbTagTone.pending,
                          )
                        : e.dues.values.every((d) => d.free)
                        ? const YbStatusText(
                            'Tanpa iuran',
                            tone: YbTagTone.neutral,
                          )
                        : e.unpaidCount == 0
                        ? const YbStatusText('Lunas', tone: YbTagTone.success)
                        : YbStatusText(
                            '${e.unpaidCount} belum',
                            tone: YbTagTone.warning,
                          ),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 24),
            YbGroup(
              look: YbCardLook.edged,
              children: [
                PlusListRow(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Laporan kas',
                  subtitle: 'Tagihan dan uang masuk per bulan',
                  onTap: () => context.push('/kelola/laporan-kas'),
                ),
                if (refunds == 0)
                  YbListRow(
                    icon: Icons.undo_rounded,
                    title: 'Pembatalan',
                    subtitle: 'Tidak ada yang perlu diurus',
                    onTap: () => context.push('/kelola/pembatalan'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Kartu ringkasan: uang terkumpul, yang belum masuk, dan bilah kemajuan.
class _DuesSummary extends StatelessWidget {
  const _DuesSummary({required this.collected, required this.outstanding});

  final int collected;
  final int outstanding;

  @override
  Widget build(BuildContext context) {
    final total = collected + outstanding;
    final ratio = total == 0 ? 0.0 : collected / total;
    Widget amount(String label, int value, Color valueColor, double minWidth) =>
        ConstrainedBox(
          constraints: BoxConstraints(minWidth: minWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: valueColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: YbText.body(
                      size: 13,
                      color: YbColors.onNight.withValues(alpha: 0.75),
                    ),
                    softWrap: false,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              YbRollingText(
                formatRupiah(value),
                style: YbText.score(size: 30, color: valueColor),
              ),
            ],
          ),
        );

    return YbCard(
      look: YbCardLook.board,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Mengecil bersama kalau salah satunya panjang, supaya kedua angka
          // selalu sama besar dan sejajar.
          LayoutBuilder(
            builder: (context, box) {
              final half = (box.maxWidth - 16) / 2;
              return FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  children: [
                    amount('Terkumpul', collected, YbColors.accent, half),
                    const SizedBox(width: 16),
                    amount('Belum masuk', outstanding, YbColors.onNight, half),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          Semantics(
            label: '${(ratio * 100).round()} persen iuran sudah masuk',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(YbRadius.pill),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 8,
                color: YbColors.accent,
                backgroundColor: YbBrand.nightRaised,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// K9 Iuran sesi.
class SessionDuesPage extends ConsumerStatefulWidget {
  const SessionDuesPage({super.key, required this.eventId});

  final String eventId;

  @override
  ConsumerState<SessionDuesPage> createState() => _SessionDuesPageState();
}

class _SessionDuesPageState extends ConsumerState<SessionDuesPage>
    with ReminderClock {
  /// Bilah tombol bawah, diukur supaya pesan singkat muncul di atasnya.
  final _bar = GlobalKey();
  double _barHeight = 0;

  void _measureBar() {
    final height = mounted ? _bar.currentContext?.size?.height ?? 0 : 0.0;
    if (mounted && height != _barHeight) setState(() => _barHeight = height);
  }

  Future<void> _editAmount(
    BuildContext context,
    SessionEvent event,
    Member member,
    Due due,
  ) async {
    final formKey = GlobalKey<FormState>();
    final amount = await showDialog<int>(
      context: context,
      builder: (_) => TextControllerScope(
        initialText: groupRupiah(due.amount),
        builder: (context, controller) => YbAlertCard(
          title: Text('Iuran ${member.name}', style: YbText.display(size: 18)),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [RupiahInputFormatter()],
              decoration: rupiahDecoration(
                helper: 'Termasuk shuttlecock yang dipakai, kalau ada.',
              ),
              validator: (v) {
                final value = parseRupiah(v ?? '');
                if (value == null) return 'Isi nominal iuran.';
                if (value > 5000000) return 'Nominal terlalu besar, cek lagi.';
                return null;
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Batal', style: YbText.body(weight: FontWeight.w700)),
            ),
            TextButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.of(context).pop(parseRupiah(controller.text));
                }
              },
              child: Text(
                'Simpan',
                style: YbText.body(
                  color: YbColors.primary,
                  weight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (amount != null) {
      ref.read(manageProvider.notifier).setAmount(event.id, member.id, amount);
    }
  }

  /// Satu tombol untuk semua orang; cara bayarnya dipilih setelah ditekan.
  /// Transfer baru lunas setelah buktinya dilampirkan.
  Future<void> _pay(
    BuildContext context,
    SessionEvent event,
    Member member,
    Due due,
  ) async {
    final method = await showYbActionSheet<PayMethod>(
      context,
      title: 'Iuran ${member.name}',
      message: due.isShort
          ? 'Sisanya ${formatRupiah(due.remaining)}. Dibayar dengan apa?'
          : '${formatRupiah(due.amount)}. Dibayar dengan apa?',
      actions: [
        (label: 'Tunai', value: PayMethod.tunai),
        (label: 'Transfer, lampirkan bukti', value: PayMethod.transfer),
      ],
    );
    if (method == null || !context.mounted) return;
    final notifier = ref.read(manageProvider.notifier);
    // Dibaca tepat sebelum ditandai, supaya "Batalkan" memulihkan jadwal
    // pengingat yang terbaru. Null kalau tagihannya belum tercatat, jadi
    // pembatalan tidak meninggalkan tagihan baru.
    final container = ProviderScope.containerOf(context, listen: false);
    Due? recorded() =>
        container.read(manageProvider).eventById(event.id)?.dues[member.id];
    final Due? previous;
    if (method == PayMethod.tunai) {
      previous = recorded();
      notifier.markCash(event.id, member.id);
    } else {
      final pbId = ref.read(manageProvider).pb?.id;
      final photo = await changePhoto(
        context,
        ref,
        title: 'Bukti transfer ${member.name}',
      );
      final local = photo?.path;
      if (local == null || pbId == null || !context.mounted) return;
      final messenger = ScaffoldMessenger.of(context)
        ..showSnackBar(const SnackBar(content: Text('Mengunggah bukti...')));
      final String path;
      try {
        path = await ref.read(proofUploaderProvider)(pbId, event.id, local);
      } on Object {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Bukti gagal diunggah. Periksa koneksi, lalu coba lagi.',
              ),
            ),
          );
        return;
      }
      // Tetap ditandai walau halamannya ditutup selagi mengunggah.
      previous = recorded();
      notifier.markTransfer(event.id, member.id, path);
    }
    if (!context.mounted) return;
    // Salah pencet bisa langsung dibatalkan dari snackbar.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${member.name} ditandai lunas'),
          duration: const Duration(seconds: 4),
          // Tanpa ini, pesan bertombol tidak pernah hilang sendiri.
          persist: false,
          action: SnackBarAction(
            label: 'Batalkan',
            textColor: YbColors.accent,
            onPressed: () {
              if (previous == null) {
                notifier.removeDue(event.id, member.id);
              } else {
                notifier.setDue(event.id, member.id, previous);
              }
            },
          ),
        ),
      );
  }

  Future<void> _unmarkPaid(
    BuildContext context,
    SessionEvent event,
    Member member,
    Due due,
  ) async {
    final ok = await confirmDestructive(
      context,
      title: 'Tandai belum lunas?',
      message:
          '${member.name} akan kembali tercatat belum bayar ${formatRupiah(due.copyWith(paid: false).remaining)}.',
      confirmLabel: 'Tandai belum lunas',
      cancelLabel: 'Tetap lunas',
    );
    if (ok) {
      ref.read(manageProvider.notifier).setPaid(event.id, member.id, false);
    }
  }

  Widget _noteRow(BuildContext context, SessionEvent event) => YbListRow(
    icon: Icons.photo_camera_outlined,
    title: 'Catat dari foto',
    subtitle: 'Foto buku catatan atau tempel daftar dari grup',
    onTap: () => context.push('/sesi/${event.id}/catat-iuran'),
  );

  /// Ingatkan satu member. Untuk yang punya akun, lembar pengingat dibuka;
  /// untuk yang tidak, WhatsApp dibuka dengan pesan yang sudah terisi.
  Future<void> _remind(
    BuildContext context,
    SessionEvent event,
    Member member,
    Due due,
  ) async {
    if (member.account != null) {
      return showReminderSheet(context, eventId: event.id, memberId: member.id);
    }
    final notifier = ref.read(manageProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final first = member.name.split(' ').first;
    final pb = ref.read(manageProvider).pb;
    final message = fillReminder(
      reminderTemplate(pb?.name ?? 'PB', event),
      member,
      due,
      ref.read(manageProvider).duesSystem.deadlineOf(event, due),
    );
    final ok =
        member.whatsapp != null &&
        await openWhatsApp(member.whatsapp!, message);
    if (ok) {
      notifier.remind(event.id, member.id);
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            member.whatsapp == null
                ? '$first belum punya akun dan nomor WhatsApp. Isi nomornya dulu.'
                : 'WhatsApp tidak bisa dibuka.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final event = state.eventById(widget.eventId);
    if (event == null) return const MissingSession();

    final now = ref.watch(nowProvider)();
    keepReminderFresh(event, now);
    final sys = state.duesSystem;
    // Hanya yang punya tagihan. Yang menjawab ikut biasanya langsung ditagih
    // kalau iuran dibayar sebelum main, kecuali dia menjawab sebelum sistem
    // iurannya diganti; dia tetap harus bayar, jadi tetap ditampilkan.
    final rows = <(Member, Due)>[
      for (final entry in event.dues.entries)
        if (state.memberById(entry.key) case final member?)
          (member, entry.value),
      if (!event.attendanceSaved && sys.timing == DuesTiming.sebelum)
        for (final m in state.members)
          if (event.rsvps[m.id] == Rsvp.ikut && !event.dues.containsKey(m.id))
            (m, Due(amount: state.pb?.feePerSession ?? 0)),
    ];
    // Yang buktinya perlu dicek paling atas, sisanya menurut nama.
    rows.sort((a, b) {
      final checking =
          (b.$2.awaitingCheck ? 1 : 0) - (a.$2.awaitingCheck ? 1 : 0);
      return checking != 0
          ? checking
          : a.$1.name.toLowerCase().compareTo(b.$1.name.toLowerCase());
    });
    final unpaid = <(Member, Due)>[];
    final cancelled = <(Member, Due)>[];
    final free = <(Member, Due)>[];
    final settled = <(Member, Due)>[];
    for (final r in rows) {
      final due = r.$2;
      final group = due.paid || due.refund != null
          ? settled
          // Sudah batal, tapi buktinya mungkin masih perlu dicek.
          : due.cancelledAt != null
          ? cancelled
          : due.free
          ? free
          : unpaid;
      group.add(r);
    }
    final hasServer = ref.watch(supabaseClientProvider) != null;
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureBar());
    // Pesan singkat mengambang di atas bilah tombol, bukan menimpanya. Jarak
    // aman di bawah layar sudah dihitung Scaffold.
    final theme = Theme.of(context);
    final barAbove = _barHeight == 0
        ? 0.0
        : _barHeight - MediaQuery.viewPaddingOf(context).bottom;

    return Theme(
      data: theme.copyWith(
        snackBarTheme: theme.snackBarTheme.copyWith(
          insetPadding: EdgeInsets.fromLTRB(24, 0, 24, 12 + barAbove),
        ),
      ),
      child: Scaffold(
        body: YbNightLayout(
          header: YbNightHeader(
            title: 'Iuran sesi',
            bottom: Text(sessionHeadline(event, now)),
          ),
          body: SafeArea(
            bottom: false,
            child: YbGlassBottomLayout(
              // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
              body: Builder(
                // Bukan ListView: kelompok yang tergulir jauh akan dibuang dan
                // lupa sedang di halaman berapa.
                builder: (context) => SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    ybScrollBottom(context, 20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (state.members.isEmpty)
                        YbEmptyState(
                          look: YbCardLook.edged,
                          icon: Icons.people_outline,
                          title: 'Belum ada member',
                          message: 'Tambah member dulu, lalu catat iurannya di sini.',
                          actionLabel: 'Tambah member',
                          onAction: () => context.push('/member/baru'),
                        )
                      else if (!event.attendanceSaved && rows.isEmpty) ...[
                        YbEmptyState(
                          look: YbCardLook.edged,
                          icon: Icons.fact_check_outlined,
                          title: 'Kehadiran belum dicatat',
                          message: sys.timing == DuesTiming.sebelum
                              ? 'Yang harus bayar muncul setelah member menjawab ikut atau kamu mencatat siapa yang hadir.'
                              : 'Yang harus bayar baru diketahui setelah kamu mencatat siapa yang hadir.',
                          actionLabel: 'Catat kehadiran',
                          onAction: () => context.pushReplacement(
                            '/sesi/${event.id}/kehadiran',
                          ),
                        ),
                        const SizedBox(height: 14),
                        YbGroup(children: [_noteRow(context, event)]),
                      ] else ...[
                        if (!event.attendanceSaved) ...[
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: YbColors.warningSoft,
                              borderRadius: BorderRadius.circular(YbRadius.lg),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Kehadiran belum dicatat',
                                  style: YbText.body(weight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Di sini baru yang sudah punya tagihan. Setelah sesi, catat kehadiran supaya yang datang tanpa bayar bisa ditagih.',
                                  style: YbText.label(color: YbColors.ink),
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton(
                                  onPressed: () => context.pushReplacement(
                                    '/sesi/${event.id}/kehadiran',
                                  ),
                                  child: const Text('Catat kehadiran'),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        _DuesSummary(
                          collected: event.collected,
                          outstanding: event.outstanding,
                        ),
                        const SizedBox(height: 10),
                        YbGroup(
                          children: [
                            if (sys.timing == DuesTiming.perOrang &&
                                event.attendanceSaved)
                              YbListRow(
                                icon: Icons.edit_note_rounded,
                                title: event.billsSent
                                    ? 'Ubah pemakaian'
                                    : 'Catat pemakaian',
                                subtitle: event.billsSent
                                    ? 'Tagihan sudah dikirim ke pemain'
                                    : 'Match dan shuttlecock tiap pemain, lalu kirim tagihan',
                                onTap: () =>
                                    context.push('/sesi/${event.id}/pemakaian'),
                              ),
                            _noteRow(context, event),
                          ],
                        ),
                        if (sys.timing == DuesTiming.setelahTetap &&
                            event.attendanceSaved &&
                            event.unbilledAttendees.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            onPressed: () => ref
                                .read(manageProvider.notifier)
                                .billAttendees(event.id),
                            icon: const Icon(
                              Icons.receipt_long_outlined,
                              size: 20,
                            ),
                            label: Text(
                              'Tagih ${event.unbilledAttendees.length} yang hadir',
                            ),
                          ),
                        ],
                        if (rows.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            'Tekan nominal untuk mengubahnya per orang.',
                            style: YbText.label(),
                          ),
                        ],
                        for (final (title, group) in [
                          ('Belum bayar', unpaid),
                          ('Batal ikut', cancelled),
                          ('Tanpa iuran', free),
                          ('Sudah beres', settled),
                        ])
                          if (group.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            Text(
                              '$title (${group.length})',
                              style: YbText.display(size: 17),
                            ),
                            const SizedBox(height: 8),
                            YbPagedGroup<(Member, Due)>(
                              // Kelompok lain bisa muncul atau hilang di atasnya;
                              // halamannya tidak boleh tertukar.
                              key: ValueKey(title),
                              items: group,
                              itemBuilder: (row) {
                                final (member, due) = row;
                                final recorded = event.dues.containsKey(
                                  member.id,
                                );
                                return _DueRow(
                                  member: member,
                                  due: due,
                                  now: now,
                                  ended: event.end,
                                  late: due.remindable
                                      ? state.duesSystem
                                            .deadlineOf(event, due)
                                            .lateDays(now)
                                      : null,
                                  hasServer: hasServer,
                                  onRemind: recorded && due.remindable
                                      ? () =>
                                            _remind(context, event, member, due)
                                      : null,
                                  onEditAmount: () =>
                                      _editAmount(context, event, member, due),
                                  onPay: due.free
                                      ? null
                                      : () => _pay(context, event, member, due),
                                  onUnpay: () =>
                                      _unmarkPaid(context, event, member, due),
                                  onCheck: () => showProofReviewSheet(
                                    context,
                                    event: event,
                                    member: member,
                                  ),
                                );
                              },
                            ),
                          ],
                      ],
                    ],
                  ),
                ),
              ),
              bar: event.remindableCount == 0
                  ? null
                  : BottomActionBar(
                      key: _bar,
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () =>
                                showReminderSheet(context, eventId: event.id),
                            icon: const Icon(
                              Icons.notifications_active_outlined,
                              size: 20,
                            ),
                            label: Text(
                              'Ingatkan semua (${event.remindableCount})',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Satu baris iuran. Susunannya selalu sama supaya tingginya tidak
/// berbeda-beda: nama dan nominal di atas, tombol selebar baris di bawah.
class _DueRow extends StatelessWidget {
  const _DueRow({
    required this.member,
    required this.due,
    required this.now,
    required this.ended,
    required this.late,
    required this.hasServer,
    required this.onRemind,
    required this.onEditAmount,
    required this.onPay,
    required this.onUnpay,
    required this.onCheck,
  });

  final Member member;
  final Due due;
  final DateTime now;

  /// Akhir sesinya.
  final DateTime ended;

  /// Lewat batas bayar berapa hari, null kalau belum lewat atau sudah beres.
  final int? late;

  /// Pengingat otomatis hanya ada kalau app tersambung ke server.
  final bool hasServer;

  /// Null kalau iuran ini tidak perlu diingatkan (lunas, bukti terkirim).
  final VoidCallback? onRemind;
  final VoidCallback onEditAmount;

  /// Null kalau iurannya Rp0, jadi tidak ada yang perlu ditandai.
  final VoidCallback? onPay;
  final VoidCallback onUnpay;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final reminded = onRemind != null && due.remindedAt != null;
    final status = [
      if (late case final late?) lateText(late),
      if (reminded) 'diingatkan ${reminderAgo(due.remindedAt!, now)}',
      if (due.cancelledAt != null || due.refund != null)
        'batal ikut'
      else if (due.paid)
        due.paidByTransfer
            ? due.proofPaths.isEmpty
                  ? 'lunas transfer, tanpa bukti'
                  : 'lunas transfer'
            : due.partProofs.isNotEmpty
            ? 'lunas transfer dan tunai'
            : 'lunas tunai',
      if (due.awaitingCheck)
        due.received > 0 ? 'bukti tambahan dikirim' : 'bukti dikirim',
      if (!due.paid && due.proof?.status == ProofStatus.ditolak)
        'bukti ditolak',
      if (due.isShort) 'kurang ${formatRupiah(due.remaining)}',
    ].join(' · ');
    final auto = onRemind == null
        ? null
        : autoReminderLabel(due, now, ended: ended);
    // Keadaan sekarang lebih berguna daripada jenis member, jadi jenisnya
    // mengalah kalau sudah ada keterangan pengingat.
    final details = [
      if (status.isEmpty && auto == null)
        member.typeShort
      else if (status.isNotEmpty)
        _capital(reminded ? status : '$status · ${member.typeShort}'),
      ?auto,
    ];
    final buttons = _buttons(context);
    final name = Text(
      member.name,
      style: YbText.body(size: 16, weight: FontWeight.w700),
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
    );
    final amount = InkWell(
      onTap: onEditAmount,
      borderRadius: BorderRadius.circular(YbRadius.sm),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: ybMinTap, maxWidth: 144),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatRupiah(due.amount),
                  style: YbText.score(size: 20),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.edit_outlined, size: 16, color: YbColors.muted),
          ],
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Layar kecil berhuruf besar: nominalnya turun ke bawah nama,
          // supaya nama itu tidak terjepit.
          if (ybCompact(context)) ...[
            name,
            Align(alignment: Alignment.centerLeft, child: amount),
          ] else
            Row(
              children: [
                Expanded(child: name),
                const SizedBox(width: 12),
                amount,
              ],
            ),
          // Selebar baris, supaya keterangannya terbaca utuh di layar kecil.
          for (final line in details) Text(line, style: YbText.label()),
          if (buttons.isNotEmpty) ...[
            const SizedBox(height: 10),
            // Tombol sebaris selalu sama lebar dan sama tinggi.
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, button) in buttons.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(child: button),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buttons(BuildContext context) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      ),
    );
    if (due.refund case final refund?) {
      return [
        OutlinedButton(
          style: style,
          onPressed: () => context.push('/kelola/pembatalan'),
          child: Text(switch (refund.status) {
            RefundStatus.selesai => 'Dikembalikan',
            RefundStatus.tidakKembali => 'Tidak kembali',
            _ => 'Pengembalian',
          }, textAlign: TextAlign.center),
        ),
      ];
    }
    if (due.paid) {
      final proofs = [
        ...due.partProofs,
        if (due.proof case final p? when p.status == ProofStatus.disetujui)
          p.path,
      ];
      return [
        if (proofs.isNotEmpty)
          OutlinedButton(
            style: style,
            onPressed: () => showPhotoViewer(context, proofs),
            child: const Text('Lihat bukti', textAlign: TextAlign.center),
          ),
        OutlinedButton(
          style: style,
          onPressed: onUnpay,
          child: const Text('Batalkan lunas', textAlign: TextAlign.center),
        ),
      ];
    }
    if (due.awaitingCheck) {
      return [
        FilledButton(
          style: style,
          onPressed: onCheck,
          child: const Text('Cek bukti', textAlign: TextAlign.center),
        ),
      ];
    }
    return [
      if (onRemind != null) _remindButton(style),
      if (onPay != null)
        OutlinedButton(
          style: style,
          onPressed: onPay,
          child: const Text('Tandai lunas', textAlign: TextAlign.center),
        ),
    ];
  }

  /// Tombol Ingatkan. Yang punya akun: membuka lembar pengingat, juga selama
  /// jeda. Yang tidak: membuka WhatsApp, dan selama jeda tombolnya mati sambil
  /// menyebut kapan bisa ditekan lagi.
  Widget _remindButton(ButtonStyle style) {
    final recent = due.remindedRecently(now);
    final again = due.remindedAt != null;
    final String label;
    if (member.account != null) {
      label = recent && hasServer || due.remindNextAt != null
          ? 'Atur pengingat'
          : again
          ? 'Ingatkan lagi'
          : 'Ingatkan';
    } else if (recent) {
      return OutlinedButton(
        style: style.merge(_waitingStyle),
        onPressed: null,
        child: Text(
          _capital(remindAgainLabel(due.remindAgainAt!, now)),
          textAlign: TextAlign.center,
        ),
      );
    } else {
      label = again ? 'WhatsApp lagi' : 'Chat WhatsApp';
    }
    return OutlinedButton(
      style: style,
      onPressed: onRemind,
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}

/// Tombol yang masih dalam jeda memuat waktu, jadi tulisannya harus terbaca.
/// Tandanya mati ada di dasarnya yang rata dan tanpa garis tepi tegas.
final _waitingStyle = ButtonStyle(
  foregroundColor: WidgetStateProperty.resolveWith((_) => YbColors.ink),
  backgroundColor: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.disabled) ? YbColors.line : null,
  ),
);

String _capital(String text) => text[0].toUpperCase() + text.substring(1);

/// "baru saja", "3 jam lalu", atau "2 hari lalu".
String reminderAgo(DateTime at, DateTime now) {
  final d = now.difference(at);
  if (d.inMinutes < 60) return 'baru saja';
  if (d.inHours < 24) return '${d.inHours} jam lalu';
  return '${d.inDays} hari lalu';
}

/// K19 Cek bukti transfer dari member.
Future<void> showProofReviewSheet(
  BuildContext context, {
  required SessionEvent event,
  required Member member,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (_) => _ProofReviewSheet(eventId: event.id, memberId: member.id),
);

/// Alasan yang paling sering, supaya pengurus tidak perlu mengetik.
const proofRejectReasons = [
  'Fotonya salah',
  'Foto tidak terbaca',
  'Transfer belum masuk',
];

class _ProofReviewSheet extends ConsumerStatefulWidget {
  const _ProofReviewSheet({required this.eventId, required this.memberId});

  final String eventId;
  final String memberId;

  @override
  ConsumerState<_ProofReviewSheet> createState() => _ProofReviewSheetState();
}

/// Yang sedang dikerjakan pengurus di lembar cek bukti.
enum _ReviewStep { choose, short, reject }

class _ProofReviewSheetState extends ConsumerState<_ProofReviewSheet> {
  final _reason = TextEditingController();
  final _money = TextEditingController();
  var _step = _ReviewStep.choose;
  String? _reasonError;
  String? _moneyError;

  @override
  void dispose() {
    _reason.dispose();
    _money.dispose();
    super.dispose();
  }

  /// Satu transfer bisa untuk beberapa sesi ([transfer]): semuanya disetujui
  /// atau ditolak sekaligus.
  void _approve(Member member, List<(SessionEvent, Due)> transfer) {
    final notifier = ref.read(manageProvider.notifier);
    for (final (e, _) in transfer) {
      notifier.approveProof(e.id, member.id);
    }
    _close(
      transfer.length > 1
          ? 'Bukti ${member.name} disetujui, ${transfer.length} iuran lunas'
          : 'Bukti ${member.name} disetujui, iuran lunas',
      member,
      transfer,
    );
  }

  /// Uangnya masuk, tapi kurang dari [owed]. Fotonya tetap disimpan dan member
  /// cukup menambah satu bukti untuk sisanya.
  void _short(Member member, List<(SessionEvent, Due)> transfer, int owed) {
    final money = parseRupiah(_money.text);
    final error = money == null || money == 0
        ? 'Isi berapa yang masuk. Kalau belum ada, pilih Tolak.'
        : money == owed
        ? 'Itu sudah pas. Kembali, lalu pilih Setujui.'
        : money > owed
        ? 'Lebih dari ${formatRupiah(owed)}. Kembali, lalu pilih Setujui.'
        : null;
    if (error != null) {
      setState(() => _moneyError = error);
      return;
    }
    ref
        .read(manageProvider.notifier)
        .markShort(widget.eventId, member.id, money!);
    _close(
      '${formatRupiah(money)} dicatat. ${member.name} diminta menambah '
      '${formatRupiah(owed - money)}.',
      member,
      transfer,
    );
  }

  /// Menutup lembar dengan pesan yang bisa dibatalkan.
  void _close(
    String message,
    Member member,
    List<(SessionEvent, Due)> transfer,
  ) {
    final notifier = ref.read(manageProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 4),
          // Tanpa ini, pesan bertombol tidak pernah hilang sendiri.
          persist: false,
          action: SnackBarAction(
            label: 'Batalkan',
            textColor: YbColors.accent,
            onPressed: () {
              for (final (e, previous) in transfer) {
                notifier.setDue(e.id, member.id, previous);
              }
            },
          ),
        ),
      );
  }

  void _reject(Member member, List<(SessionEvent, Due)> transfer) {
    final reason = _reason.text.trim();
    if (reason.length < 4) {
      setState(
        () => _reasonError =
            'Tulis alasannya supaya member tahu apa yang perlu diperbaiki.',
      );
      return;
    }
    final notifier = ref.read(manageProvider.notifier);
    for (final (e, _) in transfer) {
      notifier.rejectProof(e.id, member.id, reason);
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Bukti ${member.name} ditolak. Dia bisa mengirim bukti baru.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final event = state.eventById(widget.eventId);
    final member = state.memberById(widget.memberId);
    final due = event?.dues[widget.memberId];
    final proof = due?.proof;

    if (event == null || member == null || due == null || proof == null) {
      return const SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: YbEmptyState(
            look: YbCardLook.edged,
            icon: Icons.receipt_long_outlined,
            title: 'Bukti ini sudah tidak ada',
            message: 'Mungkin sesi atau membernya sudah dihapus.',
          ),
        ),
      );
    }

    final now = ref.read(nowProvider)();
    final transfer = state.sameTransfer(widget.eventId, member.id);
    final several = transfer.length > 1;
    final total = transfer.fold(0, (sum, t) => sum + t.$2.amount);
    final received = transfer.fold(0, (sum, t) => sum + t.$2.received);
    final owed = transfer.fold(0, (sum, t) => sum + t.$2.remaining);
    // Satu foto disimpan di tiap sesi dengan nama yang sama.
    final photos = {
      for (final (_, d) in transfer)
        for (final path in d.proofPaths)
          path.split(RegExp(r'[/\\]')).last: path,
    }.values.toList();
    // Yang baru dikirim selalu paling akhir.
    photos
      ..remove(proof.path)
      ..removeWhere((p) => p.endsWith('/${proof.fileName}'))
      ..add(proof.path);

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          12 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Cek bukti transfer', style: YbText.display(size: 22)),
            const SizedBox(height: 4),
            Text(
              several
                  ? '${member.name} · satu transfer untuk ${transfer.length} sesi'
                  : '${member.name} · ${event.title}, ${formatSessionDate(event.start, now)}',
              style: YbText.label(),
            ),
            const SizedBox(height: 12),
            _ProofPhotos(photos),
            const SizedBox(height: 12),
            if (several) ...[
              for (final (e, d) in transfer)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${e.title}, ${formatSessionDate(e.start, now)}',
                          style: YbText.body(size: 14),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        formatRupiah(d.amount),
                        style: YbText.body(size: 14, weight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              Divider(height: 14, color: YbColors.line),
            ],
            if (received > 0) ...[
              _SumLine(several ? 'Jumlah iuran' : 'Iuran', total),
              const SizedBox(height: 4),
              _SumLine('Sudah masuk', received),
              const SizedBox(height: 4),
            ],
            _SumLine(
              received > 0
                  ? 'Harus masuk sekarang'
                  : several
                  ? 'Jumlah yang harus dibayar'
                  : 'Iuran yang harus dibayar',
              owed,
              big: true,
            ),
            const SizedBox(height: 4),
            Text(
              received > 0
                  ? 'Cocokkan bukti yang baru dengan mutasi rekeningmu.'
                  : 'Cocokkan nominal dan nama pengirim dengan mutasi rekeningmu sebelum menyetujui.',
              style: YbText.label(),
            ),
            const SizedBox(height: 16),
            if (_step == _ReviewStep.short) ...[
              FieldLabel(
                received > 0
                    ? 'Uang yang masuk dari bukti baru'
                    : 'Uang yang masuk',
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _money,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter()],
                onChanged: (_) => setState(() => _moneyError = null),
                onSubmitted: (_) => _short(member, transfer, owed),
                decoration: rupiahDecoration().copyWith(
                  errorText: _moneyError,
                  errorMaxLines: 3,
                ),
              ),
              if (parseRupiah(_money.text) case final money?
                  when money > 0 && money < owed) ...[
                const SizedBox(height: 10),
                _SumLine('Masih kurang', owed - money, big: true),
              ],
              const SizedBox(height: 14),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () =>
                            setState(() => _step = _ReviewStep.choose),
                        child: const Text('Kembali'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _short(member, transfer, owed),
                        child: const Text('Minta sisanya'),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (_step == _ReviewStep.reject) ...[
              const FieldLabel('Alasan menolak'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in proofRejectReasons)
                    YbChoiceChip(
                      label: r,
                      selected: _reason.text == r,
                      onTap: () => setState(() {
                        _reason.text = r;
                        _reasonError = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _reason,
                minLines: 1,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() => _reasonError = null),
                decoration: InputDecoration(
                  hintText: 'Atau tulis alasan sendiri',
                  errorText: _reasonError,
                  errorMaxLines: 2,
                ),
              ),
              const SizedBox(height: 12),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () =>
                            setState(() => _step = _ReviewStep.choose),
                        child: const Text('Batal'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => _reject(member, transfer),
                        child: const Text('Tolak bukti'),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              FilledButton(
                onPressed: () => _approve(member, transfer),
                child: const Text('Setujui, lunas'),
              ),
              const SizedBox(height: 10),
              // Tombol sebaris selalu sama tinggi, juga kalau tulisannya
              // turun baris.
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                        ),
                        onPressed: () =>
                            setState(() => _step = _ReviewStep.short),
                        child: const Text(
                          'Uangnya kurang',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () =>
                            setState(() => _step = _ReviewStep.reject),
                        child: const Text('Tolak'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Foto bukti yang dicek. Kalau sebelumnya sudah ada yang masuk sebagian,
/// semua fotonya berdampingan dan yang baru paling kanan.
class _ProofPhotos extends StatelessWidget {
  const _ProofPhotos(this.paths);

  final List<String> paths;

  @override
  Widget build(BuildContext context) {
    Widget photo(int i) => ClipRRect(
      borderRadius: BorderRadius.circular(YbRadius.md),
      child: Semantics(
        button: true,
        label: paths.length > 1
            ? 'Perbesar bukti transfer ke-${i + 1}'
            : 'Perbesar bukti transfer',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => showPhotoViewer(context, paths, initialIndex: i),
          child: YbPhoto(
            path: paths[i],
            fit: BoxFit.contain,
            fallback: const PhotoPlaceholder(icon: Icons.receipt_long_outlined),
          ),
        ),
      ),
    );

    if (paths.length == 1) return SizedBox(height: 220, child: photo(0));
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        // Bukti yang baru langsung terlihat walau fotonya banyak.
        reverse: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < paths.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              SizedBox(
                width: (box.maxWidth - 10) / 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: 200, child: photo(i)),
                    const SizedBox(height: 6),
                    Text(
                      i == paths.length - 1 ? 'Bukti baru' : 'Sudah dihitung',
                      style: YbText.label(),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Satu baris hitungan: keterangan di kiri, nominal di kanan.
class _SumLine extends StatelessWidget {
  const _SumLine(this.label, this.amount, {this.big = false});

  final String label;
  final int amount;
  final bool big;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label, style: YbText.label())),
      const SizedBox(width: 12),
      Text(
        formatRupiah(amount),
        style: big
            ? YbText.display(size: 18)
            : YbText.body(size: 14, weight: FontWeight.w600),
      ),
    ],
  );
}
