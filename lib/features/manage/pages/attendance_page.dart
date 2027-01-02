import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/fit_text.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'answer_groups.dart';
import 'manage_widgets.dart';
import 'session_page.dart' show MissingSession;

/// Atur yang ikut: jawaban tiap member untuk satu sesi, terutama yang tidak
/// punya akun dan menjawab lewat chat.
class GoingPage extends ConsumerStatefulWidget {
  const GoingPage({super.key, required this.eventId});

  final String eventId;

  @override
  ConsumerState<GoingPage> createState() => _GoingPageState();
}

class _GoingPageState extends ConsumerState<GoingPage> {
  /// Pilihan yang belum disimpan: true ikut, false tidak. Member bisa menjawab
  /// sendiri selagi halaman ini terbuka, dan pilihan pengurus tidak boleh
  /// berbalik karenanya.
  final _picked = <String, bool>{};

  /// Jawaban yang sudah tercatat. Null: belum menjawab.
  static bool? _answer(SessionEvent e, String id) => e.isListed(id)
      ? true
      : e.rsvps[id] == Rsvp.tidak
      ? false
      : null;

  void _pick(SessionEvent e, String id, bool going) => setState(() {
    if (_answer(e, id) == going || _picked[id] == going) {
      _picked.remove(id);
    } else {
      _picked[id] = going;
    }
  });

  Future<bool> _save(
    SessionEvent event,
    List<String> add,
    List<String> remove,
  ) async {
    final paid = remove
        .where((id) => (event.dues[id]?.moneyIn ?? 0) > 0)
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
        .setGoing(event.id, add: add, remove: remove);
    setState(_picked.clear);
    final told = ref
        .read(manageProvider)
        .members
        .any((m) => add.contains(m.id) && m.account != null);
    _say(
      context,
      [
        [
          if (result.joined > 0) '${result.joined} member ikut',
          if (result.waiting > 0) '${result.waiting} masuk daftar tunggu',
          if (remove.isNotEmpty) '${remove.length} tidak ikut',
        ].join(', '),
        if (told) 'Yang punya akun langsung dikabari',
      ].map((s) => '$s.').join(' '),
    );
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(manageProvider);
    final e = state.eventById(widget.eventId);
    if (e == null) return const MissingSession();
    final now = ref.watch(nowProvider)();
    final ids = {for (final m in state.members) m.id};
    final add = [
      for (final MapEntry(key: id, value: going) in _picked.entries)
        if (going && ids.contains(id) && !e.isListed(id)) id,
    ];
    final remove = [
      for (final MapEntry(key: id, value: going) in _picked.entries)
        if (!going && ids.contains(id) && e.rsvps[id] != Rsvp.tidak) id,
    ];
    final next = e.enroll(
      add: add,
      remove: remove,
      now: now,
      sys: state.duesSystem,
      fee: state.pb?.feePerSession ?? 0,
    );
    final changed = add.isNotEmpty || remove.isNotEmpty;
    final silent = [
      for (final id in ids)
        if (_answer(next, id) == null) id,
    ];
    return DiscardGuard(
      dirty: changed,
      child: _MemberList(
        title: 'Atur yang ikut',
        when: '${e.title}, ${formatFullDate(e.start)}, ${e.timeRange}',
        emptyTitle: 'Belum ada member untuk diikutkan',
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 12,
              children: [
                YbRollingText(
                  '${next.goingCount} ikut',
                  style: YbText.score(size: 52, color: YbColors.accent),
                ),
                if (e.quota case final quota?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('dari $quota pemain'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            AnswerGroups(next),
          ],
        ),
        warning: add.any((id) => next.rsvps[id] == Rsvp.tunggu)
            ? 'Kuotanya ${e.quota} orang. Sisanya masuk daftar tunggu.'
            : null,
        // Daftar pendek cukup ditekan satu per satu.
        searchable: state.members.length > _searchFrom,
        actionLabel: silent.isEmpty ? null : 'Ikutkan semua',
        onAction: () => setState(() {
          for (final id in silent) {
            _picked[id] = true;
          }
        }),
        inset: true,
        row: (m) => _AnswerRow(
          member: m,
          answer: next.rsvps[m.id],
          onPick: (going) => _pick(e, m.id, going),
        ),
        button: YbSubmitButton(
          onSubmit: changed ? () => _save(e, add, remove) : null,
          // Yang mungkin ditunggu hanya jawaban pengurus di dialognya.
          spinner: false,
          onDone: () {
            if (context.mounted && context.canPop()) context.pop();
          },
          child: const Text('Simpan'),
        ),
      ),
    );
  }
}

/// Kolom cari di Atur yang ikut tampil kalau membernya lebih dari ini.
const _searchFrom = 8;

/// Satu member dengan pilihan Ikut dan Tidak.
class _AnswerRow extends StatelessWidget {
  const _AnswerRow({
    required this.member,
    required this.answer,
    required this.onPick,
  });

