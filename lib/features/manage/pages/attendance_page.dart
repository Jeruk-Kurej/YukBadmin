import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_controls.dart';
import 'manage_shell.dart' show sessionHeadline;
import 'manage_widgets.dart';
import 'sessions_page.dart' show MissingSession;

/// K8 Kehadiran sesi. Sebelum harinya, daftar yang sama dipakai untuk mengatur
/// siapa yang ikut.
class AttendancePage extends ConsumerWidget {
  const AttendancePage({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = ref.watch(manageProvider.select((s) => s.eventById(eventId)));
    if (event == null) return const MissingSession();
    return attendanceOpen(event, ref.watch(nowProvider)())
        ? _Present(event)
        : _Going(event);
  }
}

/// Siapa yang ikut, sebelum hari sesinya. Dipakai untuk member yang belum
/// menjawab, terutama yang tidak punya akun.
class _Going extends ConsumerStatefulWidget {
  const _Going(this.event);

  final SessionEvent event;

  @override
  ConsumerState<_Going> createState() => _GoingState();
}

class _GoingState extends ConsumerState<_Going> {
  /// Pilihan yang belum disimpan. Dipisah menurut maksudnya: member bisa
  /// menjawab sendiri selagi halaman ini terbuka, dan pilihan pengurus tidak
  /// boleh berbalik karenanya.
  final _add = <String>{};
  final _remove = <String>{};

  void _toggle(String id) => setState(() {
    if (_add.remove(id) || _remove.remove(id)) return;
    (widget.event.isListed(id) ? _remove : _add).add(id);
  });

  Future<bool> _save(List<String> add, List<String> remove) async {
    final paid = remove
        .where((id) => (widget.event.dues[id]?.moneyIn ?? 0) > 0)
        .length;
    if (paid > 0) {
      final ok = await confirmDestructive(
        context,
        title: 'Batalkan yang sudah bayar?',
        message:
            '$paid member sudah membayar. Uangnya diurus lewat Pembatalan.',
        confirmLabel: 'Ya, batalkan',
        cancelLabel: 'Kembali',
      );
      if (!ok || !mounted) return false;
    }
    final result = ref
        .read(manageProvider.notifier)
        .setGoing(widget.event.id, add: add, remove: remove);
    setState(() {
      _add.clear();
      _remove.clear();
    });
    final told = ref
        .read(manageProvider)
        .members
        .any((m) => add.contains(m.id) && m.account != null);
    _say(
      context,
      [
        [
          if (result.joined > 0) '${result.joined} member diikutkan',
          if (result.waiting > 0) '${result.waiting} masuk daftar tunggu',
          if (remove.isNotEmpty) '${remove.length} dibatalkan',
        ].join(', '),
        if (told) 'Yang punya akun langsung dikabari',
      ].map((s) => '$s.').join(' '),
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    final state = ref.watch(manageProvider);
    final ids = {for (final m in state.members) m.id};
    final add = [
      for (final id in _add)
        if (ids.contains(id) && !e.isListed(id)) id,
    ];
    final remove = [
      for (final id in _remove)
        if (ids.contains(id) && e.isListed(id)) id,
    ];
    final next = e.enroll(
      add: add,
      remove: remove,
      now: ref.watch(nowProvider)(),
      sys: state.duesSystem,
      fee: state.pb?.feePerSession ?? 0,
    );
    final changed = add.isNotEmpty || remove.isNotEmpty;
    final others = ids.where((id) => !next.isListed(id));
    return DiscardGuard(
      dirty: changed,
      child: _MemberList(
        event: e,
        title: 'Yang ikut',
        emptyTitle: 'Belum ada member untuk diikutkan',
        stats: [
          (next.goingCount, 'Ikut', true),
          if (next.waitingCount > 0) (next.waitingCount, 'Menunggu', false),
          if (e.quota case final quota?) (quota, 'Kuota', false),
          (state.members.length, 'Member', false),
        ],
        hint:
            'Tekan nama untuk mengikutkan atau membatalkan.\n'
            'Kehadiran dicatat mulai ${formatFullDate(e.start)}.',
        warning: add.any((id) => next.rsvps[id] == Rsvp.tunggu)
            ? 'Kuotanya ${e.quota} orang. Sisanya masuk daftar tunggu.'
            : null,
        actionLabel: changed
            ? 'Batal pilih'
            : others.isEmpty
            ? null
            : 'Pilih semua',
        onAction: () => setState(() {
          if (changed) {
            _add.clear();
            _remove.clear();
          } else {
            _add.addAll(others);
          }
        }),
        row: (m) {
          final waiting = next.rsvps[m.id] == Rsvp.tunggu;
          final on = next.isListed(m.id);
          return _MemberRow(
            member: m,
            details: [if (m.account == null) 'Tanpa akun'],
            on: on,
            mark: remove.contains(m.id)
                ? _Mark.cancelled
                : waiting
                ? _Mark.waiting
                : on
                ? _Mark.going
                : next.rsvps[m.id] == Rsvp.tidak
                ? _Mark.notGoing
                : _Mark.none,
            onTap: () => _toggle(m.id),
          );
        },
        button: YbSubmitButton(
          onSubmit: changed ? () => _save(add, remove) : null,
          // Yang mungkin ditunggu hanya jawaban pengurus di dialognya.
          spinner: false,
          child: YbRollingText(switch ((add.length, remove.length)) {
            (0, 0) => 'Ikutkan member',
            (final n, 0) => 'Ikutkan $n member',
            (0, final n) => 'Batalkan $n member',
            (final a, final r) => 'Ikutkan $a, batalkan $r',
          }),
        ),
      ),
    );
  }
}

/// Siapa yang hadir, mulai hari sesinya.
class _Present extends ConsumerStatefulWidget {
  const _Present(this.event);

