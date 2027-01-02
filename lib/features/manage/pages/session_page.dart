import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/action_sheet.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/people.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'answer_groups.dart';
import 'manage_widgets.dart';
import 'sessions_page.dart' show showEditSessionSheet;

/// Judul halaman satu sesi, menurut jaraknya dari [now]: "Sesi besok",
/// "Sesi minggu lalu", atau tanggalnya kalau lebih jauh.
String sessionPageTitle(SessionEvent e, DateTime now) {
  final days = calendarDays(now, e.start);
  final weeks = sessionWeek(e.start, now);
  return switch (days) {
    0 => 'Sesi hari ini',
    1 => 'Sesi besok',
    -1 => 'Sesi kemarin',
    _ => switch (weeks) {
      0 => 'Sesi minggu ini',
      1 => 'Sesi minggu depan',
      -1 => 'Sesi minggu lalu',
      _ => 'Sesi ${formatLongDate(e.start)}',
    },
  };
}

/// Satu sesi: yang ikut, kehadiran, iuran, dan pengeluarannya. Semua urusan
/// sesi dibuka dari sini.
class SessionPage extends ConsumerWidget {
  const SessionPage({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final event = state.eventById(eventId);
    if (event == null) return const MissingSession();
    final now = ref.watch(nowProvider)();
    final button = _button(event, state, now);
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: sessionPageTitle(event, now),
          trailing: YbNightIconButton(
            icon: Icons.edit_outlined,
            tooltip: 'Ubah sesi',
            color: YbColors.onNight,
            onPressed: () => showEditSessionSheet(context, event),
          ),
          bottom: DefaultTextStyle.merge(
            textAlign: TextAlign.start,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: event.attendanceSaved
                  ? _Came(event)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SessionClock(
                          event,
                          note: '${event.title}, ${event.venue}',
                        ),
                        const SizedBox(height: 14),
                        AnswerGroups(event),
                      ],
                    ),
            ),
          ),
        ),
        body: YbGlassBottomLayout(
          // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
          body: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                24,
                20,
                ybScrollBottom(context, 20),
              ),
              children: [
                YbGroup(
                  dividerInset: 0,
                  children: [
                    for (final t in _tasks(event, state, now))
                      _TaskRow(t, onTap: () => context.push(t.path)),
                  ],
                ),
                const SizedBox(height: 12),
                Center(
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: YbColors.error,
                      textStyle: YbText.body(weight: FontWeight.w700),
                    ),
                    onPressed: () => _delete(context, ref, event),
                    icon: const Icon(YbDeleteButton.icon, size: 19),
                    label: const Text('Hapus sesi'),
                  ),
                ),
              ],
            ),
          ),
          bar: button == null
              ? null
              : BottomActionBar(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: () => context.push(button.$2),
                        child: YbFitLabel(button.$1),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  /// Yang harus dikerjakan sekarang untuk sesi ini: tulisan tombolnya dan
  /// alamatnya. Null kalau semuanya sudah beres.
  (String, String)? _button(SessionEvent e, ManageState state, DateTime now) {
    if (!e.attendanceSaved) {
      return (attendanceAction(e, now), attendancePath(e, now));
    }
    if (_needsUsage(e, state)) {
      return ('Catat pemakaian', '/sesi/${e.id}/pemakaian');
    }
    return e.unpaidCount > 0 ? ('Tagih iuran', '/sesi/${e.id}/iuran') : null;
  }

  bool _needsUsage(SessionEvent e, ManageState state) =>
      state.duesSystem.timing == DuesTiming.perOrang &&
      e.attendanceSaved &&
      e.attendees.isNotEmpty &&
      !e.billsSent;

  List<_Task> _tasks(SessionEvent e, ManageState state, DateTime now) {
    final all = state.answers(e);
    final open = attendanceOpen(e, now);
    final fee = e.feeFor(state.pb?.feePerSession ?? 0);
    return [
      if (!open)
        _Task(
          icon: Icons.group_outlined,
          title: 'Yang ikut',
          note: all.unanswered.isEmpty
              ? 'Semua sudah menjawab'
              : '${all.unanswered.length} orang belum menjawab',
          value: '${all.going.length}',
          status: all.unanswered.isEmpty ? _Status.done : _Status.todo,
          path: '/sesi/${e.id}/ikut',
        ),
      _Task(
        icon: Icons.fact_check_outlined,
        title: 'Kehadiran',
        note: e.attendanceSaved
            ? '${e.attendees.length} hadir dari ${state.members.length} member'
            : open
            ? 'Belum dicatat'
            : 'Mulai ${formatFullDate(e.start)}',
        status: e.attendanceSaved
            ? _Status.done
            : open
            ? _Status.todo
            : _Status.later,
        path: '/sesi/${e.id}/kehadiran',
      ),
      if (_needsUsage(e, state))
        _Task(
          icon: Icons.payments_outlined,
          title: 'Iuran',
          note: 'Pemakaian belum ditagih',
          status: _Status.todo,
          path: '/sesi/${e.id}/pemakaian',
        )
      else
        _Task(
          icon: Icons.payments_outlined,
          title: 'Iuran',
          note: e.proofsToCheck > 0
              ? '${e.proofsToCheck} bukti transfer perlu dicek'
              : e.unpaidCount > 0
              ? '${e.unpaidCount} orang belum bayar'
              : e.billed > 0
              ? 'Semua sudah bayar'
              : switch (state.duesSystem.timing) {
                  DuesTiming.sebelum =>
                    '${formatRupiah(fee)}, dibayar sebelum main',
                  DuesTiming.setelahTetap =>
                    '${formatRupiah(fee)}, dibayar setelah main',
                  DuesTiming.perOrang => 'Dihitung dari pemakaian',
                },
          value: e.outstanding > 0
              ? formatRupiahShort(e.outstanding).replaceFirst('Rp', '')
              : null,
          status: e.proofsToCheck > 0 || e.unpaidCount > 0
              ? _Status.todo
              : e.billed > 0
              ? _Status.done
              : _Status.later,
          path: '/sesi/${e.id}/iuran',
        ),
      _Task(
        icon: Icons.shopping_bag_outlined,
        title: 'Pengeluaran',
        note: e.expenses.isEmpty
            ? 'Belum dicatat'
            : '${e.expenses.length} catatan',
        value: e.expenses.isEmpty
            ? null
            : formatRupiahShort(e.spent).replaceFirst('Rp', ''),
        status: _Status.later,
        path: '/sesi/${e.id}/pengeluaran',
      ),
    ];
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    SessionEvent event,
  ) async {
    final notifier = ref.read(manageProvider.notifier);
    final later = notifier.laterInSeries(event);
    final recorded = [
      event,
      ...later,
    ].any((e) => e.attendanceSaved || e.dues.isNotEmpty);
    final bool withLater;
    if (later.isEmpty) {
      final ok = await confirmDestructive(
        context,
        title: 'Hapus sesi ini?',
        message: recorded
            ? 'Catatan kehadiran dan iuran sesi ini, termasuk yang sudah '
                  'dibayar, ikut terhapus dan tidak bisa dikembalikan.'
            : 'Sesi ${event.title} akan dihapus dari jadwal.',
        confirmLabel: 'Hapus',
      );
      if (!ok) return;
      withLater = false;
    } else {
      final picked = await showYbActionSheet<bool>(
        context,
        title: 'Hapus sesi berulang?',
        message: recorded
            ? 'Catatan kehadiran dan iuran pada sesi yang dihapus, termasuk '
                  'yang sudah dibayar, ikut terhapus dan tidak bisa '
                  'dikembalikan.'
            : 'Sesi ${event.title} akan dihapus dari jadwal.',
        destructive: true,
        actions: [
          (
            label: 'Hapus sesi ini saja',
            icon: YbDeleteButton.icon,
            value: false,
          ),
          (
            label: 'Hapus ini dan ${later.length} sesi berikutnya',
            icon: Icons.delete_sweep_outlined,
            value: true,
          ),
        ],
      );
      if (picked == null) return;
      withLater = picked;
    }
    if (!context.mounted) return;
    // Halamannya ditutup dulu, supaya tidak sempat tampil kosong.
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/kelola/jadwal');
    }
    notifier.removeEvents({event.id, if (withLater) ...later.map((e) => e.id)});
  }
}