  final Member member;

  /// Null: belum menjawab.
  final Rsvp? answer;
  final ValueChanged<bool> onPick;

  @override
  Widget build(BuildContext context) {
    final going = answer == Rsvp.ikut || answer == Rsvp.tunggu;
    final not = answer == Rsvp.tidak;
    final below = ybNarrow(context);
    Widget choice(String label, bool on, bool value, Color fill, Color ink) =>
        Semantics(
          selected: on,
          child: FilledButton(
            key: ValueKey('${value ? 'ikut' : 'tidak'}-${member.name}'),
            style: YbButtons.small
                .merge(
                  FilledButton.styleFrom(
                    backgroundColor: on ? fill : YbColors.quiet,
                    foregroundColor: on ? ink : YbColors.ink,
                  ),
                )
                .copyWith(
                  minimumSize: const WidgetStatePropertyAll(Size(50, 40)),
                  padding: const WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 13),
                  ),
                ),
            onPressed: () => onPick(value),
            child: Text(
              label,
              semanticsLabel: '${member.name}, ${label.toLowerCase()}',
            ),
          ),
        );
    final choices = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        choice('Ikut', going, true, YbColors.accent, YbColors.onAccent),
        choice('Tidak', not, false, YbColors.primary, YbColors.onPrimary),
      ],
    );
    return Padding(
      key: ValueKey('baris-${member.name}'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          YbAvatar(member.initials, photoPath: member.photoPath, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                YbFitText(
                  member.name,
                  style: YbText.body(size: 15, weight: FontWeight.w600),
                  minSize: 13,
                  maxLines: 3,
                ),
                Text(switch (answer) {
                  Rsvp.ikut => 'Ikut',
                  Rsvp.tunggu => 'Daftar tunggu',
                  Rsvp.tidak => 'Tidak ikut',
                  null => 'Belum jawab',
                }, style: YbText.body(size: 13, color: YbColors.muted)),
                if (below) ...[const SizedBox(height: 8), choices],
              ],
            ),
          ),
          if (!below) ...[const SizedBox(width: 12), choices],
        ],
      ),
    );
  }
}

