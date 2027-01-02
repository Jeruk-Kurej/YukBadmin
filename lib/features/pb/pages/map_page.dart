import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../../app/platform.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/motion.dart' show YbMotion;
import '../../../core/widgets/offline.dart';
import '../../../core/widgets/tab_back.dart' show YbFresh, YbFreshRow;
import '../../../core/widgets/yb_widgets.dart';
import '../../location/data/player_location.dart';
import '../../location/pages/map_parts.dart';
import '../../location/state/location_providers.dart';
import '../data/pb_models.dart';
import '../state/providers.dart';
import 'pb_card.dart';

/// PB sejauh ini (km) dari pemain ikut terlihat saat petanya dibuka.
const _nearKm = 25;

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
    _map.fitCamera(_fitFor([for (final pb in located) _pointOf(pb)]));
  }

  /// Yang terlihat saat petanya dibuka: pemain dan PB di sekitarnya, atau PB
  /// terdekat kalau di sekitarnya belum ada. [located] urut dari yang
  /// terdekat. Lokasi pemain belum diisi: semua PB.
  CameraFit _startFit(List<Pb> located, PlayerLocation? from) {
    if (located.isEmpty) {
      return from == null
          ? CameraFit.bounds(bounds: indonesiaBounds)
          : _fitFor([from.point]);
    }
    if (from == null) return _fitFor([for (final pb in located) _pointOf(pb)]);
    final near = located.where((pb) => from.kmToPb(pb)! <= _nearKm);
    return _fitFor([
      from.point,
      for (final pb in near.isEmpty ? located.take(1) : near) _pointOf(pb),
    ]);
  }

  CameraFit _fitFor(List<LatLng> points) => points.length == 1
      ? CameraFit.coordinates(coordinates: points, maxZoom: 15)
      : CameraFit.coordinates(
          coordinates: points,
          // Di bawah ada kartu yang menutupi petanya.
          padding: const EdgeInsets.fromLTRB(48, 72, 48, 120),
          maxZoom: 15,
        );

  void _onTileError() {
    if (_tilesFailed || !mounted) return;
    // Galat ubin bisa datang di tengah frame, jadi tunda setState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _tilesFailed = true);
    });
  }

  /// Kartu PB menutupi bagian bawah peta. Pin yang dipilih di sana digeser ke
  /// atas supaya tetap terlihat.
  void _select(Pb pb) {
    setState(() => _selectedId = pb.id);
    final camera = _map.camera;
    final height = camera.nonRotatedSize.height;
    final y = camera.latLngToScreenOffset(_pointOf(pb)).dy;
    final hidden = y - (height - 210);
    if (hidden <= 0) return;
    _map.move(
      camera.screenOffsetToLatLng(
        Offset(camera.nonRotatedSize.width / 2, height / 2 + hidden),
      ),
      camera.zoom,
    );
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
        if (!mounted || located.isEmpty) return;
        _map.fitCamera(_startFit(located, ref.read(playerLocationProvider)));
      });
    });

    return results.when(
      loading: () => const Center(child: YbLoading()),
      error: (_, _) => YbOffline(onRetry: () => reloadPbs(ref)),
      data: (list) {
        final located = pbsWithLocation(list);
        final shown = _area == null ? located : pbsInBounds(located, _area!);
        final unlocated = list.length - located.length;
        final selected = shown.where((pb) => pb.id == _selectedId).firstOrNull;

        return Stack(
          fit: StackFit.expand,
          children: [
            _buildMap(located, shown, selected),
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
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Expanded(
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: OsmCredit(),
                        ),
                      ),
                      if (located.length > 1)
                        MapButton(
                          icon: Icons.zoom_out_map_rounded,
                          tooltip: 'Tampilkan semua PB',
                          onPressed: () => _resetArea(located),
                        ),
                    ],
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
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMap(List<Pb> located, List<Pb> shown, Pb? selected) {
    final from = ref.watch(playerLocationProvider);
    final map = FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCameraFit: _startFit(located, from),
        minZoom: minMapZoom,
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
        OsmTiles(onError: _onTileError),
        MarkerLayer(
          markers: [
            if (from != null)
              Marker(
                point: from.point,
                width: HerePin.size,
                height: HerePin.size,
                child: const HerePin(),
              ),
            // PB terpilih digambar terakhir supaya berada di atas pin lain.
            for (final pb in [
              ...shown.where((p) => p.id != selected?.id),
              ?selected,
            ])
              Marker(
                key: ValueKey(pb.id),
                point: _pointOf(pb),
                width: _PbPin.width,
                height: _PbPin.height,
                // Ujung balonnya tepat di titik PB.
                alignment: Alignment.topCenter,
                child: _PbPin(
                  pb: pb,
                  selected: pb.id == selected?.id,
                  onTap: () => _select(pb),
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

/// Pin PB berbentuk balon berisi rentang levelnya. Yang dipilih limau.
class _PbPin extends StatelessWidget {
  const _PbPin({required this.pb, required this.selected, required this.onTap});

  static const width = 68.0;
  static const height = 50.0;

  final Pb pb;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Petanya selalu terang, jadi warnanya sama di mode gelap.
    final fill = selected ? YbPalette.light.accent : YbPalette.light.ink;
    final balloon = CustomPaint(
      painter: _BalloonPainter(fill),
      child: SizedBox(
        width: width,
        height: height,
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: _BalloonPainter.body,
            child: Center(
              child: Text(
                pb.levelRange,
                textScaler: TextScaler.noScaling,
                style: YbText.score(
                  size: 21,
                  color: selected ? YbPalette.light.ink : Colors.white,
                ),
              ),
            ),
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
        child: selected ? _Grow(child: balloon) : balloon,
      ),
    );
  }
}

class _BalloonPainter extends CustomPainter {
  const _BalloonPainter(this.color);

  /// Tinggi kotaknya, di atas ujung yang runcing.
  static const body = 37.0;

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    canvas.drawPath(
      Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(1, 0, size.width - 2, body),
            const Radius.circular(YbRadius.sm),
          ),
        )
        ..addPolygon([
          Offset(x - 9, body - 1),
          Offset(x, size.height),
          Offset(x + 9, body - 1),
        ], true),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_BalloonPainter old) => old.color != color;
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

/// Kartu yang mengambang di bawah peta: PB terpilih, atau petunjuk cara
/// memakai petanya.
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
  Widget build(BuildContext context) => YbFresh(
    on: selected?.id,
    child: selected == null && hint == null && !tilesFailed
        ? const SizedBox.shrink()
        : YbFreshRow(
            child: Padding(
              padding: const EdgeInsets.only(top: 10),
              child: YbCard(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (tilesFailed)
                      const _Note(
                        Icons.wifi_off_rounded,
                        'Gambar peta tidak termuat. Periksa koneksimu; pin PB tetap bisa ditekan.',
                      ),
                    if (selected case final pb?)
                      PbRowCard(pb: pb, ring: YbColors.surface)
                    else if (hint case final hint?)
                      _Note(Icons.touch_app_outlined, hint),
                  ],
                ),
              ),
            ),
          ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        Icon(icon, size: 18, color: YbColors.muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: YbText.body(size: 13, color: YbColors.muted),
          ),
        ),
      ],
    ),
  );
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
