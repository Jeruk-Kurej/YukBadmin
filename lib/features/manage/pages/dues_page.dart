import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/data/photo_upload.dart';
import '../../../core/data/supabase_config.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/fit_text.dart' show YbFitText, ybCompact;
import '../../../core/widgets/half_sheet.dart' show YbSheetHandle, YbSheetTitle;
import '../../../core/widgets/money.dart' show YbBigMoney;
import '../../../core/widgets/action_sheet.dart';
import '../../../app/platform.dart' show ybMinTap;
import '../../../app/theme.dart';
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import '../../account/data/activity_feed.dart' show ageText;
import '../../pb/data/pb_models.dart' show dayNames;
import 'manage_art.dart';
import 'manage_controls.dart';
import 'pb_picker.dart';
import 'reminder_page.dart' show fillReminder, reminderTemplate;
import 'reminder_sheet.dart';
import '../../pb_plus/pb_plus_providers.dart' show managedPlusProvider;
import '../../pb_plus/pb_plus_widgets.dart' show AutoReminderRow;
import 'manage_widgets.dart';
import 'session_page.dart' show MissingSession;

/// Tab Iuran: uang yang belum masuk, hal yang perlu ditindak, lalu daftar
/// sesi yang iurannya sudah tercatat.
class DuesTabPage extends ConsumerStatefulWidget {
  const DuesTabPage({super.key});

  @override
  ConsumerState<DuesTabPage> createState() => _DuesTabPageState();
}

class _DuesTabPageState extends ConsumerState<DuesTabPage> {
  /// Yang perlu ditindak sebelum "Lihat lagi" ditekan.
  static const _few = 3;
  var _all = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final now = ref.watch(nowProvider)();
    final sys = state.duesSystem;
    final sessions = state.events.where((e) => e.dues.isNotEmpty).toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    final todo = _todo(state, sessions, now);
    final failed =
        state.events.isEmpty && ref.watch(manageLoadErrorProvider) != null;
    final empty =
        sessions.isEmpty &&
        todo.isEmpty &&
        state.events.every((e) => e.expenses.isEmpty);

