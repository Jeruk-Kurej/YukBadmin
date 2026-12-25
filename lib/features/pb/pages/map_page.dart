import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/motion.dart' show YbMotion;
import '../../../core/widgets/photo.dart';
import '../../../core/widgets/tab_back.dart' show YbFresh, YbFreshRow;
import '../../../core/widgets/yb_brand.dart' show YbSheetCorners;
import '../../../core/widgets/yb_widgets.dart';
import '../data/pb_models.dart';
import '../state/providers.dart';
import 'pb_card.dart';

/// Pusat Surabaya, dipakai kalau belum ada PB yang punya titik lokasi.
const _fallbackCenter = LatLng(-7.2900, 112.7500);

/// PB yang punya titik lokasi dan bisa ditaruh di peta.
List<Pb> pbsWithLocation(List<Pb> list) =>
    list.where((pb) => pb.latitude != null && pb.longitude != null).toList();

/// PB yang titiknya berada di dalam [bounds] (hasil "Cari di area ini").
List<Pb> pbsInBounds(List<Pb> located, LatLngBounds bounds) =>
    located.where((pb) => bounds.contains(_pointOf(pb))).toList();

LatLng _pointOf(Pb pb) => LatLng(pb.latitude!, pb.longitude!);

/// P5 Cari PB (peta). Ditampilkan di dalam tab Cari PB, di bawah kolom
/// pencarian dan chip filter yang sama dengan tampilan daftar.
class PbMapView extends ConsumerStatefulWidget {
  const PbMapView({
    super.key,
    required this.onClearFilters,
    required this.onShowList,
  });

  final VoidCallback onClearFilters;
  final VoidCallback onShowList;

  @override
  ConsumerState<PbMapView> createState() => _PbMapViewState();
}

class _PbMapViewState extends ConsumerState<PbMapView> {
  final _map = MapController();
  String? _selectedId;
  bool _tilesFailed = false;

  /// Peta sudah digeser pengguna, jadi tombol "Cari di area ini" muncul.
  bool _moved = false;

  /// Area yang dipilih lewat "Cari di area ini". Null berarti semua area.
  LatLngBounds? _area;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _fitAll(List<Pb> located) {
    if (located.isEmpty) return;
    _map.fitCamera(_fitFor(located));
  }

  CameraFit _fitFor(List<Pb> located) => located.length == 1
      ? CameraFit.coordinates(
          coordinates: [_pointOf(located.first)],
          maxZoom: 15,
        )
      : CameraFit.coordinates(
          coordinates: located.map(_pointOf).toList(),
          padding: const EdgeInsets.fromLTRB(48, 72, 48, 48),
          maxZoom: 15,
        );

