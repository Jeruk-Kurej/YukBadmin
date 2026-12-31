import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/fit_text.dart'
    show YbFitText, ybStacked, ybWithText;
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../pb/data/pb_models.dart' show dayNames;
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_widgets.dart';
import 'sessions_page.dart' show MissingSession;

/// K23 Catat pemakaian (per orang) dan K23b Catat per match, untuk PB yang
/// iurannya dihitung per orang setelah main.
class UsagePage extends ConsumerWidget {
  const UsagePage({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final event = state.eventById(eventId);
    final sys = state.duesSystem;
    if (event == null) {
      return Scaffold(
        body: YbNightLayout(
          header: const YbNightHeader(title: 'Catat pemakaian'),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  YbEmptyState(
                    look: YbCardLook.edged,
                    icon: Icons.event_busy_outlined,
                    title: 'Sesi tidak ditemukan',
                    message: 'Sesi ini mungkin sudah dihapus.',
                    actionLabel: 'Kembali',
                    onAction: () => context.pop(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final players = [for (final id in event.attendees) ?state.memberById(id)]
      ..sort((a, b) => a.name.compareTo(b.name));
    final total = players.fold(0, (sum, m) => sum + event.billFor(m.id, sys));
    final perMatch = sys.usageMode == UsageMode.perMatch;
    final date =
        '${dayNames[event.start.weekday]}, ${event.start.day} ${monthNames[event.start.month - 1].substring(0, 3)}';
    final sum = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Total ${players.length} pemain',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
        Text(formatRupiah(total), style: YbText.display(size: 22)),
      ],
    );
    final bills = FilledButton(
      style: FilledButton.styleFrom(minimumSize: const Size(150, 52)),
      // Belum ada yang diisi, jadi belum ada tagihannya.
      onPressed: total == 0
          ? null
          : () => context.push('/sesi/$eventId/tagihan'),
      child: const Text('Lihat tagihan'),
    );

    return Scaffold(
      // Bar bawah kaca: isi lewat di baliknya.
      extendBody: true,
      body: YbNightLayout(
        header: YbNightHeader(
          title: perMatch ? 'Catat per match' : 'Catat pemakaian',
          bottom: Text(
            perMatch
                ? '$date · Pilih 4 pemain dan jumlah shuttlecock.'
                : '$date\nMatch ${formatRupiah(sys.matchPrice)} · Shuttlecock\u00A0${formatRupiah(sys.shuttlePrice)}',
          ),
        ),
        body: SafeArea(
          bottom: false,
          // Builder: jarak bawah dibaca di dalam Scaffold (sudah termasuk bar).
          child: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.fromLTRB(16, 8, 16, ybScrollBottom(context)),
              children: [
                if (players.isEmpty)
                  YbEmptyState(
                    look: YbCardLook.edged,
                    icon: Icons.how_to_reg_outlined,
                    title: 'Kehadiran belum dicatat',
                    message: 'Catat siapa yang hadir dulu, lalu pemakaiannya bisa diisi.',
                    actionLabel: attendanceAction(
                      event,
                      ref.watch(nowProvider)(),
                    ),
                    onAction: () => context.push('/sesi/$eventId/kehadiran'),
                  )
                else if (perMatch)
                  _MatchList(event: event, players: players)
                else ...[
                  Text(
                    [
                      '${players.length} hadir',
                      if (event.coachFee case final coach? when coach > 0)
                        'sudah dengan pelatih ${formatRupiah(coach)}',
                    ].join(' · '),
                    style: YbText.body(size: 14, color: YbColors.muted),
                  ),
                  const SizedBox(height: 8),
                  _Paged(
                    items: players,
                    builder: (shown) => YbGroup(
                      look: YbCardLook.edged,
                      children: [
                        const _UsageHead(),
                        for (final m in shown)
                          _UsageRow(
                            key: ValueKey(m.id),
                            member: m,
                            usage: event.usage[m.id] ?? const Usage(),
                            bill: event.billFor(m.id, sys),
                            onChanged: (u) => ref
                                .read(manageProvider.notifier)
                                .setUsage(eventId, m.id, u),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: players.isEmpty
          ? null
          : BottomActionBar(
              children: ybStacked(context)
                  ? [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          spacing: 10,
                          children: [sum, bills],
                        ),
                      ),
                    ]
                  : [Expanded(child: sum), const SizedBox(width: 12), bills],
            ),
    );
  }
}

/// Daftar pemain yang dibagi 10 per halaman. Angka dan pilihannya disimpan
/// di luar, jadi tidak hilang saat pindah halaman.
class _Paged<T> extends StatefulWidget {
  const _Paged({required this.items, required this.builder});

  final List<T> items;
  final Widget Function(List<T> shown) builder;

  @override
  State<_Paged<T>> createState() => _PagedState<T>();
}

class _PagedState<T> extends State<_Paged<T>> {
  static const _size = 10;
  int _page = 0;

  void _goToPage(int page) {
    setState(() => _page = page);
    // Barisnya tinggi: kembali ke atas supaya halaman baru terbaca dari awal.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        duration: YbMotion.of(context, const Duration(milliseconds: 250)),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = ybPageCount(widget.items.length, _size);
    // Yang hadir bisa berkurang selagi halaman terakhir terbuka.
    if (_page >= count) _page = count - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.builder(ybPageSlice(widget.items, _page, _size)),
        if (count > 1) ...[
          const SizedBox(height: 14),
          Center(
            child: YbPager(page: _page, pageCount: count, onChanged: _goToPage),
          ),
        ],
      ],
    );
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow({
    super.key,
    required this.member,
    required this.usage,
    required this.bill,
    required this.onChanged,
  });

  final Member member;
  final Usage usage;
  final int bill;
  final ValueChanged<Usage> onChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) =>
        _UsageColumns.fits(context, box.maxWidth) ? _inColumns() : _stacked(),
  );

  Widget _bill() => Text(
    formatRupiah(bill),
    style: YbText.body(
      size: 14,
      weight: bill == 0 ? FontWeight.w400 : FontWeight.w600,
      color: bill == 0 ? YbColors.muted : YbColors.ink,
    ),
  );

  /// Satu baris per pemain: nama dan jumlahnya di kiri, lalu dua penghitung di
  /// bawah kolomnya masing-masing.
  Widget _inColumns() => Padding(
    padding: _UsageColumns.pad,
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                member.name,
                style: YbText.body(size: 15, weight: FontWeight.w600),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              _bill(),
            ],
          ),
        ),
        for (final (label, value, set) in _counters)
          SizedBox(
            width: _UsageColumns.width,
            child: _Stepper(
              label: label,
              value: value,
              onChanged: set,
              showLabel: false,
            ),
          ),
      ],
    ),
  );

  List<(String, int, ValueChanged<int>)> get _counters => [
    ('Match', usage.matches, (v) => onChanged(usage.copyWith(matches: v))),
    (
      'Shuttlecock',
      usage.shuttles,
      (v) => onChanged(usage.copyWith(shuttles: v)),
    ),
  ];

  /// Layar sempit atau huruf besar: tiap penghitung di barisnya sendiri,
  /// lengkap dengan namanya.
  Widget _stacked() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              YbAvatar(
                member.initials,
                size: 36,
                photoPath: member.photoPath,
                zoomable: true,
              ),
              const SizedBox(width: 10),
              // Jumlahnya di bawah nama, sama seperti tampilan berkolom.
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    YbFitText(
                      member.name,
                      style: YbText.body(size: 16, weight: FontWeight.w600),
                      minSize: 16,
                      maxLines: 3,
                    ),
                    _bill(),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Column(
            children: [
              for (final (label, value, set) in _counters)
                _Stepper(label: label, value: value, onChanged: set),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ukuran kolom daftar pemakaian, dipakai kepala daftar dan tiap barisnya.
abstract final class _UsageColumns {
  /// Dua tombol 48 dan angkanya.
  static const width = 120.0;

  static const pad = EdgeInsets.fromLTRB(14, 10, 4, 10);

  /// Cukup lebar untuk nama dan dua penghitung bersebelahan.
  static bool fits(BuildContext context, double max) =>
      max - width * 2 - pad.horizontal >= ybWithText(context, 88);
}

/// Nama kolom daftar pemakaian, sekali saja di atas.
class _UsageHead extends StatelessWidget {
  const _UsageHead();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (!_UsageColumns.fits(context, box.maxWidth)) {
        return const SizedBox.shrink();
      }
      final style = YbText.body(size: 13, color: YbColors.muted);
      return ExcludeSemantics(
        child: Padding(
          padding: _UsageColumns.pad,
          child: Row(
            children: [
              Expanded(child: Text('Pemain', style: style)),
              for (final label in const ['Match', 'Shuttlecock'])
                SizedBox(
                  width: _UsageColumns.width,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    softWrap: false,
                    style: style,
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// Penambah/pengurang angka kecil: "Match − 3 +". Namanya memakai sisa lebar
/// supaya "Shuttlecock" tidak terpenggal di layar kecil. Tanpa [showLabel],
/// namanya sudah ada di kepala kolom.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.onChanged,
    this.showLabel = true,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData icon, String tip, VoidCallback? onTap) => IconButton(
      tooltip: tip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: YbColors.bg,
        fixedSize: const Size(36, 36),
        minimumSize: const Size(36, 36),
      ),
      icon: Icon(icon, size: 18, color: YbColors.ink),
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (showLabel)
          Expanded(
            child: Text(
              label,
              style: YbText.body(size: 14, color: YbColors.muted),
            ),
          ),
        btn(
          Icons.remove_rounded,
          'Kurangi $label',
          value > 0 ? () => onChanged(value - 1) : null,
        ),
        ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: showLabel ? 32 : 24,
            maxWidth: showLabel ? double.infinity : 24,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$value',
              softWrap: false,
              style: YbText.body(size: 16, weight: FontWeight.w600),
            ),
          ),
        ),
        btn(Icons.add_rounded, 'Tambah $label', () => onChanged(value + 1)),
      ],
    );
  }
}

/// K23b: daftar match, tiap match empat pemain dan jumlah shuttlecock.
class _MatchList extends ConsumerWidget {
  const _MatchList({required this.event, required this.players});

  final SessionEvent event;
  final List<Member> players;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(manageProvider.notifier);
    String first(String id) =>
        players.where((m) => m.id == id).firstOrNull?.name.split(' ').first ??
        '?';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${event.matches.length} match',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
        const SizedBox(height: 8),
        if (event.matches.isNotEmpty)
          YbGroup(
            children: [
              for (final (i, m) in event.matches.indexed)
                YbListRow(
                  title: 'Match ${i + 1} · Lapangan ${m.court}',
                  subtitle: m.players.map(first).join(', '),
                  trailing: Text(
                    '${m.shuttles} shuttlecock',
                    style: YbText.body(size: 14, color: YbColors.muted),
                  ),
                  onTap: () async {
                    final edited = await _editMatch(context, players, m);
                    if (edited == null) return;
                    final list = [...event.matches];
                    if (edited.players.isEmpty) {
                      list.removeAt(i);
                    } else {
                      list[i] = edited;
                    }
                    notifier.setMatches(event.id, list);
                  },
                ),
            ],
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: () async {
            final next = event.matches.isEmpty
                ? 1
                : event.matches.last.court % event.courts + 1;
            final m = await _editMatch(
              context,
              players,
              MatchRecord(court: next, players: const []),
            );
            if (m == null || m.players.isEmpty) return;
            notifier.setMatches(event.id, [...event.matches, m]);
          },
          icon: const Icon(Icons.add_rounded, size: 20),
          label: const Text('Tambah match'),
        ),
      ],
    );
  }
}