    return YbNightLayout(
      header: YbNightHeader(
        title: 'Iuran',
        back: false,
        trailing: YbNightIconButton(
          icon: Icons.tune_rounded,
          tooltip: 'Sistem iuran',
          onPressed: () => context.push('/kelola/sistem-iuran'),
        ),
        bottom: failed || empty
            ? const Align(alignment: Alignment.centerLeft, child: PbSwitcher())
            : _TabSummary(
                collected: sessions.fold(0, (sum, e) => sum + e.collected),
                outstanding: sessions.fold(0, (sum, e) => sum + e.outstanding),
              ),
      ),
      body: failed
          ? const ManageLoadFailed()
          : empty
          ? YbCourtEmpty(
              title: 'Belum ada iuran tercatat',
              message: sys.timing == DuesTiming.sebelum
                  ? 'Muncul setelah member menjawab ikut atau kehadirannya dicatat.'
                  : 'Muncul setelah kehadiran sebuah sesi dicatat.',
              art: const ManageArtwork(ManageArt.receipt),
              actionLabel: 'Buka jadwal',
              onAction: () => context.go('/kelola/jadwal'),
            )
          : ListView(
              padding: EdgeInsets.only(bottom: ybScrollBottom(context)),
              children: [
                ..._all ? todo : todo.take(_few),
                if (!_all && todo.length > _few)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: YbTextLink(
                      label: 'Lihat ${todo.length - _few} lagi',
                      onPressed: () => setState(() => _all = true),
                    ),
                  ),
                if (sessions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _SessionsHeading(),
                        YbPagedGroup(
                          flat: true,
                          items: sessions,
                          itemBuilder: (e) => _SessionDuesRow(
                            event: e,
                            onTap: () => context.push('/sesi/${e.id}/iuran'),
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
                  child: YbFlatList(
                    children: [
                      YbListRow(
                        flat: true,
                        icon: Icons.insights_rounded,
                        title: 'Laporan kas',
                        subtitle: 'Masuk, keluar, dan perkiraannya',
                        onTap: () => context.push('/kelola/laporan-kas'),
                      ),
                      YbListRow(
                        flat: true,
                        icon: Icons.undo_rounded,
                        title: 'Pembatalan',
                        subtitle: state.refundsToHandle > 0
                            ? '${state.refundsToHandle} perlu diurus'
                            : 'Tidak ada yang perlu diurus',
                        onTap: () => context.push('/kelola/pembatalan'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  /// Yang menunggu pengurus: bukti transfer, sesi yang belum ditagih, dan
  /// uang yang harus dikembalikan.
  List<Widget> _todo(
    ManageState state,
    List<SessionEvent> sessions,
    DateTime now,
  ) {
    final timing = state.duesSystem.timing;
    // Satu transfer bisa untuk beberapa sesi: cukup sekali.
    final seen = <(String, String)>{};
    return [
      for (final e in sessions)
        for (final MapEntry(key: id, value: due) in e.dues.entries)
          if (state.memberById(id) case final member?
              when due.awaitingCheck && seen.add((id, due.proof!.fileName)))
            AttentionBand(
              icon: Icons.receipt_long_outlined,
              title: 'Bukti transfer dari ${member.name}',
              subtitle: [
                formatRupiah(
                  state
                      .sameTransfer(e.id, id)
                      .fold(0, (sum, t) => sum + t.$2.remaining),
                ),
                ageText(due.proof!.sentAt, now),
              ].join(' · '),
              action: 'Cek',
              actionLabel: 'Cek bukti dari ${member.name}',
              onPressed: () =>
                  showProofReviewSheet(context, event: e, member: member),
            ),
      // Dihitung dari pemakaian: sesi yang sudah lewat dan belum ditagih.
      if (timing == DuesTiming.perOrang)
        for (final e in state.past(now))
          if (!e.billsSent && e.attendees.isNotEmpty)
            AttentionBand(
              icon: Icons.edit_note_rounded,
              title: 'Pemakaian belum dicatat',
              subtitle:
                  '${formatFullDate(e.start)} · ${e.attendees.length} hadir',
              action: 'Catat',
              onPressed: () => context.push('/sesi/${e.id}/pemakaian'),
            ),
      // Setelah main, harga tetap: yang hadir tapi belum ditagih.
      if (timing == DuesTiming.setelahTetap)
        for (final e in state.events)
          if (e.attendanceSaved && e.unbilledAttendees.isNotEmpty)
            AttentionBand(
              icon: Icons.payments_outlined,
              title: '${e.unbilledAttendees.length} orang belum ditagih',
              subtitle: formatFullDate(e.start),
              action: 'Tagih',
              onPressed: () => context.push('/sesi/${e.id}/iuran'),
            ),
      if (state.refundsToHandle > 0)
        AttentionBand(
          icon: Icons.undo_rounded,
          title: '${state.refundsToHandle} pembatalan perlu diurus',
          subtitle: 'Uangnya belum dikembalikan',
          action: 'Urus',
          onPressed: () => context.push('/kelola/pembatalan'),
        ),
    ];
  }
}

/// Uang yang belum masuk dari semua sesi, dengan yang sudah terkumpul.
class _TabSummary extends StatelessWidget {
  const _TabSummary({required this.collected, required this.outstanding});

  final int collected;
  final int outstanding;

  @override
  Widget build(BuildContext context) {
    final total = collected + outstanding;
    final ratio = total == 0 ? 0.0 : collected / total;
    final small = YbText.body(size: 13, color: YbBrand.nightMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PbSwitcher(),
        const SizedBox(height: 8),
        Text('Belum masuk', style: small.copyWith(fontSize: 14)),
        YbBigMoney(outstanding, size: 72, color: YbColors.onNight),
        const SizedBox(height: 12),
        Semantics(
          label: '${(ratio * 100).round()} persen iuran sudah masuk',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 10,
              color: YbColors.accent,
              backgroundColor: YbBrand.nightPending,
            ),
          ),
        ),
        const SizedBox(height: 9),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: formatRupiah(collected),
                      style: YbText.body(
                        size: 13,
                        weight: FontWeight.w600,
                        color: YbColors.onNight,
                      ),
                    ),
                    const TextSpan(text: ' sudah terkumpul'),
                  ],
                ),
                style: small,
              ),
              Text('dari ${formatRupiah(total)}', style: small),
            ],
          ),
        ),
      ],
    );
  }
}