/// K8 Kehadiran sesi, mulai harinya.
class AttendancePage extends ConsumerWidget {
  const AttendancePage({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = ref.watch(manageProvider.select((s) => s.eventById(eventId)));
    if (event == null) return const MissingSession();
    if (attendanceOpen(event, ref.watch(nowProvider)())) {
      return _Present(event);
    }
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const YbNightHeader(title: 'Kehadiran'),
          Expanded(
            child: YbCourtEmpty(
              title: 'Belum waktunya dicatat',
              message:
                  'Kehadiran bisa dicatat mulai '
                  '${formatFullDate(event.start)}.',
              actionLabel: 'Atur yang ikut',
              onAction: () => context.pushReplacement('/sesi/$eventId/ikut'),
            ),
          ),
        ],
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
        title: 'Kehadiran',
        when: '${e.title}, ${formatFullDate(e.start)}',
        emptyTitle: 'Belum ada member untuk dicatat',
        header: _PresentHeader(members: members, present: present),
        searchable: true,
        actionLabel: all ? 'Kosongkan' : 'Pilih semua',
        onAction: () =>
            _edit(() => all ? _present.clear() : _present.addAll(ids)),
        row: (m) {
          final here = _present.contains(m.id);
          return _PresentRow(
            member: m,
            here: here,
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

/// Jumlah yang hadir, dan wajah membernya: yang hadir berwarna.
class _PresentHeader extends StatelessWidget {
  const _PresentHeader({required this.members, required this.present});

  final List<Member> members;
  final Set<String> present;

  static const _max = 6;

  @override
  Widget build(BuildContext context) {
    // Yang hadir di depan, supaya tetap terlihat kalau membernya banyak.
    final sorted = [
      for (final m in members)
        if (present.contains(m.id)) m,
      for (final m in members)
        if (!present.contains(m.id)) m,
    ];
    final shown = members.length > _max ? _max - 1 : members.length;
    final count = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              YbRollingText(
                '${present.length}',
                style: YbText.score(size: 84, color: YbColors.accent),
              ),
              const SizedBox(width: 5),
              Text(
                'hadir',
                style: YbText.body(
                  size: 17,
                  weight: FontWeight.w600,
                  color: YbColors.onNight,
                ),
              ),
            ],
          ),
        ),
        Text(
          'dari ${members.length} member',
          style: YbText.body(size: 13, color: YbBrand.nightMuted),
        ),
      ],
    );
    if (ybNarrow(context)) return count;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: count),
        const SizedBox(width: 12),
        ExcludeSemantics(
          child: SizedBox(
            width: 168,
            child: Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (final m in sorted.take(shown))
                  YbAvatar(
                    m.initials,
                    photoPath: present.contains(m.id) ? m.photoPath : null,
                    size: 50,
                    fill: present.contains(m.id) ? null : YbBrand.nightOut,
                    ink: present.contains(m.id) ? null : YbBrand.nightOutInk,
                  ),
                if (members.length > shown)
                  YbAvatar(
                    '+${members.length - shown}',
                    size: 50,
                    fill: YbBrand.nightPending,
                    ink: YbColors.onNight,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Satu member dengan kotak centang hadir. Yang hadir barisnya putih.
class _PresentRow extends StatelessWidget {
  const _PresentRow({
    required this.member,
    required this.here,
    required this.onTap,
  });

  final Member member;
  final bool here;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = member;
    final label = here ? 'Hadir' : 'Tidak hadir';
    // Di layar sempit tulisannya di bawah nama, supaya namanya terbaca utuh.
    final below = ybCompact(context);
    final status = Text(
      label,
      style: YbText.body(
        size: 13,
        weight: FontWeight.w600,
        color: here ? YbColors.success : YbColors.muted,
      ),
    );
    return Semantics(
      key: ValueKey('baris-${m.name}'),
      checked: here,
      enabled: true,
      label: '${m.name}, $label, ${m.typeShort}',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: here ? YbColors.surface : YbColors.bg,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 62),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: YbColors.line)),
            ),
            child: Row(
              children: [
                YbAvatar(
                  m.initials,
                  photoPath: m.photoPath,
                  size: 40,
                  fill: here ? null : YbColors.quiet,
                  ink: here ? null : YbColors.muted,
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _NameLine(m, here: here),
                      if (below) status,
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (!below) ...[status, const SizedBox(width: 10)],
                AnimatedContainer(
                  duration: YbMotion.of(context, YbMotion.exit),
                  curve: YbMotion.curve,
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: here ? YbColors.success : null,
                    borderRadius: BorderRadius.circular(9),
                    border: here
                        ? null
                        : Border.all(color: YbColors.control, width: 2),
                  ),
                  child: here
                      ? Icon(
                          Icons.check_rounded,
                          size: 21,
                          color: YbColors.surface,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Kerangka kedua halaman: kepala dengan angkanya, cari nama, dan daftar
/// member.
class _MemberList extends ConsumerStatefulWidget {
  const _MemberList({
    required this.title,
    required this.when,
    required this.emptyTitle,
    required this.header,
    required this.searchable,
    this.warning,
    required this.actionLabel,
    required this.onAction,
    required this.row,
    required this.button,
    this.inset = false,
  });

  final String title;
  final String when;
  final String emptyTitle;
  final Widget header;

  /// Kolom cari dan tombol untuk semua member sekaligus.
  final bool searchable;
  final String? warning;

  /// Null kalau tidak ada gunanya.
  final String? actionLabel;
  final VoidCallback onAction;
  final Widget Function(Member m) row;
  final Widget button;

  /// Barisnya berjarak dari tepi layar dan bergaris di antaranya. Tanpa ini
  /// barisnya selebar layar dan mengurus garisnya sendiri.
  final bool inset;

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
    if (all.isEmpty) {
      return Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            YbNightHeader(title: widget.title),
            Expanded(
              child: YbCourtEmpty(
                title: widget.emptyTitle,
                message: 'Tambah member dulu, lalu kembali ke sini.',
                actionLabel: 'Tambah member',
                onAction: () => context.push('/member/baru'),
              ),
            ),
          ],
        ),
      );
    }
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
          bottom: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.when),
              const SizedBox(height: 10),
              DefaultTextStyle.merge(
                textAlign: TextAlign.start,
                child: widget.header,
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
        body: YbGlassBottomLayout(
          // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
          body: Builder(
            // Bukan ListView: awal daftar harus tetap ada untuk digulir ke
            // sana saat halaman diganti.
            builder: (context) => SingleChildScrollView(
              padding: EdgeInsets.only(bottom: ybScrollBottom(context, 20)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _content(context, members),
              ),
            ),
          ),
          bar: BottomActionBar(children: [Expanded(child: widget.button)]),
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, List<Member> members) {
    final rows = [
      for (final m in ybPageSlice(members, _page, _pageSize)) widget.row(m),
    ];
    return [
      if (widget.searchable)
        Container(
          key: _listStart,
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.only(left: 20, right: 8),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: YbColors.line)),
          ),
          child: Row(
            children: [
              Icon(Icons.search_rounded, size: 20, color: YbColors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() => _page = 0),
                  textInputAction: TextInputAction.search,
                  style: YbText.body(),
                  decoration: InputDecoration(
                    hintText: 'Cari nama member',
                    hintStyle: YbText.body(color: YbColors.muted),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              if (widget.actionLabel case final label?)
                TextButton(onPressed: widget.onAction, child: Text(label)),
            ],
          ),
        )
      else
        SizedBox(key: _listStart, height: 12),
      if (widget.warning case final warning?)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Text(
            warning,
            style: YbText.body(
              size: 13,
              weight: FontWeight.w600,
              color: YbColors.warning,
            ),
          ),
        ),
      if (members.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
          child: Text(
            'Tidak ada member dengan nama itu.',
            textAlign: TextAlign.center,
            style: YbText.body(color: YbColors.muted),
          ),
        )
      else if (widget.inset)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: YbFlatList(children: rows),
        )
      else
        ...rows,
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
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.push('/member/baru'),
            icon: const Icon(Icons.add_rounded, size: 19),
            label: const Text('Tambah pemain baru'),
          ),
        ),
      ),
    ];
  }
}

/// Nama dan jenis membernya dalam satu kalimat. Nama yang panjang mengecil
/// supaya tidak patah di tengah kata.
class _NameLine extends StatelessWidget {
  const _NameLine(this.member, {required this.here});

  final Member member;
  final bool here;

  @override
  Widget build(BuildContext context) {
    final style = YbText.body(
      size: 16,
      weight: here ? FontWeight.w700 : FontWeight.w500,
      color: here ? YbColors.ink : YbColors.muted,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final size = ybFitSize(
          context,
          member.name.split(RegExp(r'\s+')),
          style,
          box.maxWidth,
          min: 11,
        );
        final scaler = MediaQuery.textScalerOf(context);
        return Text.rich(
          textScaler: TextScaler.noScaling,
          TextSpan(
            text: member.name,
            style: style.copyWith(fontSize: size),
            children: [
              TextSpan(
                text: ' ${member.typeShort}',
                style: YbText.body(
                  size: min(scaler.scale(13), size),
                  color: YbColors.muted,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