/// Jam sesi yang besar, lalu tanggal dan [note] di kanannya. Di atas biru
/// malam.
class SessionClock extends StatelessWidget {
  const SessionClock(this.event, {super.key, required this.note});

  final SessionEvent event;
  final String note;

  @override
  Widget build(BuildContext context) => _BigLine(
    big: Text(
      event.startTime,
      softWrap: false,
      style: YbText.score(size: 68, color: YbColors.onNight),
    ),
    title: formatFullDate(event.start),
    note: note,
  );
}

/// Berapa yang hadir, kapan sesinya, dan siapa saja.
class _Came extends ConsumerWidget {
  const _Came(this.event);

  final SessionEvent event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final who = ref
        .watch(manageProvider.select((s) => s.members))
        .where((m) => event.attendees.contains(m.id))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BigLine(
          big: Text.rich(
            TextSpan(
              text: '${event.attendees.length}',
              style: YbText.score(size: 68, color: YbColors.accent),
              children: [
                TextSpan(
                  text: ' hadir',
                  style: YbText.body(
                    size: 17,
                    weight: FontWeight.w600,
                    color: YbColors.onNight,
                  ),
                ),
              ],
            ),
          ),
          title: formatFullDate(event.start),
          note: '${event.title}, ${event.timeRange}',
        ),
        if (who.isNotEmpty) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: YbFaces(
              initials: [for (final m in who) m.initials],
              photos: [for (final m in who) m.photoPath],
              max: who.length > 7 ? 6 : 7,
              size: 42,
              ring: YbColors.night,
              onNight: true,
            ),
          ),
        ],
      ],
    );
  }
}

