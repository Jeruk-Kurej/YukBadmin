import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../app/tours.dart';
import '../../../core/widgets/level_bar.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/night_search.dart';
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/tab_back.dart' show YbFresh, YbFreshRow;
import '../../../core/widgets/yb_brand.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../location/data/player_location.dart';
import '../../location/state/location_providers.dart';
import '../data/pb_models.dart';
import '../data/join_request.dart';
import '../state/join_request_providers.dart';
import '../state/providers.dart';
import 'filter_sheet.dart';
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
  late final TextEditingController _query;
  bool get _mapView => widget.mapView;

  /// PB per halaman di daftar. Kartu PB tinggi, jadi lima sudah satu layar
  /// penuh lebih.
  static const _pageSize = 5;
  int _page = 0;
  final _listTop = GlobalKey();

  @override
  void initState() {
    super.initState();
    // Di sini, bukan saat pertama dipakai: kalau PB gagal dimuat, kolomnya
    // tidak pernah tampil dan baru dibuat saat halamannya ditutup.
    _query = TextEditingController(text: ref.read(filterProvider).query);
  }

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

  /// Kolom pencarian dan tombol filternya, dipakai di daftar dan peta.
  Widget _searchRow(PbFilter filter, {required bool onNight}) => Row(
    children: [
      Expanded(
        child: YbNightSearch(
          controller: _query,
          hint: 'Nama PB, GOR, atau kota',
          onNight: onNight,
          onChanged: ref.read(filterProvider.notifier).setQuery,
        ),
      ),
      const SizedBox(width: 10),
      _FilterButton(
        key: _mapView ? null : TourKeys.searchFilter,
        // Level sudah terlihat di batangnya.
        count:
            filter.activeCount -
            (!_mapView && filter.levels.isNotEmpty ? 1 : 0),
        onNight: onNight,
        onTap: () => showFilterSheet(context),
      ),
    ],
  );

  /// Batang level yang sekaligus menyaring daftarnya.
  List<Widget> _levels(PbFilter filter) => [
    Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 12,
      children: [
        Text('Levelmu', style: YbText.body(size: 13, weight: FontWeight.w600)),
        Text(
          'Pemula ke atlet',
          style: YbText.body(size: 13, color: YbColors.muted),
        ),
      ],
    ),
    YbLevelBar(
      selected: filter.levels,
      onTap: (level) {
        final next = {...filter.levels};
        if (!next.remove(level)) next.add(level);
        ref.read(filterProvider.notifier).set(filter.copyWith(levels: next));
      },
    ),
    if (filter.weekday case final day?) ...[
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerLeft,
        child: YbChoiceChip(
          label: 'Hari ${dayNames[day]}',
          icon: Icons.close_rounded,
          selected: true,
          onTap: () => ref
              .read(filterProvider.notifier)
              .set(filter.copyWith(clearWeekday: true)),
        ),
      ),
    ],
  ];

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
    final from = ref.watch(playerLocationProvider);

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
                  const SizedBox(height: 10),
                  _searchRow(filter, onNight: true),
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

    if (results.hasError && count == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const YbSheetHeader(
            foot: SizedBox.shrink(),
            child: YbNightBar(title: 'Cari PB', back: false),
          ),
          Expanded(child: YbOffline(onRetry: () => reloadPbs(ref))),
        ],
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
        from,
      ),
      child: YbCollapsingTitle(
        title: 'Cari PB',
        child: MediaQuery.removePadding(
          context: context,
          removeBottom: true,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  MediaQuery.paddingOf(context).top + 6,
                  20,
                  0,
                ),
                sliver: SliverList.list(
                  children: [
                    YbPageTitle(
                      'Cari PB',
                      actions: [
                        for (final (icon, label, path) in const [
                          (
                            Icons.star_outline_rounded,
                            'PB tersimpan',
                            '/tersimpan',
                          ),
                          (Icons.map_outlined, 'Tampilkan peta', '/cari/peta'),
                        ])
                          IconButton(
                            tooltip: label,
                            onPressed: () => context.push(path),
                            icon: Icon(icon, size: 25, color: YbColors.primary),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _searchRow(filter, onNight: false),
                    const SizedBox(height: 16),
                    ..._levels(filter),
                    const SizedBox(height: 10),
                    const _PendingJoins(),
                    Wrap(
                      key: _listTop,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            count == null
                                ? 'Memuat PB…'
                                : filtering
                                ? '$count PB cocok'
                                : from != null
                                ? '$count PB terdekat'
                                : '$count PB terdaftar',
                            style: YbText.display(size: 18),
                          ),
                        ),
                        if (from != null) _PlaceLink(from),
                      ],
                    ),
                    if (from == null && count != null && count > 0)
                      const _AskLocation(),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
              results.when(
                loading: () => const SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverToBoxAdapter(child: YbListSkeleton()),
                ),
                // Galatnya sudah ditangani di atas sebagai satu halaman penuh.
                error: (_, _) => const SliverToBoxAdapter(),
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
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                        sliver: SliverList.list(
                          children: [
                            for (final (i, pb) in ybPageSlice(
                              list,
                              _page,
                              _pageSize,
                            ).indexed) ...[
                              if (i == 1) const SizedBox(height: 6),
                              if (i > 1)
                                Divider(height: 1, color: YbColors.line),
                              YbFreshRow(
                                child: i == 0
                                    ? PbPhotoCard(pb: pb)
                                    : PbRowCard(pb: pb),
                              ),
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

/// Tempat asal urutan daftarnya. Ditekan untuk menggantinya.
class _PlaceLink extends StatelessWidget {
  const _PlaceLink(this.from);

  final PlayerLocation from;

  @override
  Widget build(BuildContext context) {
    // Titik tanpa alamat tidak punya nama yang enak dibaca.
    final name = from.area.isEmpty ? 'Lokasimu' : from.name;
    return Semantics(
      button: true,
      label: 'Terdekat dari $name. Ganti lokasi',
      excludeSemantics: true,
      onTap: () => context.push('/lokasi'),
      child: TextButton(
        onPressed: () => context.push('/lokasi'),
        style: TextButton.styleFrom(
          foregroundColor: YbColors.primary,
          padding: const EdgeInsets.symmetric(vertical: 4),
          minimumSize: Size(ybMinTap, ybMinTap),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.place_outlined, size: 17),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: YbText.body(
                  size: 13,
                  weight: FontWeight.w600,
                  color: YbColors.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ajakan mengisi lokasi, supaya daftarnya urut dari yang terdekat.
class _AskLocation extends StatelessWidget {
  const _AskLocation();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 8),
    child: YbGroup(
      children: [
        YbListRow(
          icon: Icons.near_me_outlined,
          title: 'Cari yang terdekat',
          subtitle: 'Isi lokasimu untuk melihat jaraknya.',
          onTap: () => context.push('/lokasi'),
        ),
      ],
    ),
  );
}

/// Tombol filter di samping kolom cari. Angkanya banyaknya saringan yang
/// sedang dipakai.
class _FilterButton extends StatelessWidget {
  const _FilterButton({
    super.key,
    required this.count,
    required this.onNight,
    required this.onTap,
  });

  final int count;
  final bool onNight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      IconButton(
        tooltip: count > 0 ? 'Filter, $count dipakai' : 'Filter',
        onPressed: onTap,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(48),
          backgroundColor: onNight || YbColors.isDark
              ? YbBrand.nightRaised
              : YbColors.ink,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(YbRadius.md),
          ),
        ),
        icon: const Icon(Icons.tune_rounded, size: 21, color: Colors.white),
      ),
      if (count > 0)
        Positioned(
          right: -4,
          top: -4,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: YbColors.accent,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$count',
                  textScaler: TextScaler.noScaling,
                  style: YbText.score(size: 13, color: YbColors.onAccent),
                ),
              ),
            ),
          ),
        ),
    ],
  );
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
