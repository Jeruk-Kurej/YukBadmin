import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/photo_upload.dart';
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
import 'manage_shell.dart' show formatSessionDate;
import 'pb_picker.dart';
import '../../pb_plus/pb_plus_widgets.dart' show PlusRowTrailing;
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
                YbGroup(
                  look: YbCardLook.edged,
                  children: [
                    for (final e in sessions)
                      YbListRow(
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
                            ? const YbStatusText(
                                'Lunas',
                                tone: YbTagTone.success,
                              )
                            : YbStatusText(
                                '${e.unpaidCount} belum',
                                tone: YbTagTone.warning,
                              ),
                      ),
                  ],
                ),
              ],
            ],
            const SizedBox(height: 24),
            YbGroup(
              look: YbCardLook.edged,
              children: [
                YbListRow(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Laporan kas',
                  trailing: const PlusRowTrailing(),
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
    Widget amount(String label, int value, Color valueColor, Color dot) =>
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      style: YbText.body(
                        size: 13,
                        color: YbColors.onNight.withValues(alpha: 0.75),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: YbRollingText(
                  formatRupiah(value),
                  style: YbText.score(size: 30, color: valueColor),
                ),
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
          Row(
            children: [
              amount('Terkumpul', collected, YbColors.accent, YbColors.accent),
              const SizedBox(width: 16),
              amount(
                'Belum masuk',
                outstanding,
                YbColors.onNight,
                YbColors.onNight,
              ),
            ],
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
class SessionDuesPage extends ConsumerWidget {
  const SessionDuesPage({super.key, required this.eventId});

  final String eventId;

  Future<void> _editAmount(
    BuildContext context,
    WidgetRef ref,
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
              decoration: const InputDecoration(
                prefixText: 'Rp ',
                helperText: 'Termasuk shuttlecock yang dipakai, kalau ada.',
                helperMaxLines: 2,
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
      ref
          .read(manageProvider.notifier)
          .setDue(event.id, member.id, due.copyWith(amount: amount));
    }
  }

  /// Satu tombol untuk semua orang; cara bayarnya dipilih setelah ditekan.
  /// Transfer baru lunas setelah buktinya dilampirkan.
  Future<void> _pay(
    BuildContext context,
    WidgetRef ref,
    SessionEvent event,
    Member member,
    Due? previous,
    int amount,
  ) async {
    final method = await showYbActionSheet<PayMethod>(
      context,
      title: 'Iuran ${member.name}',
      message: '${formatRupiah(amount)}. Dibayar dengan apa?',
      actions: [
        (label: 'Tunai', value: PayMethod.tunai),
        (label: 'Transfer, lampirkan bukti', value: PayMethod.transfer),
      ],
    );
    if (method == null || !context.mounted) return;
    final notifier = ref.read(manageProvider.notifier);
    if (method == PayMethod.tunai) {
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
    WidgetRef ref,
    SessionEvent event,
    Member member,
    Due due,
  ) async {
    final ok = await confirmDestructive(
      context,
      title: 'Tandai belum lunas?',
      message:
          '${member.name} akan kembali tercatat belum bayar ${formatRupiah(due.amount)}.',
      confirmLabel: 'Tandai belum lunas',
      cancelLabel: 'Tetap lunas',
    );
    if (ok) {
      ref.read(manageProvider.notifier).setPaid(event.id, member.id, false);
    }
  }

  /// Ingatkan satu member. Yang punya akun dikirimi notifikasi di app; yang
  /// tidak, WhatsApp dibuka dengan pesan yang sudah terisi.
  Future<void> _remind(
    BuildContext context,
    WidgetRef ref,
    SessionEvent event,
    Member member,
    Due due,
  ) async {
    final notifier = ref.read(manageProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final first = member.name.split(' ').first;
    if (member.account != null) {
      notifier.remind(event.id, member.id);
      messenger.showSnackBar(
        SnackBar(content: Text('Pengingat dikirim ke $first')),
      );
      return;
    }
    final pb = ref.read(manageProvider).pb;
    final message = fillReminder(
      reminderTemplate(pb?.name ?? 'PB', event),
      member,
      due,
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

  /// Ingatkan semua: notifikasi langsung ke yang punya akun, lalu yang tanpa
  /// akun dibuka di halaman WhatsApp.
  void _remindAll(BuildContext context, WidgetRef ref, SessionEvent event) {
    final r = ref.read(manageProvider.notifier).remindAll(event.id);
    final parts = [
      if (r.sent.isNotEmpty) '${r.sent.length} pengingat terkirim',
      if (r.recent.isNotEmpty)
        '${r.recent.length} dilewati karena baru diingatkan',
      if (r.noAccount.isNotEmpty) '${r.noAccount.length} belum punya akun',
    ];
    if (parts.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(parts.join(' · '))));
    }
    if (r.noAccount.isNotEmpty) {
      context.push('/sesi/${event.id}/pengingat');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final event = state.eventById(eventId);
    if (event == null) return const MissingSession();

    final now = ref.watch(nowProvider)();
    final fee = state.pb?.feePerSession ?? 0;
    // Satu daftar untuk semua orang. Sebelum kehadiran dicatat, member yang
    // belum punya tagihan ikut tampil supaya bisa ditandai kalau sudah bayar.
    final rows = <(Member, Due?)>[
      for (final entry in event.dues.entries)
        if (state.memberById(entry.key) case final member?)
          (member, entry.value),
      if (!event.attendanceSaved)
        for (final m in state.members)
          if (!event.dues.containsKey(m.id)) (m, null),
    ];
    // Yang buktinya perlu dicek paling atas, sisanya menurut nama.
    rows.sort((a, b) {
      final checking =
          ((b.$2?.awaitingCheck ?? false) ? 1 : 0) -
          ((a.$2?.awaitingCheck ?? false) ? 1 : 0);
      return checking != 0
          ? checking
          : a.$1.name.toLowerCase().compareTo(b.$1.name.toLowerCase());
    });
    // Yang belum punya tagihan ikut iuran PB, kecuali kalau iurannya dihitung
    // dari pemakaian: nominalnya memang belum diketahui.
    final freeByDefault =
        fee == 0 && state.duesSystem.timing != DuesTiming.perOrang;
    bool isFree(Due? due) => due?.free ?? freeByDefault;
    final unpaid = [
      for (final r in rows)
        if (!(r.$2?.paid ?? false) && r.$2?.refund == null && !isFree(r.$2)) r,
    ];
    final free = [
      for (final r in rows)
        if (isFree(r.$2)) r,
    ];
    final settled = [
      for (final r in rows)
        if ((r.$2?.paid ?? false) || r.$2?.refund != null) r,
    ];

    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Iuran sesi',
          trailing: YbTag(
            event.shortLabel,
            tone: YbTagTone.accent,
            icon: Icons.schedule,
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: YbGlassBottomLayout(
            // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
            body: Builder(
              builder: (context) => ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  ybScrollBottom(context, 20),
                ),
                children: [
                  if (state.members.isEmpty)
                    YbEmptyState(
                      look: YbCardLook.edged,
                      icon: Icons.people_outline,
                      title: 'Belum ada member',
                      message:
                          'Tambah member dulu, lalu catat iurannya di sini.',
                      actionLabel: 'Tambah member',
                      onAction: () => context.push('/member/baru'),
                    )
                  else ...[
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
                              'Yang sudah bayar bisa ditandai sekarang. Setelah sesi, catat kehadiran supaya yang datang tanpa bayar ikut tertagih.',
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
                    if (state.duesSystem.timing == DuesTiming.perOrang &&
                        event.attendanceSaved) ...[
                      const SizedBox(height: 10),
                      YbGroup(
                        children: [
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
                        ],
                      ),
                    ],
                    if (state.duesSystem.timing == DuesTiming.setelahTetap &&
                        event.attendanceSaved &&
                        event.unbilledAttendees.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: () => ref
                            .read(manageProvider.notifier)
                            .billAttendees(event.id),
                        icon: const Icon(Icons.receipt_long_outlined, size: 20),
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
                        YbGroup(
                          look: YbCardLook.edged,
                          children: [
                            for (final (member, due) in group)
                              _DueRow(
                                member: member,
                                due: due,
                                fee: fee,
                                now: now,
                                onRemind: due == null || !due.remindable
                                    ? null
                                    : () => _remind(
                                        context,
                                        ref,
                                        event,
                                        member,
                                        due,
                                      ),
                                onEditAmount: due == null
                                    ? null
                                    : () => _editAmount(
                                        context,
                                        ref,
                                        event,
                                        member,
                                        due,
                                      ),
                                onPay: isFree(due)
                                    ? null
                                    : () => _pay(
                                        context,
                                        ref,
                                        event,
                                        member,
                                        due,
                                        due?.amount ?? fee,
                                      ),
                                onUnpay: () => _unmarkPaid(
                                  context,
                                  ref,
                                  event,
                                  member,
                                  due!,
                                ),
                                onCheck: () => showProofReviewSheet(
                                  context,
                                  event: event,
                                  member: member,
                                ),
                              ),
                          ],
                        ),
                      ],
                  ],
                ],
              ),
            ),
            bar: event.remindableCount == 0
                ? null
                : BottomActionBar(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _remindAll(context, ref, event),
                          icon: const Icon(
                            Icons.notifications_active_outlined,
                            size: 20,
                          ),
                          label: Text(
                            'Ingatkan semua (${event.remindableCount})',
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

/// Cara bayar yang dipilih saat menandai lunas.
enum PayMethod { tunai, transfer }

/// Satu baris iuran. Susunannya selalu sama supaya tingginya tidak
/// berbeda-beda: nama dan nominal di atas, tombol selebar baris di bawah.
class _DueRow extends StatelessWidget {
  const _DueRow({
    required this.member,
    required this.due,
    required this.fee,
    required this.now,
    required this.onRemind,
    required this.onEditAmount,
    required this.onPay,
    required this.onUnpay,
    required this.onCheck,
  });

  final Member member;

  /// Null kalau member belum punya tagihan di sesi ini.
  final Due? due;
  final int fee;
  final DateTime now;

  /// Null kalau iuran ini tidak perlu diingatkan (lunas, bukti terkirim).
  final VoidCallback? onRemind;
  final VoidCallback? onEditAmount;

  /// Null kalau iurannya Rp0, jadi tidak ada yang perlu ditandai.
  final VoidCallback? onPay;
  final VoidCallback onUnpay;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final due = this.due;
    final detail = [
      member.typeShort,
      if (due != null) ...[
        if (due.cancelledAt != null || due.refund != null)
          'batal ikut'
        else if (due.paid)
          due.paidByTransfer ? 'lunas transfer' : 'lunas tunai',
        if (due.awaitingCheck) 'bukti dikirim',
        if (!due.paid && due.proof?.status == ProofStatus.ditolak)
          'bukti ditolak',
        if (onRemind != null && due.remindedAt != null)
          'diingatkan ${reminderAgo(due.remindedAt!, now)}',
      ],
    ].join(' · ');
    final buttons = _buttons(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.name,
                      style: YbText.body(size: 16, weight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      detail,
                      style: YbText.label(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              InkWell(
                onTap: onEditAmount,
                borderRadius: BorderRadius.circular(YbRadius.sm),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: ybMinTap,
                    maxWidth: 144,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            formatRupiah(due?.amount ?? fee),
                            style: YbText.score(size: 20),
                          ),
                        ),
                      ),
                      if (onEditAmount != null) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.edit_outlined,
                          size: 16,
                          color: YbColors.muted,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (buttons.isNotEmpty) ...[
            const SizedBox(height: 8),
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
    final due = this.due;
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      ),
    );
    if (due?.refund case final refund?) {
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
    if (due?.paid ?? false) {
      final proof = due!.paidByTransfer ? due.proof!.path : null;
      return [
        if (proof != null)
          OutlinedButton(
            style: style,
            onPressed: () => showPhotoViewer(context, [proof]),
            child: const Text('Lihat bukti', textAlign: TextAlign.center),
          ),
        OutlinedButton(
          style: style,
          onPressed: onUnpay,
          child: const Text('Batalkan lunas', textAlign: TextAlign.center),
        ),
      ];
    }
    if (due?.awaitingCheck ?? false) {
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

  /// Tombol Ingatkan. Lewat app kalau member punya akun, lewat WhatsApp kalau
  /// tidak. Setelah diingatkan, tombolnya mati sampai lewat sehari.
  Widget _remindButton(ButtonStyle style) {
    final recent = due?.remindedRecently(now) ?? false;
    final viaApp = member.account != null;
    return OutlinedButton(
      style: style,
      onPressed: recent ? null : onRemind,
      child: Text(
        recent
            ? 'Sudah diingatkan'
            : viaApp
            ? 'Ingatkan'
            : 'Chat WhatsApp',
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// Isi pesan pengingat bawaan. {nama} dan {nominal} diganti per penerima.
String reminderTemplate(String pbName, SessionEvent event) =>
    'Halo {nama}, iuran $pbName untuk sesi ${formatDate(event.start)} '
    'sebesar {nominal} belum kami terima. Mohon dibayar ya. Terima kasih.';

String fillReminder(String template, Member member, Due due) => template
    .replaceAll('{nama}', member.name.split(' ').first)
    .replaceAll('{nominal}', formatRupiah(due.amount));

/// "baru saja", "3 jam lalu", atau "2 hari lalu".
String reminderAgo(DateTime at, DateTime now) {
  final d = now.difference(at);
  if (d.inMinutes < 60) return 'baru saja';
  if (d.inHours < 24) return '${d.inHours} jam lalu';
  return '${d.inDays} hari lalu';
}

/// K10 Kirim pengingat lewat WhatsApp, untuk member tanpa akun. WhatsApp dibuka per orang, karena satu pesan hanya
/// bisa dikirim ke satu nomor.
class ReminderPage extends ConsumerStatefulWidget {
  const ReminderPage({super.key, required this.eventId});

  final String eventId;

  @override
  ConsumerState<ReminderPage> createState() => _ReminderPageState();
}

class _ReminderPageState extends ConsumerState<ReminderPage> {
  // Dibuat di initState, bukan malas: kalau baru dibuat saat dispose, ref
  // sudah tidak boleh dipakai.
  late final TextEditingController _message;
  final _sent = <String>{};

  @override
  void initState() {
    super.initState();
    _message = TextEditingController(text: _defaultMessage());
  }

  String _defaultMessage() {
    final state = ref.read(manageProvider);
    final event = state.eventById(widget.eventId);
    final pb = state.pb;
    if (event == null || pb == null) return '';
    return reminderTemplate(pb.name, event);
  }

  String _fill(Member member, Due due) =>
      fillReminder(_message.text, member, due);

  Future<void> _send(Member member, Due due) async {
    final ok = await openWhatsApp(member.whatsapp!, _fill(member, due));
    if (!mounted) return;
    if (ok) {
      ref.read(manageProvider.notifier).remind(widget.eventId, member.id);
      setState(() => _sent.add(member.id));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'WhatsApp tidak bisa dibuka. Salin pesannya lalu kirim manual.',
          ),
        ),
      );
    }
  }

  Future<void> _copy(Member member, Due due) async {
    await Clipboard.setData(ClipboardData(text: _fill(member, due)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Pesan untuk ${member.name} disalin')),
    );
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final event = state.eventById(widget.eventId);
    if (event == null) return const MissingSession();

    // Hanya yang belum punya akun: yang punya akun diingatkan lewat app.
    final unpaid = [
      for (final entry in event.dues.entries)
        if (entry.value.remindable)
          if (state.memberById(entry.key) case final member?)
            if (member.account == null) (member, entry.value),
    ];

    return Scaffold(
      body: YbNightLayout(
        header: const YbNightHeader(title: 'Kirim pengingat'),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              if (unpaid.isEmpty)
                YbEmptyState(
                  look: YbCardLook.edged,
                  icon: Icons.check_circle_outline,
                  title: 'Tidak ada yang perlu lewat WhatsApp',
                  message: 'Member yang punya akun diingatkan lewat app. Yang tanpa akun dan belum bayar akan muncul di sini.',
                  actionLabel: 'Kembali',
                  onAction: () => context.pop(),
                )
              else ...[
                Text(
                  'Member di bawah belum punya akun, jadi pengingatnya lewat WhatsApp. Yang punya akun sudah diingatkan lewat app.',
                  style: YbText.body(size: 13, color: YbColors.muted),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Isi pesan',
                        style: YbText.body(weight: FontWeight.w700),
                      ),
                    ),
                    const YbTag('Bisa diubah', tone: YbTagTone.accent),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _message,
                  minLines: 3,
                  maxLines: 6,
                  onChanged: (_) => setState(() {}),
                  style: YbText.body(height: 1.5),
                ),
                const SizedBox(height: 6),
                Text(
                  '{nama} dan {nominal} diganti otomatis untuk tiap penerima.',
                  style: YbText.label(),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text('Penerima', style: YbText.display(size: 17)),
                    ),
                    YbTag('${unpaid.length} orang', tone: YbTagTone.primary),
                  ],
                ),
                const SizedBox(height: 10),
                for (final (member, due) in unpaid) ...[
                  YbCard(
                    look: YbCardLook.edged,
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            YbAvatar(
                              member.initials,
                              size: 40,
                              photoPath: member.photoPath,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    member.name,
                                    style: YbText.body(
                                      size: 15,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    member.whatsapp == null
                                        ? '${formatRupiah(due.amount)} · nomor belum diisi'
                                        : '${formatRupiah(due.amount)} · ${displayWhatsapp(member.whatsapp!)}',
                                    style: YbText.label(),
                                  ),
                                ],
                              ),
                            ),
                            if (_sent.contains(member.id))
                              const YbTag(
                                'Dibuka',
                                tone: YbTagTone.success,
                                icon: Icons.check,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: member.whatsapp == null
                                  ? OutlinedButton(
                                      onPressed: () =>
                                          context.push('/member/${member.id}'),
                                      child: const Text('Isi nomor'),
                                    )
                                  : FilledButton.icon(
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size.fromHeight(44),
                                      ),
                                      onPressed: () => _send(member, due),
                                      icon: const Icon(
                                        Icons.chat_bubble_outline,
                                        size: 18,
                                      ),
                                      label: const Text('WhatsApp'),
                                    ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () => _copy(member, due),
                                icon: const Icon(Icons.copy, size: 16),
                                label: const Text('Salin pesan'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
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
  'Nominal tidak sesuai',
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

class _ProofReviewSheetState extends ConsumerState<_ProofReviewSheet> {
  final _reason = TextEditingController();
  var _rejecting = false;
  String? _reasonError;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _approve(Member member, Due previous) {
    final notifier = ref.read(manageProvider.notifier);
    notifier.approveProof(widget.eventId, member.id);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Bukti ${member.name} disetujui, iuran lunas'),
          duration: const Duration(seconds: 4),
          // Tanpa ini, pesan bertombol tidak pernah hilang sendiri.
          persist: false,
          action: SnackBarAction(
            label: 'Batalkan',
            textColor: YbColors.accent,
            onPressed: () =>
                notifier.setDue(widget.eventId, member.id, previous),
          ),
        ),
      );
  }

  void _reject(Member member) {
    final reason = _reason.text.trim();
    if (reason.length < 4) {
      setState(
        () => _reasonError =
            'Tulis alasannya supaya member tahu apa yang perlu diperbaiki.',
      );
      return;
    }
    ref
        .read(manageProvider.notifier)
        .rejectProof(widget.eventId, member.id, reason);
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
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: YbEmptyState(
            look: YbCardLook.edged,
            icon: Icons.receipt_long_outlined,
            title: 'Bukti ini sudah tidak ada',
            message: 'Mungkin sesi atau membernya sudah dihapus.',
          ),
        ),
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          12 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Cek bukti transfer', style: YbText.display(size: 22)),
            const SizedBox(height: 4),
            Text(
              '${member.name} · ${event.title}, ${formatSessionDate(event.start, ref.read(nowProvider)())}',
              style: YbText.label(),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(YbRadius.md),
              child: SizedBox(
                height: 220,
                child: ZoomablePhoto(
                  paths: [proof.path],
                  label: 'Perbesar bukti transfer',
                  child: YbPhoto(
                    path: proof.path,
                    fit: BoxFit.contain,
                    fallback: const PhotoPlaceholder(
                      icon: Icons.receipt_long_outlined,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Iuran yang harus dibayar',
                    style: YbText.label(),
                  ),
                ),
                Text(formatRupiah(due.amount), style: YbText.display(size: 18)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Cocokkan nominal dan nama pengirim dengan mutasi rekeningmu sebelum menyetujui.',
              style: YbText.label(),
            ),
            const SizedBox(height: 16),
            if (_rejecting) ...[
              Text('Alasan menolak', style: YbText.label()),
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
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setState(() => _rejecting = false),
                      child: const Text('Batal'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => _reject(member),
                      child: const Text('Tolak bukti'),
                    ),
                  ),
                ],
              ),
            ] else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setState(() => _rejecting = true),
                      child: const Text('Tolak'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: () => _approve(member, due),
                      child: const Text('Setujui, lunas'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