/// Angka besar di kiri, dua baris keterangan rata kanan. Di layar sempit
/// keterangannya turun.
class _BigLine extends StatelessWidget {
  const _BigLine({required this.big, required this.title, required this.note});

  final Widget big;
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    final narrow = ybNarrow(context);
    final align = narrow ? TextAlign.start : TextAlign.end;
    final texts = [
      Text(
        title,
        textAlign: align,
        style: YbText.body(
          size: 15,
          weight: FontWeight.w600,
          color: YbColors.onNight,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        note,
        textAlign: align,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: YbText.body(size: 13, color: YbBrand.nightMuted),
      ),
    ];
    final shown = ConstrainedBox(
      // Di dalam Row tidak ada batas lebar, jadi angkanya tidak akan mengecil
      // sendiri. Sisanya untuk tanggal di kanan.
      constraints: BoxConstraints(
        maxWidth: narrow
            ? double.infinity
            : MediaQuery.sizeOf(context).width - 40 - 12 - 130,
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: big,
      ),
    );
    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [shown, ...texts],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        shown,
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: texts,
            ),
          ),
        ),
      ],
    );
  }
}

enum _Status { todo, done, later }

class _Task {
  const _Task({
    required this.icon,
    required this.title,
    required this.note,
    required this.status,
    required this.path,
    this.value,
  });

  final IconData icon;
  final String title;
  final String note;
  final String? value;
  final _Status status;
  final String path;
}

/// Satu urusan sesi. Kuning: perlu ditindak. Hijau: beres. Abu-abu: belum
/// waktunya.
class _TaskRow extends StatelessWidget {
  const _TaskRow(this.task, {required this.onTap});

  final _Task task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (fill, ink) = switch (task.status) {
      _Status.todo => (YbBrand.dueLate, YbColors.onAccent),
      _Status.done => (YbColors.success, YbColors.surface),
      _Status.later => (YbColors.quiet, YbColors.muted),
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
              child: Icon(
                task.status == _Status.done ? Icons.check_rounded : task.icon,
                size: 21,
                color: ink,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(task.title, style: YbText.display(size: 16.5)),
                  Text(
                    task.note,
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                ],
              ),
            ),
            if (task.value case final value?) ...[
              const SizedBox(width: 10),
              Text(value, style: YbText.score(size: 24)),
            ],
            const SizedBox(width: 10),
            Icon(Icons.chevron_right_rounded, size: 22, color: YbColors.muted),
          ],
        ),
      ),
    );
  }
}

/// Tampilan saat sesi yang dibuka sudah tidak ada.
class MissingSession extends StatelessWidget {
  const MissingSession({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const YbNightHeader(title: 'Sesi'),
        Expanded(
          child: YbCourtEmpty(
            title: 'Sesi ini sudah tidak ada',
            message: 'Mungkin sudah dihapus. Kembali ke jadwal.',
            actionLabel: 'Kembali',
            onAction: () => context.pop(),
          ),
        ),
      ],
    ),
  );
}
