import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart' show ybMinTap;
import '../../../app/theme.dart';
import '../../../core/widgets/court_scene.dart' show YbCourtEmpty;
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/fit_text.dart'
    show YbFitText, ybStacked, ybWithText;
import '../../../core/widgets/money.dart' show YbBigMoney;
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/manage_models.dart';
import '../state/manage_providers.dart';
import 'manage_art.dart';
import 'manage_widgets.dart';
import 'session_page.dart' show MissingSession;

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
    if (event == null) return const MissingSession();

    final players = [for (final id in event.attendees) ?state.memberById(id)]
      ..sort((a, b) => a.name.compareTo(b.name));
    final total = players.fold(0, (sum, m) => sum + event.billFor(m.id, sys));
    final perMatch = sys.usageMode == UsageMode.perMatch;
    if (players.isEmpty) {
      final now = ref.watch(nowProvider)();
      return Scaffold(
        body: YbNightLayout(
          header: YbNightHeader(
            title: 'Catat pemakaian',
            bottom: Text(formatFullDate(event.start)),
          ),
          body: YbCourtEmpty(
            title: 'Kehadiran belum dicatat',
            message:
                'Catat siapa yang hadir dulu, lalu pemakaiannya bisa diisi.',
            art: const ManageArtwork(ManageArt.score),
            actionLabel: attendanceAction(event, now),
            onAction: () => context.push(attendancePath(event, now)),
          ),
        ),
      );
    }
    final coach = event.coachFee ?? 0;
    final sum = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Total ${players.length} pemain',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(formatRupiah(total), style: YbText.score(size: 32)),
        ),
      ],
    );
    final bills = FilledButton(
      style: const ButtonStyle(
        minimumSize: WidgetStatePropertyAll(Size(164, 52)),
      ),
      // Belum ada yang diisi, jadi belum ada tagihannya.
      onPressed: total == 0
          ? null
          : () => context.push('/sesi/$eventId/tagihan'),
      child: const Text('Lihat tagihan'),
    );

    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: perMatch ? 'Catat per match' : 'Catat pemakaian',
          bottom: Text(
            [
              formatFullDate(event.start),
              if (coach > 0) 'sudah dengan pelatih ${formatRupiah(coach)}',
            ].join(', '),
          ),
        ),
        body: YbGlassBottomLayout(
          // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
          body: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.only(bottom: ybScrollBottom(context, 20)),
              children: [
                if (perMatch)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: _MatchList(event: event, players: players),
                  )
                else ...[
                  _UsageHead(
                    present: players.length,
                    matchPrice: sys.matchPrice,
                    shuttlePrice: sys.shuttlePrice,
                  ),
                  _Paged(
                    items: players,
                    builder: (shown) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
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
          bar: BottomActionBar(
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
        ),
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

  Widget _who() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      YbFitText(
        member.name,
        style: YbText.display(size: 17),
        minSize: 15,
        maxLines: 3,
      ),
      Text(
        formatRupiah(bill),
        style: YbText.body(size: 13, color: YbColors.muted),
      ),
    ],
  );

  /// Satu baris per pemain: nama dan jumlahnya di kiri, lalu dua penghitung di
  /// bawah kolomnya masing-masing.
  Widget _inColumns() => _framed(
    Row(
      children: [
        Expanded(child: _who()),
        for (final (label, value, set) in _counters) ...[
          const SizedBox(width: _UsageColumns.gap),
          SizedBox(
            width: _UsageColumns.width,
            child: _FlipStepper(
              label: label,
              value: value,
              lime: label == 'Match',
              onChanged: set,
            ),
          ),
        ],
      ],
    ),
  );

  Widget _framed(Widget child) => Container(
    padding: _UsageColumns.pad,
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: YbColors.line)),
    ),
    child: child,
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
  Widget _stacked() => _framed(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _who(),
        for (final (label, value, set) in _counters) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: YbFitText(
                  label,
                  style: YbText.body(size: 14, color: YbColors.muted),
                  minSize: 12,
                ),
              ),
              SizedBox(
                width: _UsageColumns.width,
                child: _FlipStepper(
                  label: label,
                  value: value,
                  lime: label == 'Match',
                  onChanged: set,
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

/// Ukuran kolom daftar pemakaian, dipakai kepala daftar dan tiap barisnya.
abstract final class _UsageColumns {
  /// Dua tombol dan angkanya.
  static const width = 122.0;
  static const gap = 4.0;

  static const pad = EdgeInsets.fromLTRB(20, 12, 14, 12);

  /// Cukup lebar untuk nama dan dua penghitung bersebelahan.
  static bool fits(BuildContext context, double max) =>
      max - (width + gap) * 2 - pad.horizontal >= ybWithText(context, 72);
}

/// Kepala kolom: yang hadir, lalu Match dan Shuttlecock dengan harganya.
class _UsageHead extends StatelessWidget {
  const _UsageHead({
    required this.present,
    required this.matchPrice,
    required this.shuttlePrice,
  });

  final int present;
  final int matchPrice;
  final int shuttlePrice;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final fits = _UsageColumns.fits(context, box.maxWidth);
      final count = Text(
        '$present hadir',
        style: YbText.body(size: 15, weight: FontWeight.w600),
      );
      Widget price(String label, int price, bool shuttle) => Column(
        crossAxisAlignment: fits
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          UsageIcon(shuttle: shuttle),
          const SizedBox(height: 4),
          Text(
            label,
            softWrap: false,
            style: YbText.body(size: 13, weight: FontWeight.w600),
          ),
          Text(
            formatRupiah(price),
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
        ],
      );
      final prices = [
        price('Match', matchPrice, false),
        price('Shuttlecock', shuttlePrice, true),
      ];
      return Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 14, 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: YbColors.line)),
        ),
        child: fits
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: count),
                  for (final p in prices) ...[
                    const SizedBox(width: _UsageColumns.gap),
                    SizedBox(width: _UsageColumns.width, child: p),
                  ],
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  count,
                  Wrap(spacing: 28, runSpacing: 10, children: prices),
                ],
              ),
      );
    },
  );
}