  void _onTileError() {
    if (_tilesFailed || !mounted) return;
    // Galat ubin bisa datang di tengah frame, jadi tunda setState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _tilesFailed = true);
    });
  }

  void _searchThisArea() => setState(() {
    _area = _map.camera.visibleBounds;
    _moved = false;
    _selectedId = null;
  });

  void _resetArea(List<Pb> located) {
    setState(() {
      _area = null;
      _moved = false;
    });
    _fitAll(located);
  }

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(filteredPbProvider);

    // Filter berubah: lepaskan batas area dan arahkan ulang kamera.
    ref.listen(filteredPbProvider, (_, next) {
      final located = pbsWithLocation(next.value ?? const []);
      setState(() {
        _area = null;
        _moved = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fitAll(located);
      });
    });

    return results.when(
      loading: () => const Center(child: YbLoading()),
      error: (_, _) => _Message(
        child: YbEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Peta PB gagal dimuat',
          message: 'Periksa koneksimu, lalu coba lagi.',
          actionLabel: 'Coba lagi',
          onAction: () => reloadPbs(ref),
        ),
      ),
      data: (list) {
        final located = pbsWithLocation(list);
        final shown = _area == null ? located : pbsInBounds(located, _area!);
        final unlocated = list.length - located.length;
        final selected = shown.where((pb) => pb.id == _selectedId).firstOrNull;

        return Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  _buildMap(located, shown, selected),
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: YbSheetCorners(),
                  ),
                  if (located.isEmpty)
                    _Message(
                      child: YbEmptyState(
                        icon: Icons.location_off_outlined,
                        title: list.isEmpty
                            ? 'Belum ada PB yang cocok'
                            : 'Lokasi PB belum tersedia',
                        message: list.isEmpty
                            ? 'Coba longgarkan filter supaya lebih banyak PB muncul di peta.'
                            : 'PB yang cocok belum punya titik lokasi. Lihat lewat daftar dulu.',
                        actionLabel: list.isEmpty
                            ? 'Hapus semua filter'
                            : 'Lihat daftar',
                        onAction: list.isEmpty
                            ? widget.onClearFilters
                            : widget.onShowList,
                      ),
                    ),
                  if (located.isNotEmpty && (_moved || _area != null))
                    Positioned(
                      top: 12,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: _moved
                            ? _FloatingPill(
                                icon: Icons.search_rounded,
                                label: 'Cari di area ini',
                                onTap: _searchThisArea,
                              )
                            : _FloatingPill(
                                icon: Icons.close_rounded,
                                label: '${shown.length} PB di area ini',
                                tooltip: 'Tampilkan semua area',
                                onTap: () => _resetArea(located),
                              ),
                      ),
                    ),
                  if (located.length > 1)
                    Positioned(
                      right: 12,
                      bottom: 28,
                      child: IconButton(
                        tooltip: 'Tampilkan semua PB',
                        onPressed: () => _resetArea(located),
                        style: IconButton.styleFrom(
                          backgroundColor: YbColors.surface,
                          side: BorderSide(color: YbDepth.popEdge, width: 1.5),
                          fixedSize: Size.square(ybMinTap),
                        ),
                        icon: Icon(
                          Icons.zoom_out_map_rounded,
                          size: 20,
                          color: YbColors.ink,
                        ),
                      ),
                    ),
                  const Positioned(left: 8, bottom: 6, child: _Attribution()),
                ],
              ),
            ),
            _BottomPanel(
              selected: selected,
              hint: located.isEmpty
                  ? null
                  : _area != null && shown.isEmpty
                  ? 'Tidak ada PB di area ini. Geser peta atau tampilkan semua area.'
                  : unlocated > 0
                  ? 'Tekan pin untuk melihat PB. $unlocated PB lain belum punya titik lokasi, cek di daftar.'
                  : 'Tekan pin untuk melihat PB.',
              tilesFailed: _tilesFailed,
            ),
          ],
        );
      },
    );
  }

  Widget _buildMap(List<Pb> located, List<Pb> shown, Pb? selected) {
    final tilesEnabled = ref.watch(mapTilesEnabledProvider);
    final map = FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: _fallbackCenter,
        initialZoom: 12,
        initialCameraFit: located.isEmpty ? null : _fitFor(located),
        minZoom: 9,
        maxZoom: 18,
        backgroundColor: YbColors.line,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onTap: (_, _) => setState(() => _selectedId = null),
        onPositionChanged: (_, hasGesture) {
          if (hasGesture && !_moved) setState(() => _moved = true);
        },
      ),
      children: [
        if (tilesEnabled)
          TileLayer(
            urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
            userAgentPackageName: 'com.oheb.yukbadmin',
            errorTileCallback: (_, _, _) => _onTileError(),
          ),
        MarkerLayer(
          markers: [
            // PB terpilih digambar terakhir supaya berada di atas pin lain.
            for (final pb in [
              ...shown.where((p) => p.id != selected?.id),
              ?selected,
            ])
              pb.id == selected?.id
                  ? Marker(
                      key: ValueKey(pb.id),
                      point: _pointOf(pb),
                      width: 200,
                      // Nama PB di atas pin ikut meninggi bersama skala teks.
                      height: 75 + MediaQuery.textScalerOf(context).scale(17),
                      alignment: Alignment.topCenter,
                      child: _PbPin(
                        pb: pb,
                        selected: true,
                        onTap: () => setState(() => _selectedId = pb.id),
                      ),
                    )
                  : Marker(
                      key: ValueKey(pb.id),
                      point: _pointOf(pb),
                      width: ybMinTap,
                      height: ybMinTap,
                      child: _PbPin(
                        pb: pb,
                        selected: false,
                        onTap: () => setState(() => _selectedId = pb.id),
                      ),
                    ),
          ],
        ),
      ],
    );
    // Petanya sendiri bisa ditekan (menutup kartu PB), jadi diberi nama untuk
    // pembaca layar. Pin di dalamnya tetap terbaca satu per satu.
    return Semantics(container: true, label: 'Peta PB', child: map);
  }
}