  final SessionEvent event;

  @override
  ConsumerState<_Present> createState() => _PresentState();
}

class _PresentState extends ConsumerState<_Present> {
  /// Sebelum kehadiran pertama kali disimpan, member yang ikut sudah ditandai.
  /// Pengurus tinggal menyesuaikan yang batal datang.
  late final bool _prefilled =
      !widget.event.attendanceSaved && widget.event.goingCount > 0;
  late final Set<String> _present = {
    ...widget.event.attendees,
    if (_prefilled)
      for (final r in widget.event.rsvps.entries)
        if (r.value == Rsvp.ikut) r.key,
  };

  /// Ada tanda yang diubah dan belum disimpan.
  var _dirty = false;

  void _edit(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });

  @override
  Widget build(BuildContext context) {
    final e = widget.event;
    final members = ref.watch(manageProvider.select((s) => s.members));
    final ids = {for (final m in members) m.id};
    // Member yang dihapus saat layar ini terbuka tidak ikut dihitung.
    final present = _present.intersection(ids);
    final all = members.isNotEmpty && present.length == members.length;
    return DiscardGuard(
      dirty: _dirty,
      child: _MemberList(
        event: e,
        title: 'Kehadiran',
        emptyTitle: 'Belum ada member untuk dicatat',
        stats: [
          (present.length, 'Hadir', true),
          (e.goingCount, 'Ikut', false),
          (members.length, 'Member', false),
        ],
        hint: _prefilled
            ? 'Yang ikut sudah ditandai hadir.\n'
                  'Tekan namanya kalau ternyata tidak datang.'
            : 'Tekan nama saat pemain datang.',
        actionLabel: all ? 'Kosongkan' : 'Pilih semua',
        onAction: () =>
            _edit(() => all ? _present.clear() : _present.addAll(ids)),
        row: (m) {
          final here = _present.contains(m.id);
          return _MemberRow(
            member: m,
            // Jawabannya di depan: kalau barisnya terpotong, itu yang paling
            // berguna.
            details: [
              if (e.enrolled.containsKey(m.id))
                'Diikutkan pengurus'
              else if (e.rsvps[m.id] == Rsvp.ikut)
                'Bilang ikut'
              else if (e.rsvps[m.id] == Rsvp.tidak)
                'Bilang tidak ikut',
            ],
            on: here,
            mark: here
                ? _Mark.present
                : e.attendanceSaved
                ? _Mark.absent
                : _Mark.none,
            onTap: () =>
                _edit(() => here ? _present.remove(m.id) : _present.add(m.id)),
          );
        },
        button: YbSubmitButton(
          // Kehadiran yang sudah tersimpan boleh dikosongkan.
          onSubmit: present.isEmpty && !e.attendanceSaved
              ? null
              : () {
                  ref
                      .read(manageProvider.notifier)
                      .saveAttendance(e.id, present);
                  return true;
                },
          onDone: () {
            if (!context.mounted) return;
            _say(context, 'Kehadiran disimpan');
            context.pushReplacement('/sesi/${e.id}/iuran');
          },
          child: YbRollingText('Simpan ${present.length} hadir'),
        ),
      ),
    );
  }
}

void _say(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

/// Kerangka kedua halaman: papan angka, cari nama, dan daftar member.
class _MemberList extends ConsumerStatefulWidget {
  const _MemberList({
    required this.event,
    required this.title,
    required this.emptyTitle,
    required this.stats,
    required this.hint,
    this.warning,
    required this.actionLabel,
    required this.onAction,
    required this.row,
    required this.button,
  });

  final SessionEvent event;
  final String title;
  final String emptyTitle;

  /// Angka, artinya, dan apakah angka itu yang utama.
  final List<(int, String, bool)> stats;
  final String hint;
  final String? warning;

  /// Tombol untuk semua member sekaligus. Null kalau tidak ada gunanya.
  final String? actionLabel;
  final VoidCallback onAction;
  final Widget Function(Member m) row;
  final Widget button;

  @override
  ConsumerState<_MemberList> createState() => _MemberListState();
}

class _MemberListState extends ConsumerState<_MemberList> {
  static const _pageSize = 10;
  final _search = TextEditingController();
  final _listStart = GlobalKey();
  var _page = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(manageProvider.select((s) => s.members));
    final q = _search.text.trim().toLowerCase();
    final members =
        all.where((m) => q.isEmpty || m.name.toLowerCase().contains(q)).toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: widget.title,
          bottom: Text(sessionHeadline(widget.event, ref.watch(nowProvider)())),
        ),
        body: SafeArea(
          bottom: false,
          child: YbGlassBottomLayout(
            // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
            body: Builder(
              // Bukan ListView: awal daftar harus tetap ada untuk digulir ke
              // sana saat halaman diganti.
              builder: (context) => SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  ybScrollBottom(context, 20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: all.isEmpty
                      ? [
                          YbEmptyState(
                            look: YbCardLook.edged,
                            icon: Icons.people_outline_rounded,
                            title: widget.emptyTitle,
                            message:
                                'Tambah member dulu, lalu kembali ke sini.',
                            actionLabel: 'Tambah member',
                            onAction: () => context.push('/member/baru'),
                          ),
                        ]
                      : _content(context, members),
                ),
              ),
            ),
            bar: all.isEmpty
                ? null
                : BottomActionBar(children: [Expanded(child: widget.button)]),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, List<Member> members) => [
    YbCard(
      look: YbCardLook.board,
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: YbStatRow(
        [
          for (final (count, label, main) in widget.stats)
            (
              YbRollingText(
                '$count',
                style: YbText.score(
                  size: 26,
                  color: main ? YbColors.accent : YbColors.onNight,
                ),
              ),
              label,
            ),
        ],
        labelColor: YbColors.onNight.withValues(alpha: 0.75),
        line: YbColors.onNight.withValues(alpha: 0.16),
      ),
    ),
    const SizedBox(height: 10),
    _Hint(Icons.info_outline_rounded, widget.hint, color: YbColors.muted),
    if (widget.warning case final warning?) ...[
      const SizedBox(height: 6),
      _Hint(Icons.groups_outlined, warning, color: YbColors.pending),
    ],
    const SizedBox(height: 14),
    MemberSearchField(
      controller: _search,
      onChanged: (_) => setState(() => _page = 0),
    ),
    const SizedBox(height: 14),
    ConstrainedBox(
      key: _listStart,
      // Tingginya tetap saat tombolnya hilang, supaya daftarnya tidak naik.
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Member',
              style: YbText.body(size: 14, color: YbColors.muted),
            ),
          ),
          if (widget.actionLabel case final label?)
            TextButton(onPressed: widget.onAction, child: Text(label)),
        ],
      ),
    ),
    if (members.isEmpty)
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(
          'Tidak ada member dengan nama itu.',
          textAlign: TextAlign.center,
          style: YbText.body(color: YbColors.muted),
        ),
      )
    else
      YbGroup(
        // Baris berwarna bersambung sampai tepi.
        dividerInset: 0,
        children: [
          for (final m in ybPageSlice(members, _page, _pageSize)) widget.row(m),
        ],
      ),
    if (members.length > _pageSize) ...[
      const SizedBox(height: 14),
      Center(
        child: YbPager(
          page: _page,
          pageCount: ybPageCount(members.length, _pageSize),
          onChanged: (p) {
            setState(() => _page = p);
            showListStart(_listStart);
          },
        ),
      ),
    ],
    const SizedBox(height: 14),
    OutlinedButton.icon(
      onPressed: () => context.push('/member/baru'),
      icon: const Icon(Icons.add_rounded, size: 20),
      label: const Text('Tambah pemain baru'),
    ),
  ];
}