/// Angka di papan skor lipat dengan tombol kurang dan tambah.
class _FlipStepper extends StatelessWidget {
  const _FlipStepper({
    required this.label,
    required this.value,
    required this.lime,
    required this.onChanged,
  });

  final String label;
  final int value;

  /// Angkanya limau; selain itu putih.
  final bool lime;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    // Bidang sentuhnya 48, menumpang sedikit di tepi angka. Ikonnya tetap di
    // tengah sisa ruang di samping angka.
    Widget button(
      IconData icon,
      String tip,
      VoidCallback? onTap, {
      required bool left,
    }) => Positioned(
      left: left ? 0 : null,
      right: left ? null : 0,
      top: 0,
      bottom: 0,
      width: ybMinTap,
      child: IconButton(
        tooltip: tip,
        onPressed: onTap,
        padding: EdgeInsets.only(left: left ? 0 : 8, right: left ? 8 : 0),
        style: IconButton.styleFrom(
          foregroundColor: YbColors.primary,
          disabledForegroundColor: YbColors.control.withValues(alpha: 0.5),
          minimumSize: Size(ybMinTap, 54),
        ),
        icon: Icon(icon, size: 22),
      ),
    );
    return SizedBox(
      height: 54,
      child: Stack(
        children: [
          Center(
            child: Semantics(
              label: '$label $value',
              excludeSemantics: true,
              child: Container(
                width: 42,
                height: 54,
                decoration: BoxDecoration(
                  color: YbBrand.chipNight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: YbRollingText(
                          '$value',
                          style: YbText.score(
                            size: 38,
                            color: lime ? YbColors.accent : YbColors.onNight,
                          ),
                        ),
                      ),
                    ),
                    // Lipatan papan skornya.
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 26,
                      child: Container(height: 2, color: YbBrand.nightLine),
                    ),
                  ],
                ),
              ),
            ),
          ),
          button(
            Icons.remove_rounded,
            'Kurangi $label',
            value > 0 ? () => onChanged(value - 1) : null,
            left: true,
          ),
          button(
            Icons.add_rounded,
            'Tambah $label',
            () => onChanged(value + 1),
            left: false,
          ),
        ],
      ),
    );
  }
}

/// Penambah/pengurang angka kecil: "Match − 3 +". Namanya memakai sisa lebar
/// supaya "Shuttlecock" tidak terpenggal di layar kecil.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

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
          constraints: BoxConstraints(minWidth: 32),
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
          20,
          0,
          20,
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

    if (rows.isEmpty) {
      return Scaffold(
        body: YbNightLayout(
          header: const YbNightHeader(title: 'Periksa tagihan'),
          body: YbCourtEmpty(
            title: 'Belum ada pemakaian',
            message: 'Isi match dan shuttlecock tiap pemain dulu.',
            art: const ManageArtwork(ManageArt.score),
            children: [
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: YbColors.quiet,
                  foregroundColor: YbColors.ink,
                ),
                onPressed: () => context.pop(),
                child: const Text('Kembali'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: YbNightLayout(
        header: YbNightHeader(
          title: 'Periksa tagihan',
          bottom: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${rows.length} pemain, ${formatFullDate(event.start)}'),
              YbBigMoney(total, size: 58, color: YbColors.onNight),
              const SizedBox(height: 4),
            ],
          ),
        ),
        body: YbGlassBottomLayout(
          // Builder: jarak bawah dibaca di bawah YbGlassBottomLayout.
          body: Builder(
            builder: (context) => ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                ybScrollBottom(context, 20),
              ),
              children: [
                if (event.billsSent)
                  const Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: YbTag(
                        'Tagihan sudah dikirim',
                        tone: YbTagTone.success,
                        icon: Icons.check_rounded,
                        pill: true,
                      ),
                    ),
                  ),
                _Paged(
                  items: rows,
                  builder: (shown) => YbFlatList(
                    children: [
                      for (final (m, u, bill) in shown)
                        YbListRow(
                          flat: true,
                          leading: YbAvatar(
                            m.initials,
                            size: 36,
                            photoPath: m.photoPath,
                          ),
                          title: m.name,
                          subtitle: [
                            '${u.matches} match',
                            '${u.shuttles} shuttlecock',
                            if ((event.coachFee ?? 0) > 0) 'pelatih',
                          ].join(', '),
                          trailing: Text(
                            formatRupiahShort(bill).replaceFirst('Rp', ''),
                            semanticsLabel: formatRupiah(bill),
                            style: YbText.score(size: 23),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          bar: BottomActionBar(
            children: [
              Expanded(
                child: FilledButton.icon(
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
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 19),
                  label: Text(
                    event.billsSent ? 'Kirim ulang tagihan' : 'Kirim tagihan',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