/// Pin PB berbentuk lingkaran berisi logo PB (atau foto PB kalau belum ada
/// logo, atau ikon raket kalau keduanya kosong). Pin terpilih lebih besar,
/// bertepi biru, dan menampilkan nama PB di atasnya.
class _PbPin extends StatelessWidget {
  const _PbPin({required this.pb, required this.selected, required this.onTap});

  final Pb pb;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final size = selected ? 52.0 : 44.0;
    final dot = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: selected ? YbColors.primary : YbColors.night,
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? YbColors.primary : YbColors.surface,
          width: 3,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ClipOval(
        child: YbPhoto(
          path: pb.logoPath ?? pb.photoPaths.firstOrNull,
          thumb: true,
          fallback: Icon(
            Icons.sports_tennis_rounded,
            size: selected ? 24 : 18,
            color: selected ? YbColors.onPrimary : YbColors.accent,
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      selected: selected,
      label: pb.name,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: selected
            ? _Grow(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      constraints: const BoxConstraints(maxWidth: 200),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: YbColors.night,
                        borderRadius: BorderRadius.circular(YbRadius.sm),
                      ),
                      child: Text(
                        pb.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: YbText.body(
                          size: 12,
                          color: Colors.white,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    dot,
                  ],
                ),
              )
            : Center(child: dot),
      ),
    );
  }
}

/// Pin yang baru dipilih membesar dari ukuran pin biasa.
class _Grow extends StatelessWidget {
  const _Grow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0.8, end: 1),
    duration: YbMotion.of(context, YbMotion.enter),
    curve: YbMotion.curve,
    child: child,
    builder: (_, scale, child) => Transform.scale(
      scale: scale,
      alignment: Alignment.bottomCenter,
      child: child,
    ),
  );
}

/// Tombol pil yang mengambang di atas peta.
class _FloatingPill extends StatelessWidget {
  const _FloatingPill({
    required this.icon,
    required this.label,
    required this.onTap,
    this.tooltip,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final pill = Material(
      color: YbColors.surface,
      shape: StadiumBorder(
        side: BorderSide(color: YbDepth.popEdge, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: ybMinTap),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: YbColors.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: YbText.body(
                      size: 13,
                      color: YbColors.primary,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? pill : Tooltip(message: tooltip, child: pill);
  }
}

/// Panel di bawah peta: kartu PB terpilih, atau petunjuk cara memakai peta.
class _BottomPanel extends StatelessWidget {
  const _BottomPanel({
    required this.selected,
    required this.hint,
    required this.tilesFailed,
  });

  final Pb? selected;
  final String? hint;
  final bool tilesFailed;

  @override
  Widget build(BuildContext context) {
    return YbFresh(
      on: selected?.id,
      child: selected == null && hint == null && !tilesFailed
          ? const SizedBox.shrink()
          : YbFreshRow(child: _content()),
    );
  }

  Widget _content() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tilesFailed) ...[
            Row(
              children: [
                Icon(
                  Icons.wifi_off_rounded,
                  size: 16,
                  color: YbColors.primaryDark,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Gambar peta tidak termuat. Periksa koneksimu; pin PB tetap bisa ditekan.',
                    style: YbText.body(size: 12, color: YbColors.primaryDark),
                  ),
                ),
              ],
            ),
            if (selected != null || hint != null) const SizedBox(height: 10),
          ],
          if (selected != null)
            PbListCard(pb: selected!)
          else if (hint != null)
            Row(
              children: [
                Icon(Icons.touch_app_outlined, size: 18, color: YbColors.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hint!,
                    style: YbText.body(size: 13, color: YbColors.muted),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Atribusi wajib untuk ubin OpenStreetMap.
class _Attribution extends StatelessWidget {
  const _Attribution();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: YbColors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '© kontributor OpenStreetMap',
        style: YbText.body(size: 11, color: YbColors.muted),
      ),
    );
  }
}

/// Membungkus keadaan kosong atau galat supaya berada di tengah area peta.
class _Message extends StatelessWidget {
  const _Message({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: child,
      ),
    );
  }
}