class _Hint extends StatelessWidget {
  const _Hint(this.icon, this.text, {required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Icon(icon, size: 16, color: color),
      ),
      const SizedBox(width: 6),
      Expanded(
        child: Text(text, style: YbText.body(size: 13, color: color)),
      ),
    ],
  );
}

/// Tanda di ujung kanan baris.
enum _Mark {
  present('Hadir', Icons.check_rounded),
  going('Ikut', Icons.check_rounded),
  waiting('Menunggu', Icons.schedule_rounded),
  cancelled('Batal', Icons.close_rounded),
  notGoing('Tidak ikut', null),
  absent('Tidak hadir', null),
  none('Belum', null);

  const _Mark(this.label, this.icon);
  final String label;
  final IconData? icon;
}

/// Satu member. Yang ikut atau hadir seluruh barisnya berwarna, jadi terlihat
/// dari jauh tanpa mencari kotak centang kecil.
class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.details,
    required this.on,
    required this.mark,
    required this.onTap,
  });

  final Member member;
  final List<String> details;
  final bool on;
  final _Mark mark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final about = [...details, member.typeShort].join(' · ');
    final small = YbText.body(size: 13, color: YbColors.muted);
    final pill = _MarkPill(mark);
    // Di layar sempit tandanya di bawah, supaya namanya terbaca utuh.
    final below = ybCompact(context);
    return Semantics(
      key: ValueKey('baris-${member.name}'),
      checked: on,
      enabled: true,
      label: '${member.name}, ${mark.label}, $about',
      excludeSemantics: true,
      onTap: onTap,
      child: Ink(
        decoration: BoxDecoration(
          color: mark == _Mark.present || mark == _Mark.going
              ? YbColors.accentSoft
              : YbColors.surface,
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(
              children: [
                if (!below) ...[
                  YbAvatar(
                    member.initials,
                    photoPath: member.photoPath,
                    size: 40,
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      YbFitText(
                        member.name,
                        style: YbText.body(size: 16, weight: FontWeight.w600),
                        minSize: 13,
                        maxLines: 3,
                      ),
                      if (below) ...[
                        // Satu baris saja, supaya semua baris sama tinggi.
                        SizedBox(
                          height: ybWithText(context, 20),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: YbFitText(about, style: small, minSize: 12),
                          ),
                        ),
                        const SizedBox(height: 6),
                        pill,
                      ] else
                        Text(
                          about,
                          style: small,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                if (!below) ...[const SizedBox(width: 10), pill],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MarkPill extends StatelessWidget {
  const _MarkPill(this.mark);

  final _Mark mark;

  @override
  Widget build(BuildContext context) {
    final (fill, edge, text) = switch (mark) {
      _Mark.present ||
      _Mark.going => (YbColors.accent, YbDepth.popEdge, YbColors.onAccent),
      _Mark.waiting => (
        YbColors.pendingSoft,
        YbColors.pending,
        YbColors.pending,
      ),
      _Mark.cancelled => (YbColors.errorSoft, YbColors.error, YbColors.error),
      _Mark.notGoing ||
      _Mark.absent ||
      _Mark.none => (YbColors.surface, YbColors.control, YbColors.muted),
    };
    final strong = mark.icon != null;
    return AnimatedContainer(
      duration: YbMotion.of(context, YbMotion.exit),
      curve: YbMotion.curve,
      constraints: BoxConstraints(minWidth: ybWithText(context, 90)),
      padding: EdgeInsets.fromLTRB(strong ? 8 : 12, 7, 12, 7),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(YbRadius.pill),
        border: Border.all(color: edge, width: strong ? 1.5 : 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (mark.icon case final icon?) ...[
            Icon(icon, size: 18, color: text),
            const SizedBox(width: 4),
          ],
          Text(
            mark.label,
            style: YbText.body(
              size: 14,
              color: text,
              weight: strong ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