Future<MatchRecord?> _editMatch(
  BuildContext context,
  List<Member> players,
  MatchRecord initial,
) => showModalBottomSheet<MatchRecord>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _MatchSheet(players: players, initial: initial),
);

class _MatchSheet extends StatefulWidget {
  const _MatchSheet({required this.players, required this.initial});

  final List<Member> players;
  final MatchRecord initial;

  @override
  State<_MatchSheet> createState() => _MatchSheetState();
}

class _MatchSheetState extends State<_MatchSheet> {
  late final _picked = {...widget.initial.players};
  late int _shuttles = widget.initial.shuttles;
  late int _court = widget.initial.court;
  String? _error;

  /// Kalau pemainnya dibagi per halaman, yang dipilih di halaman lain tidak
  /// terlihat, jadi namanya ditulis.
  String get _pickedText {
    final count = '${_picked.length} dari 4 dipilih';
    if (widget.players.length <= _PagedState._size || _picked.isEmpty) {
      return count;
    }
    final names = [
      for (final m in widget.players)
        if (_picked.contains(m.id)) m.name.split(' ').first,
    ];
    return '$count: ${names.join(', ')}';
  }

  Future<void> _remove() async {
    final navigator = Navigator.of(context);
    final ok = await confirmDestructive(
      context,
      title: 'Hapus match ini?',
      message:
          'Pemain dan shuttlecock di match ini tidak lagi dihitung di tagihan.',
      confirmLabel: 'Hapus match',
    );
    // Daftar pemain kosong berarti match dihapus.
    if (ok && navigator.mounted) {
      navigator.pop(MatchRecord(court: _court, players: const []));
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Pilih 4 pemain', style: YbText.display(size: 20)),
              const SizedBox(height: 4),
              Text(
                _pickedText,
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: _Paged(
                    items: widget.players,
                    builder: (shown) => Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final m in shown)
                          YbChoiceChip(
                            label: m.name.split(' ').first,
                            selected: _picked.contains(m.id),
                            onTap: () => setState(() {
                              _error = null;
                              if (!_picked.remove(m.id)) {
                                if (_picked.length >= 4) {
                                  _error = 'Satu match berisi 4 pemain. Lepas satu dulu.';
                                } else {
                                  _picked.add(m.id);
                                }
                              }
                            }),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_error != null) FieldError(_error!),
              const SizedBox(height: 16),
              _Stepper(
                label: 'Shuttlecock',
                value: _shuttles,
                onChanged: (v) => setState(() => _shuttles = v),
              ),
              _Stepper(
                label: 'Lapangan',
                value: _court,
                onChanged: (v) => setState(() => _court = v.clamp(1, 20)),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (widget.initial.players.isNotEmpty) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: YbColors.error,
                          minimumSize: const Size(0, 52),
                        ),
                        onPressed: _remove,
                        icon: const Icon(YbDeleteButton.icon, size: 20),
                        label: const Text('Hapus match'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        if (_picked.length < 2) {
                          setState(
                            () => _error = 'Pilih minimal 2 pemain (tunggal) atau 4 (ganda).',
                          );
                          return;
                        }
                        Navigator.of(context).pop(
                          MatchRecord(
                            court: _court,
                            players: _picked.toList(),
                            shuttles: _shuttles,
                          ),
                        );
                      },
                      child: const Text('Simpan match'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// K23c Ringkasan tagihan sesi, lalu kirim ke semua pemain.
class BillSummaryPage extends ConsumerWidget {
  const BillSummaryPage({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(manageProvider);
    final event = state.eventById(eventId);
    final sys = state.duesSystem;
    if (event == null) return const MissingSession();
    final rows = [
      for (final u in event.chargeableUsage)
        if (state.memberById(u.key) case final m?
            when event.billFor(m.id, sys) > 0)
          (m, u.value, event.billFor(m.id, sys)),
    ]..sort((a, b) => a.$1.name.compareTo(b.$1.name));
    final total = rows.fold(0, (s, r) => s + r.$3);

    return Scaffold(
      // Bar bawah kaca: isi lewat di baliknya.
      extendBody: true,
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Tagihan sesi',
          bottom: Text('${rows.length} pemain · ${formatRupiah(total)}'),
        ),
        body: SafeArea(
          bottom: false,
          // Builder: jarak bawah dibaca di dalam Scaffold (sudah termasuk bar).
          child: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.fromLTRB(16, 8, 16, ybScrollBottom(context)),
              children: [
                if (rows.isEmpty)
                  YbEmptyState(
                    look: YbCardLook.edged,
                    icon: Icons.receipt_long_outlined,
                    title: 'Belum ada pemakaian',
                    message: 'Isi match dan shuttlecock tiap pemain dulu.',
                    actionLabel: 'Kembali',
                    onAction: () => context.pop(),
                  )
                else
                  _Paged(
                    items: rows,
                    builder: (shown) => YbGroup(
                      children: [
                        for (final (m, u, bill) in shown)
                          YbListRow(
                            leading: YbAvatar(
                              m.initials,
                              size: 40,
                              photoPath: m.photoPath,
                            ),
                            title: m.name,
                            subtitle: [
                              '${u.matches} match',
                              '${u.shuttles} shuttlecock',
                              if ((event.coachFee ?? 0) > 0) 'pelatih',
                            ].join(' · '),
                            trailing: Text(
                              formatRupiah(bill),
                              style: YbText.body(
                                size: 16,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                if (event.billsSent) ...[
                  const SizedBox(height: 12),
                  const YbTag(
                    'Tagihan sudah dikirim',
                    tone: YbTagTone.success,
                    icon: Icons.check_rounded,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: rows.isEmpty
          ? null
          : BottomActionBar(
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton(
                        onPressed: () {
                          ref.read(manageProvider.notifier).sendBills(eventId);
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Tagihan dikirim ke ${rows.length} pemain',
                                ),
                              ),
                            );
                          context.go('/kelola/iuran');
                        },
                        child: Text(
                          event.billsSent
                              ? 'Kirim ulang tagihan'
                              : 'Kirim tagihan ke ${rows.length} pemain',
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: () => context.pop(),
                        child: const Text('Ubah pemakaian'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
