import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/night_search.dart';
import '../../../core/widgets/tab_back.dart' show YbFresh, YbFreshRow;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../location/state/location_providers.dart';
import '../data/pb_models.dart';
import '../data/join_request.dart';
import '../state/join_request_providers.dart';
import '../state/providers.dart';
import 'filter_sheet.dart';
import 'level_guide.dart';
import 'map_page.dart';
import 'pb_card.dart';

/// P4 Cari PB (daftar) dan P5 Cari PB (peta). Keduanya memakai pencarian
/// dan filter yang sama, jadi hasilnya selalu sama.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key, this.mapView = false});

  /// Tampilan peta (subhalaman `/cari/peta`), bukan daftar.
  final bool mapView;

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  late final _query = TextEditingController(
    text: ref.read(filterProvider).query,
  );
  bool get _mapView => widget.mapView;

  /// PB per halaman di daftar. Kartu PB tinggi, jadi lima sudah satu layar
  /// penuh lebih.
  static const _pageSize = 5;
  int _page = 0;
  final _listTop = GlobalKey();

  void _goToPage(int page) {
    setState(() => _page = page);
    // Kembali ke awal daftar supaya halaman baru terbaca dari atas.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _listTop.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: YbMotion.of(ctx, const Duration(milliseconds: 250)),
        );
      }
    });
  }

  void _clearAll() {
    _query.clear();
    ref.read(filterProvider.notifier).set(const PbFilter());
  }

  /// Kolom pencarian, pilihan level, dan chip filter, dipakai di tampilan
  /// daftar dan peta.
  List<Widget> _controls(
    PbFilter filter,
    bool nightOnly, {
    bool levels = true,
  }) {
    final myLevel = ref.watch(preferencesProvider).level;
    return [
      YbNightSearch(
        controller: _query,
        hint: 'Cari nama PB, GOR, atau kota',
        onChanged: ref.read(filterProvider.notifier).setQuery,
      ),
      if (levels) ...[
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: LevelHeading(
            color: YbColors.onNight.withValues(alpha: 0.75),
            iconColor: YbColors.accent,
          ),
        ),
        YbEqualChips(
          letters: 1,
          children: [
            for (final l in Level.values)
              _LevelSquare(
                level: l,
                selected: filter.levels.contains(l),
                mine: l == myLevel,
                onTap: () {
                  final next = {...filter.levels};
                  if (!next.remove(l)) next.add(l);
                  ref
                      .read(filterProvider.notifier)
                      .set(filter.copyWith(levels: next));
                },
              ),
          ],
        ),
      ],
      const SizedBox(height: 14),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(
          children: [
            _FilterButton(
              key: _mapView ? null : TourKeys.searchFilter,
              count: filter.activeCount,
              onTap: () => showFilterSheet(context),
            ),
            if (filter.weekday case final day?) ...[
              const SizedBox(width: 8),
              YbChoiceChip(
                label: 'Hari ${dayNames[day]}',
                icon: Icons.close_rounded,
                selected: true,
                onTap: () => ref
                    .read(filterProvider.notifier)
                    .set(filter.copyWith(clearWeekday: true)),
              ),
            ],
            const SizedBox(width: 8),
            YbChoiceChip(
              label: 'Main malam',
              selected: nightOnly,
              onTap: () => ref
                  .read(filterProvider.notifier)
                  .set(
                    filter.copyWith(
                      dayParts: nightOnly ? const {} : const {DayPart.malam},
                    ),
                  ),
            ),
            const SizedBox(width: 8),
            YbChoiceChip(
              label: 'Akhir pekan',
              selected: filter.weekendOnly,
              onTap: () => ref
                  .read(filterProvider.notifier)
                  .set(
                    filter.copyWith(
                      weekendOnly: !filter.weekendOnly,
                      weekdaysOnly: false,
                      clearWeekday: true,
                    ),
                  ),
            ),
          ],
        ),
      ),
    ];
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(filterProvider);
    // Filter berganti: mulai lagi dari halaman pertama.
    ref.listen(filterProvider, (_, next) {
      // Saringan bisa diganti dari luar halaman, misalnya dari Beranda.
      if (next.query != _query.text) _query.text = next.query;
      setState(() => _page = 0);
    });
    final results = ref.watch(filteredPbProvider);
    final count = results.value?.length;
    final filtering = filter.activeCount > 0 || filter.query.trim().isNotEmpty;
    final nightOnly =
        filter.dayParts.length == 1 && filter.dayParts.contains(DayPart.malam);

    if (_mapView) {
      // Peta tidak lewat di balik tab bar, supaya panel bawahnya tidak tertutup.
      return SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Lembar melengkungnya petanya sendiri, lihat [YbSheetCorners].
            YbSheetHeader(
              foot: const SizedBox.shrink(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Subhalaman dari Cari PB: kembali lewat tombol di kiri atas
                  // atau dengan mengetuk tab Cari PB.
                  const YbNightBar(title: 'Peta PB'),
                  const SizedBox(height: 14),
                  ..._controls(filter, nightOnly, levels: false),
                ],
              ),
            ),
            // Lapisan sendiri, supaya kolom cari di atasnya tidak ikut digambar
            // ulang saat petanya digeser.
            Expanded(
              child: RepaintBoundary(
                child: PbMapView(
                  onClearFilters: _clearAll,
                  onShowList: () => context.pop(),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Dibaca sebelum padding bawah dibuang untuk CustomScrollView.
    final bottomInset = ybScrollBottom(context, 0);
    return YbFresh(
      // Bukan kata kuncinya: selama mengetik, isinya langsung berganti.
      on: (
        _page,
        filter.levels,
        filter.memberType,
        filter.minFee,
        filter.maxFee,
        filter.dayParts,
        filter.weekdaysOnly,
        filter.weekendOnly,
        filter.weekday,
        filter.maxKm,
        ref.watch(playerLocationProvider),
      ),
      child: YbCollapsingTitle(
        title: 'Cari PB',
        child: MediaQuery.removePadding(
          context: context,
          removeBottom: true,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: YbSheetHeader(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                'Cari PB',
                                style: YbText.hero(
                                  size: 32,
                                  color: YbColors.onNight,
                                ),
                              ),
                            ),
                          ),
                          YbNightIconButton(
                            icon: Icons.star_outline_rounded,
                            tooltip: 'PB tersimpan',
                            onPressed: () => context.push('/tersimpan'),
                          ),
                          const SizedBox(width: 8),
                          YbNightIconButton(
                            icon: Icons.map_outlined,
                            tooltip: 'Tampilkan peta',
                            onPressed: () => context.push('/cari/peta'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      ..._controls(filter, nightOnly),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                sliver: SliverList.list(
                  children: [
                    const _PendingJoins(),
                    Text(
                      key: _listTop,
                      results.hasError && count == null
                          ? 'Daftar PB'
                          : count == null
                          ? 'Memuat PB…'
                          : filtering
                          ? '$count PB cocok'
                          : '$count PB terdaftar',
                      style: YbText.display(size: 20),
                    ),
                    if (count != null && count > 0) const _NearestFrom(),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
              results.when(
                loading: () => const SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverToBoxAdapter(child: YbListSkeleton()),
                ),
                error: (_, _) => SliverPadding(
                  padding: const EdgeInsets.all(16),
                  sliver: SliverToBoxAdapter(
                    child: YbEmptyState(
                      icon: Icons.cloud_off_outlined,
                      title: 'Daftar PB gagal dimuat',
                      message: 'Periksa koneksimu, lalu coba lagi.',
                      actionLabel: 'Coba lagi',
                      onAction: () => reloadPbs(ref),
                    ),
                  ),
                ),
                data: (list) => list.isEmpty
                    ? SliverPadding(
                        padding: const EdgeInsets.all(16),
                        sliver: SliverToBoxAdapter(
                          child: YbEmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'Belum ada PB yang cocok',
                            message: 'Coba longgarkan filter atau pakai kata kunci lain, misalnya nama kecamatan.',
                            actionLabel: 'Hapus semua filter',
                            onAction: _clearAll,
                          ),
                        ),
                      )
                    : SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                        sliver: SliverList.list(
                          children: [
                            for (final (i, pb) in ybPageSlice(
                              list,
                              _page,
                              _pageSize,
                            ).indexed) ...[
                              if (i > 0) const SizedBox(height: 14),
                              YbFreshRow(child: PbPhotoCard(pb: pb)),
                            ],
                            if (list.length > _pageSize) ...[
                              const SizedBox(height: 18),
                              Center(
                                child: YbPager(
                                  page: _page,
                                  pageCount: ybPageCount(
                                    list.length,
                                    _pageSize,
                                  ),
                                  onChanged: _goToPage,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
              // Ruang supaya kartu terakhir bisa digulir ke atas tab bar.
              SliverToBoxAdapter(child: SizedBox(height: bottomInset)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tempat asal urutan daftarnya, atau ajakan mengisinya kalau belum ada.
class _NearestFrom extends ConsumerWidget {
  const _NearestFrom();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final from = ref.watch(playerLocationProvider);
    void choose() => context.push('/lokasi');
    if (from != null) {
      return YbTextLink(
        icon: Icons.place_outlined,
        lead: 'Terdekat dari',
        // Titik tanpa alamat tidak punya nama yang enak dibaca.
        label: from.area.isEmpty ? 'lokasimu' : from.name,
        onPressed: choose,
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: YbGroup(
        children: [
          YbListRow(
            icon: Icons.near_me_outlined,
            title: 'Cari yang terdekat',
            subtitle: 'Isi lokasimu untuk melihat jaraknya.',
            onTap: choose,
          ),
        ],
      ),
    );
  }
}

/// Kotak level F–S. Yang dipilih biru tua; level pemain ditandai titik.
class _LevelSquare extends StatelessWidget {
  const _LevelSquare({
    required this.level,
    required this.selected,
    required this.mine,
    required this.onTap,
  });

  final Level level;
  final bool selected;
  final bool mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return YbChipTarget(
      label: 'Level ${level.label}${mine ? ', levelmu' : ''}',
      selected: selected,
      onTap: onTap,
      child: Material(
        color: selected
            ? YbColors.accent
            : Colors.white.withValues(alpha: 0.12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(YbRadius.md),
          side: BorderSide(
            color: mine
                ? YbColors.accent
                : Colors.white.withValues(alpha: 0.16),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          // Ikut meninggi saat teks HP diperbesar.
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Text(
                    level.label,
                    style: YbText.body(
                      size: 18,
                      weight: FontWeight.w700,
                      color: selected ? YbColors.onAccent : YbColors.onNight,
                    ),
                  ),
                ),
                // Titik kecil menandai level pemain sendiri.
                if (mine)
                  Positioned(
                    bottom: 6,
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? YbColors.onAccent : YbColors.accent,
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

/// Tombol "Filter · n". Saat aktif warnanya lime bertepi, sama dengan chip
/// terpilih, supaya terlihat di kepala biru malam maupun di halaman peta.
class _FilterButton extends StatelessWidget {
  const _FilterButton({super.key, required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final active = count > 0;
    return Material(
      color: active ? YbColors.accent : YbColors.surface,
      shape: StadiumBorder(
        side: active
            ? BorderSide(color: YbDepth.popEdge, width: 1.5)
            : BorderSide(color: YbColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: ybMinTap),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 18,
                  color: active ? YbColors.onAccent : YbColors.ink,
                ),
                const SizedBox(width: 6),
                Text(
                  active ? 'Filter · $count' : 'Filter',
                  style: YbText.body(
                    size: 14,
                    weight: FontWeight.w600,
                    color: active ? YbColors.onAccent : YbColors.ink,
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

/// PB yang sudah dimintai gabung dan belum dijawab pengurus, supaya pemain
/// tahu PB mana saja yang sudah pernah ia ajukan.
class _PendingJoins extends ConsumerWidget {
  const _PendingJoins();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(joinRequestsProvider);
    final pending = ref
        .read(joinRequestsProvider.notifier)
        .mine()
        .where((r) => r.status == JoinRequestStatus.menunggu)
        .toList();
    if (pending.isEmpty) return const SizedBox.shrink();
    final pbs = ref.watch(pbListProvider).value ?? const <Pb>[];
    final rows = [
      for (final r in pending)
        if (pbs.where((pb) => pb.id == r.pbId).firstOrNull case final pb?)
          YbListRow(
            icon: Icons.groups_outlined,
            title: pb.name,
            subtitle: 'Menunggu pengurus menerima permintaanmu',
            onTap: () => context.push('/pb/${pb.id}'),
          ),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Menunggu diterima', style: YbText.display(size: 20)),
          ),
          const SizedBox(height: 10),
          YbGroup(children: rows),
        ],
      ),
    );
  }
}