/// "Per sesi" dengan arti warna kotaknya.
class _SessionsHeading extends StatelessWidget {
  const _SessionsHeading();

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      const YbSectionTitle('Per sesi'),
      ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            for (final (label, color) in [
              ('lunas', YbColors.success),
              ('belum', YbBrand.dueBar),
            ]) ...[
              _Tick(color, width: 8, height: 12),
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  label,
                  style: YbText.body(size: 12.5, color: YbColors.muted),
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

class _Tick extends StatelessWidget {
  const _Tick(this.color, {this.width = 9, this.height = 15});

  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

/// Satu sesi di tab Iuran: tanggalnya, lalu satu kotak per orang yang
/// ditagih. Hijau sudah lunas, kuning belum.
class _SessionDuesRow extends StatelessWidget {
  const _SessionDuesRow({required this.event, required this.onTap});

  final SessionEvent event;
  final VoidCallback onTap;

  /// Lebih dari ini kotaknya terlalu sempit, jadi digambar sebagai batang.
  static const _maxTicks = 10;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final billed = e.dues.values.where((d) => !d.free).length;
    final unpaid = e.unpaidCount;
    final paid = billed - unpaid;
    final (status, color) = billed == 0
        ? ('Tanpa iuran', YbColors.muted)
        : unpaid == 0
        ? ('Lunas', YbColors.success)
        : ('$unpaid belum', YbColors.warning);
    final below = ybCompact(context);
    final marks = Column(
      crossAxisAlignment: below
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        if (billed > 0)
          billed <= _maxTicks
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 3,
                  children: [
                    for (var i = 0; i < billed; i++)
                      _Tick(i < paid ? YbColors.success : YbBrand.dueBar),
                  ],
                )
              : SizedBox(
                  width: 110,
                  child: Row(
                    spacing: 3,
                    children: [
                      for (final (n, color) in [
                        (paid, YbColors.success),
                        (unpaid, YbBrand.dueBar),
                      ])
                        if (n > 0)
                          Expanded(
                            flex: n,
                            child: _Tick(color, width: double.infinity),
                          ),
                    ],
                  ),
                ),
        const SizedBox(height: 5),
        Text(
          status,
          style: YbText.body(size: 13, weight: FontWeight.w600, color: color),
        ),
      ],
    );
    return Semantics(
      button: true,
      label: '${e.title}, ${formatFullDate(e.start)}, ${e.timeRange}, $status',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        key: ValueKey('iuran-${e.id}'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 30),
                child: Text('${e.start.day}', style: YbText.score(size: 25)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${monthNames[e.start.month - 1]} ${e.start.year}',
                      style: YbText.body(size: 15, weight: FontWeight.w600),
                    ),
                    Text(
                      '${dayNames[e.start.weekday]}, ${e.timeRange}',
                      style: YbText.body(size: 13, color: YbColors.muted),
                    ),
                    if (below) ...[const SizedBox(height: 8), marks],
                  ],
                ),
              ),
              if (!below) ...[const SizedBox(width: 12), marks],
            ],
          ),
        ),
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
            child: Semantics(
              label: 'Nominal iuran',
              child: TextFormField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter()],
                decoration: rupiahDecoration(
                  helper: 'Termasuk shuttlecock yang dipakai, kalau ada.',
                ),
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: (v) {
                  final value = parseRupiah(v ?? '');
                  if (value == null) return 'Isi nominal iuran.';
                  if (value > maxDue) {
                    return 'Nominal terlalu besar, cek lagi.';
                  }
                  return null;
                },
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Batal'),
            ),
            TextButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.of(context).pop(parseRupiah(controller.text));
                }
              },
              child: const Text('Simpan'),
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
        (label: 'Tunai', icon: Icons.payments_outlined, value: PayMethod.tunai),
        (
          label: 'Transfer, lampirkan bukti',
          icon: Icons.receipt_long_outlined,
          value: PayMethod.transfer,
        ),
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
    showYbUndo(
      ScaffoldMessenger.of(context),
      '${member.name} ditandai lunas',
      () => previous == null
          ? notifier.removeDue(event.id, member.id)
          : notifier.setDue(event.id, member.id, previous),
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
    flat: true,
    icon: Icons.photo_camera_outlined,
    title: 'Catat dari foto',
    subtitle: 'Atau tempel daftar dari grup',
    onTap: () => context.push('/sesi/${event.id}/catat-iuran'),
  );

  Widget _expenseRow(BuildContext context, SessionEvent event) => YbListRow(
    flat: true,
    icon: Icons.shopping_bag_outlined,
    title: 'Pengeluaran',
    subtitle: event.expenses.isEmpty
        ? 'Lapangan, shuttlecock, dan lainnya'
        : '${formatRupiah(event.spent)} dari ${event.expenses.length} catatan',
    onTap: () => context.push('/sesi/${event.id}/pengeluaran'),
  );

  /// Ingatkan satu member. Di PB Plus, yang punya akun diingatkan lewat lembar
  /// pengingat. Selain itu WhatsApp dibuka dengan pesan yang sudah terisi.
  Future<void> _remind(
    BuildContext context,
    SessionEvent event,
    Member member,
    Due due,
  ) async {
    if (member.account != null && ref.read(managedPlusProvider)) {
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
                ? 'Nomor WhatsApp $first belum diisi. Isi dulu di data member.'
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
            (m, Due(amount: event.feeFor(state.pb?.feePerSession ?? 0))),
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
    final plus = ref.watch(managedPlusProvider);
    final fee = event.feeFor(state.pb?.feePerSession ?? 0);
    final groups = [
      ('Belum bayar', unpaid),
      ('Batal ikut', cancelled),
      ('Tanpa iuran', free),
      ('Sudah beres', settled),
    ].where((g) => g.$2.isNotEmpty).toList();
    if (state.members.isEmpty || !event.attendanceSaved && rows.isEmpty) {
      return _nothingYet(context, event, state, now);
    }

    final others = [
      if (sys.timing == DuesTiming.perOrang && event.attendanceSaved)
        YbListRow(
          flat: true,
          icon: Icons.edit_note_rounded,
          title: event.billsSent ? 'Ubah pemakaian' : 'Catat pemakaian',
          subtitle: event.billsSent
              ? 'Tagihan sudah dikirim ke pemain'
              : 'Match dan shuttlecock tiap pemain',
          onTap: () => context.push('/sesi/${event.id}/pemakaian'),
        ),
      _noteRow(context, event),
      _expenseRow(context, event),
      if (!plus) const AutoReminderRow(flat: true),
    ];

    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Iuran sesi',
          bottom: _SessionSummary(
            event,
            // Yang menjawab ikut tapi belum punya catatan iuran juga dihitung,
            // supaya kepalanya sama dengan daftar di bawahnya.
            pending: [
              for (final (member, due) in unpaid)
                if (!event.dues.containsKey(member.id)) due.amount,
            ],
          ),
        ),
        body: YbGlassBottomLayout(
          // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
          body: Builder(
            // Bukan ListView: kelompok yang tergulir jauh akan dibuang dan
            // lupa sedang di halaman berapa.
            builder: (context) => SingleChildScrollView(
              padding: EdgeInsets.only(bottom: ybScrollBottom(context, 20)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Sebelum hari sesinya kehadiran memang belum bisa dicatat.
                  if (!event.attendanceSaved && attendanceOpen(event, now))
                    AttentionBand(
                      icon: Icons.fact_check_outlined,
                      title: 'Kehadiran belum dicatat',
                      subtitle: 'Yang datang tanpa bayar belum tertagih.',
                      action: 'Catat',
                      actionLabel: 'Catat kehadiran',
                      onPressed: () =>
                          context.pushReplacement(attendancePath(event, now)),
                    ),
                  if (sys.timing == DuesTiming.setelahTetap &&
                      event.attendanceSaved &&
                      event.unbilledAttendees.isNotEmpty)
                    AttentionBand(
                      icon: Icons.payments_outlined,
                      title:
                          '${event.unbilledAttendees.length} yang hadir belum '
                          'ditagih',
                      subtitle: '${formatRupiah(fee)} per orang',
                      action: 'Tagih',
                      actionLabel:
                          'Tagih ${event.unbilledAttendees.length} yang hadir',
                      onPressed: () => ref
                          .read(manageProvider.notifier)
                          .billAttendees(event.id),
                    ),
                  for (final (title, group) in groups) ...[
                    // Kalau semuanya belum bayar, kepalanya sudah menyebutkan.
                    if (groups.length > 1 || group != unpaid)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                        child: YbSectionTitle('$title (${group.length})'),
                      ),
                    YbPagedGroup<(Member, Due)>(
                      // Kelompok lain bisa muncul atau hilang di atasnya;
                      // halamannya tidak boleh tertukar.
                      key: ValueKey(title),
                      flat: true,
                      items: group,
                      itemBuilder: (row) {
                        final (member, due) = row;
                        final recorded = event.dues.containsKey(member.id);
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
                          viaApp: plus && member.account != null,
                          onRemind: recorded && due.remindable
                              ? () => _remind(context, event, member, due)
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
                    Divider(height: 1, color: YbColors.line),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const YbSectionTitle('Urusan lain'),
                        YbFlatList(children: others),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          bar: event.remindableCount == 0
              ? null
              : BottomActionBar(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => plus
                            ? showReminderSheet(context, eventId: event.id)
                            : context.push('/sesi/${event.id}/pengingat'),
                        icon: Icon(
                          plus
                              ? Icons.notifications_active_outlined
                              : Icons.chat_bubble_outline_rounded,
                          size: 19,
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
    );
  }

  /// Belum ada yang bisa ditagih: membernya belum ada, atau kehadirannya belum
  /// dicatat.
  Widget _nothingYet(
    BuildContext context,
    SessionEvent event,
    ManageState state,
    DateTime now,
  ) {
    final noMembers = state.members.isEmpty;
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Iuran sesi',
          bottom: Text('${event.title}, ${formatFullDate(event.start)}'),
        ),
        body: YbCourtEmpty(
          title: noMembers ? 'Belum ada member' : 'Belum ada yang ditagih',
          message: noMembers
              ? 'Tambah member dulu, lalu catat iurannya di sini.'
              : state.duesSystem.timing == DuesTiming.sebelum
              ? 'Muncul setelah member menjawab ikut atau kehadirannya dicatat.'
              : 'Muncul setelah kehadirannya dicatat.',
          art: const ManageArtwork(ManageArt.receipt),
          actionLabel: noMembers
              ? 'Tambah member'
              : attendanceAction(event, now),
          onAction: () => noMembers
              ? context.push('/member/baru')
              : context.pushReplacement(attendancePath(event, now)),
          children: noMembers
              ? const []
              : [
                  const SizedBox(height: 8),
                  YbFlatList(
                    children: [
                      _noteRow(context, event),
                      _expenseRow(context, event),
                    ],
                  ),
                ],
        ),
      ),
    );
  }
}

/// Uang satu sesi yang belum masuk, dengan satu bagian batang per orang.
class _SessionSummary extends StatelessWidget {
  const _SessionSummary(this.event, {this.pending = const []});

  final SessionEvent event;

  /// Nominal yang belum tercatat di [event].
  final List<int> pending;

  @override
  Widget build(BuildContext context) {
    final e = event;
    final billed = e.dues.values.where((d) => !d.free).length + pending.length;
    final unpaid = e.unpaidCount + pending.length;
    final outstanding = e.outstanding + pending.fold<int>(0, (a, b) => a + b);
    final done = outstanding == 0 && e.collected > 0;
    final small = YbText.body(size: 13, color: YbBrand.nightMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${done ? 'Semua sudah masuk' : 'Belum masuk'}, '
          '${formatFullDate(e.start)}',
          style: small.copyWith(fontSize: 14),
        ),
        YbBigMoney(
          done ? e.collected : outstanding,
          size: 58,
          color: YbColors.onNight,
        ),
        if (billed > 0) ...[
          const SizedBox(height: 10),
          FillBar(
            filled: billed - unpaid,
            of: billed,
            color: YbColors.accent,
            rest: YbBrand.dueBar,
          ),
        ],
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: unpaid > 0
                    ? '$unpaid belum bayar'
                    : billed > 0
                    ? '$billed lunas'
                    : 'Tanpa iuran',
                style: YbText.body(
                  size: 13,
                  weight: FontWeight.w600,
                  color: YbColors.onNight,
                ),
              ),
              if (!done)
                TextSpan(text: ' · ${formatRupiah(e.collected)} terkumpul'),
            ],
          ),
          style: small,
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}

/// Satu baris iuran: nama dan nominalnya, lalu tombol untuk mengingatkan dan
/// menandai lunas. Di layar sempit tombolnya turun ke bawah nama.
class _DueRow extends StatelessWidget {
  const _DueRow({
    required this.member,
    required this.due,
    required this.now,
    required this.ended,
    required this.late,
    required this.hasServer,
    required this.viaApp,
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

  /// Diingatkan lewat notifikasi app: PB Plus, dan membernya punya akun.
  /// Selain itu lewat WhatsApp.
  final bool viaApp;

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
    final waiting = reminded && !viaApp && due.remindedRecently(now);
    final status = [
      if (late case final late?) lateText(late),
      if (waiting)
        'bisa diingatkan ${remindAgainLabel(due.remindAgainAt!, now)}'
      else if (reminded)
        'diingatkan ${reminderAgo(due.remindedAt!, now)}',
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
    final auto = onRemind == null || !viaApp
        ? null
        : autoReminderLabel(due, now, ended: ended);
    final details = [if (status.isNotEmpty) _capital(status), ?auto];
    final below = ybCompact(context);
    final actions = _actions(context);
    final buttons = Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: actions,
    );
    return Padding(
      key: ValueKey('iuran-${member.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          YbAvatar(member.initials, photoPath: member.photoPath, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Nama sampai rinciannya ikut bisa ditekan, supaya bidang
                // sentuh nominalnya cukup tinggi.
                InkWell(
                  onTap: onEditAmount,
                  borderRadius: BorderRadius.circular(YbRadius.sm),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: ybMinTap),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        YbFitText(
                          member.name,
                          style: YbText.display(size: 16),
                          minSize: 11,
                          maxLines: 4,
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                formatRupiah(due.amount),
                                style: YbText.score(size: 22),
                              ),
                              const SizedBox(width: 5),
                              Icon(
                                Icons.edit_outlined,
                                size: 14,
                                color: YbColors.muted,
                                semanticLabel: 'Ubah iuran ${member.name}',
                              ),
                            ],
                          ),
                        ),
                        for (final line in details)
                          Text(
                            line,
                            style: YbText.body(size: 13, color: YbColors.muted),
                          ),
                      ],
                    ),
                  ),
                ),
                if (below && actions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  buttons,
                ],
              ],
            ),
          ),
          if (!below && actions.isNotEmpty) ...[
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.45,
              ),
              child: buttons,
            ),
          ],
        ],
      ),
    );
  }

  static final _size = YbButtons.small.copyWith(
    minimumSize: const WidgetStatePropertyAll(Size(64, 44)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 15)),
  );

  Widget _quiet(String label, VoidCallback onPressed) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: YbColors.quiet,
      foregroundColor: YbColors.ink,
    ).merge(_size),
    onPressed: onPressed,
    child: Text(label),
  );

  Widget _blue(String label, VoidCallback onPressed) => FilledButton(
    style: YbButtons.blue.merge(_size),
    onPressed: onPressed,
    child: Text(label, semanticsLabel: '$label ${member.name}'),
  );

  Widget _icon(IconData icon, String tooltip, VoidCallback? onPressed) =>
      IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: YbColors.quiet,
          disabledBackgroundColor: YbColors.quiet.withValues(alpha: 0.5),
          foregroundColor: YbColors.primary,
          fixedSize: const Size(44, 44),
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: Icon(icon, size: 21),
      );

  List<Widget> _actions(BuildContext context) {
    if (due.refund case final refund?) {
      return [
        _quiet(switch (refund.status) {
          RefundStatus.selesai => 'Dikembalikan',
          RefundStatus.tidakKembali => 'Tidak kembali',
          _ => 'Pengembalian',
        }, () => context.push('/kelola/pembatalan')),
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
          _icon(
            Icons.receipt_long_outlined,
            'Lihat bukti ${member.name}',
            () => showPhotoViewer(context, proofs),
          ),
        _quiet('Batalkan lunas', onUnpay),
      ];
    }
    if (due.awaitingCheck) return [_blue('Cek bukti', onCheck)];
    return [
      if (onRemind != null) _remindButton(),
      if (onPay case final onPay?) _blue('Tandai lunas', onPay),
    ];
  }

  /// Tombol Ingatkan. Lewat app: membuka lembar pengingat, juga selama jeda.
  /// Lewat WhatsApp: selama jeda tombolnya mati, dan barisnya menyebut kapan
  /// bisa ditekan lagi.
  Widget _remindButton() {
    final recent = due.remindedRecently(now);
    final again = due.remindedAt != null ? ' lagi' : '';
    if (viaApp) {
      return _icon(
        Icons.notifications_active_outlined,
        recent && hasServer || due.remindNextAt != null
            ? 'Atur pengingat ${member.name}'
            : 'Ingatkan ${member.name}$again',
        onRemind,
      );
    }
    return _icon(
      Icons.chat_bubble_outline_rounded,
      'Ingatkan ${member.name}$again lewat WhatsApp',
      recent ? null : onRemind,
    );
  }
}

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
  useSafeArea: true,
  useRootNavigator: true,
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
    showYbUndo(messenger, message, () {
      for (final (e, previous) in transfer) {
        notifier.setDue(e.id, member.id, previous);
      }
    });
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
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: YbEmptyState(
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

    final back = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: YbColors.quiet,
        foregroundColor: YbColors.ink,
      ),
      onPressed: () => setState(() => _step = _ReviewStep.choose),
      child: const Text('Kembali'),
    );
    final link = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      textStyle: YbText.body(size: 15, weight: FontWeight.w600),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const YbSheetHandle(),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  YbSheetTitle(
                    'Cek bukti transfer',
                    subtitle: several
                        ? '${member.name} · satu transfer untuk '
                              '${transfer.length} sesi'
                        : '${member.name} · ${event.title}, '
                              '${formatLongDate(event.start)}',
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      YbBigMoney(owed, size: 48),
                      const YbTag(
                        'Menunggu dicek',
                        icon: Icons.schedule_rounded,
                        pill: true,
                      ),
                    ],
                  ),
                  if (several) ...[
                    const SizedBox(height: 8),
                    for (final (e, d) in transfer) ...[
                      _SumLine(
                        '${e.title}, ${formatLongDate(e.start)}',
                        d.amount,
                      ),
                      const SizedBox(height: 4),
                    ],
                  ],
                  if (received > 0) ...[
                    const SizedBox(height: 4),
                    _SumLine(several ? 'Jumlah iuran' : 'Iuran', total),
                    const SizedBox(height: 4),
                    _SumLine('Sudah masuk', received),
                  ],
                  const SizedBox(height: 12),
                  _ProofPhotos(photos, sent: ageText(proof.sentAt, now)),
                  const SizedBox(height: 14),
                  if (_step == _ReviewStep.short) ...[
                    FieldLabel(
                      received > 0
                          ? 'Uang yang masuk dari bukti baru'
                          : 'Uang yang masuk',
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      label: 'Uang yang masuk',
                      child: TextField(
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
                    ),
                    if (parseRupiah(_money.text) case final money?
                        when money > 0 && money < owed) ...[
                      const SizedBox(height: 10),
                      _SumLine('Masih kurang', owed - money, big: true),
                    ],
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
                    Semantics(
                      label: 'Alasan lain',
                      child: TextField(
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
                    ),
                  ] else ...[
                    Text(
                      received > 0
                          ? 'Cocokkan bukti yang baru dengan mutasi rekeningmu.'
                          : 'Cocokkan dulu dengan mutasi rekeningmu.',
                      style: YbText.body(size: 14, color: YbColors.muted),
                    ),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        TextButton(
                          style: link,
                          onPressed: () =>
                              setState(() => _step = _ReviewStep.short),
                          child: const Text('Uangnya kurang'),
                        ),
                        TextButton(
                          style: link.copyWith(
                            foregroundColor: WidgetStatePropertyAll(
                              YbColors.error,
                            ),
                          ),
                          onPressed: () =>
                              setState(() => _step = _ReviewStep.reject),
                          child: const Text('Tolak'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          BottomActionBar(
            form: _step != _ReviewStep.choose,
            children: switch (_step) {
              _ReviewStep.choose => [
                Expanded(
                  child: FilledButton(
                    onPressed: () => _approve(member, transfer),
                    child: const Text('Setujui, lunas'),
                  ),
                ),
              ],
              _ReviewStep.short => [
                Expanded(child: back),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _short(member, transfer, owed),
                    child: const Text(
                      'Minta sisanya',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
              _ReviewStep.reject => [
                Expanded(child: back),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: YbButtons.danger,
                    onPressed: () => _reject(member, transfer),
                    child: const Text(
                      'Tolak bukti',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            },
          ),
        ],
      ),
    );
  }
}

/// Foto bukti yang dicek, di kotak gelap. Kalau sebelumnya sudah ada yang masuk
/// sebagian, semua fotonya berdampingan dan yang baru paling kanan.
class _ProofPhotos extends StatelessWidget {
  const _ProofPhotos(this.paths, {required this.sent});

  final List<String> paths;

  /// Kapan bukti terakhir dikirim, misalnya "5 jam lalu".
  final String sent;

  void _open(BuildContext context, int i) => showPhotoViewer(
    context,
    paths,
    initialIndex: i,
    place: const PhotoPlace(whole: true),
  );

  @override
  Widget build(BuildContext context) {
    Widget photo(int i) => Semantics(
      button: true,
      label: paths.length > 1
          ? 'Perbesar bukti transfer ke-${i + 1}'
          : 'Perbesar bukti transfer',
      child: Builder(
        builder: (context) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _open(context, i),
          child: YbPhoto(
            path: paths[i],
            fit: BoxFit.contain,
            fallback: const PhotoPlaceholder(icon: Icons.receipt_long_outlined),
          ),
        ),
      ),
    );
    final white = YbText.body(size: 14, color: YbColors.onNight);

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: YbBrand.nightRaised,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (paths.length == 1)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SizedBox(height: 232, child: photo(0)),
              )
            else
              LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  // Bukti yang baru langsung terlihat walau fotonya banyak.
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    spacing: 10,
                    children: [
                      for (var i = 0; i < paths.length; i++)
                        SizedBox(
                          width: (box.maxWidth - 34) / 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(height: 190, child: photo(i)),
                              const SizedBox(height: 6),
                              Text(
                                i == paths.length - 1
                                    ? 'Bukti baru'
                                    : 'Sudah dihitung',
                                style: white,
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            Container(
              color: YbColors.night,
              padding: const EdgeInsets.only(left: 16, right: 4),
              child: Row(
                children: [
                  Expanded(child: Text('Dikirim $sent', style: white)),
                  Builder(
                    builder: (context) => TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: YbColors.accent,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: () => _open(context, paths.length - 1),
                      icon: const Icon(Icons.search_rounded, size: 18),
                      label: const Text('Perbesar'),
                    ),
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
