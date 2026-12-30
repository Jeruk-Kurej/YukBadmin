import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../../app/theme.dart';
import '../../../core/widgets/motion.dart' show YbMotion;
import '../../../core/widgets/yb_brand.dart'
    show YbNightBar, YbSheetCorners, YbSheetHeader;
import '../../../core/widgets/yb_widgets.dart';
import '../../manage/pages/location_field.dart' show geocodingProvider;
import '../data/device_location.dart';
import '../data/location_search.dart';
import '../data/player_location.dart';
import '../state/location_providers.dart';
import 'map_parts.dart';

/// Memilih lokasi dengan menggeser peta di bawah pin. Ditutup dengan
/// [PlayerLocation] di ujung pin itu.
class LocationMapPage extends ConsumerStatefulWidget {
  const LocationMapPage({super.key});

  @override
  ConsumerState<LocationMapPage> createState() => _LocationMapPageState();
}

class _LocationMapPageState extends ConsumerState<LocationMapPage> {
  /// Lebih jauh dari ini, sedikit saja geseran sudah pindah kecamatan.
  static const _minZoom = 11.0;

  final _map = MapController();
  late final PlayerLocation? _start = ref.read(playerLocationProvider);
  late bool _near = _start != null;

  /// Lokasi di ujung pin. Null: petanya baru digeser, atau alamatnya masih
  /// dicari lewat [_lookup].
  late PlayerLocation? _found = _start;
  Future<PlayerLocation>? _lookup;
  Timer? _still;
  bool _moving = false;
  bool _locating = false;
  bool _using = false;

  @override
  void dispose() {
    _still?.cancel();
    _map.dispose();
    super.dispose();
  }

  void _moved(MapCamera camera, bool _) {
    _still?.cancel();
    _still = Timer(const Duration(milliseconds: 500), _settled);
    _lookup = null;
    final near = camera.zoom >= _minZoom;
    if (_moving && near == _near) return;
    setState(() {
      _moving = true;
      _near = near;
      _found = null;
    });
  }

  Future<void> _settled() async {
    setState(() => _moving = false);
    if (!_near) return;
    final lookup = _look();
    final found = await lookup;
    if (mounted && identical(lookup, _lookup)) setState(() => _found = found);
  }

  /// Alamat di ujung pin, dicari sekali untuk tiap titik.
  Future<PlayerLocation> _look() => _lookup ??= () async {
    final LatLng(:latitude, :longitude) = _map.camera.center;
    return pointLocation(
      latitude,
      longitude,
      await addressNear(ref.read(geocodingProvider), latitude, longitude),
      unnamed: 'Titik di peta',
    );
  }();

  Future<void> _use() async {
    _still?.cancel();
    setState(() => _using = true);
    final found = _found ?? await _look();
    if (mounted) context.pop(found);
  }

  Future<void> _goToDevice() async {
    setState(() => _locating = true);
    try {
      final device = ref.read(deviceLocationProvider);
      final (latitude, longitude) = await device.now();
      if (mounted) _map.move(LatLng(latitude, longitude), 16);
    } on LocationException catch (e) {
      if (mounted) _tell(e.problem);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _tell(LocationProblem problem) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(problem.message),
        persist: false,
        action: problem.action == null
            ? null
            : SnackBarAction(
                label: problem.action!,
                onPressed: () =>
                    ref.read(deviceLocationProvider).openSettings(problem),
              ),
      ),
    );

  String get _status {
    if (!_near) return 'Perbesar petanya sampai jalannya terlihat.';
    final found = _found;
    if (found == null) return 'Mencari alamatnya…';
    return found.area.isEmpty
        ? 'Alamatnya belum ketemu, tapi titiknya tetap bisa dipakai.'
        : found.area;
  }

  @override
  Widget build(BuildContext context) {
    final known = _near && (_found?.area.isNotEmpty ?? false);
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const YbSheetHeader(
              foot: SizedBox.shrink(),
              child: YbNightBar(title: 'Pilih di peta'),
            ),
            Expanded(
              child: RepaintBoundary(
                child: Stack(
                  children: [
                    // Titiknya tidak berubah lagi setelah tombolnya ditekan.
                    Positioned.fill(
                      child: IgnorePointer(
                        ignoring: _using,
                        child: _buildMap(),
                      ),
                    ),
                    const Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: YbSheetCorners(),
                    ),
                    Positioned.fill(child: _Pin(lifted: _moving)),
                    Positioned(
                      right: 12,
                      bottom: 28,
                      child: MapButton(
                        icon: Icons.my_location_rounded,
                        tooltip: 'Ke lokasiku',
                        busy: _locating,
                        onPressed: _goToDevice,
                      ),
                    ),
                    const Positioned(left: 8, bottom: 6, child: OsmCredit()),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _status,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: known
                          ? YbText.body(size: 16, weight: FontWeight.w600)
                          : YbText.body(size: 14, color: YbColors.muted),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _near && !_using ? _use : null,
                    child: _using
                        ? const YbLoading(radius: 10)
                        : const Text('Pakai lokasi ini'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMap() => Semantics(
    container: true,
    label: 'Peta. Geser untuk memilih titiknya.',
    child: FlutterMap(
      mapController: _map,
      options: MapOptions(
        // Tanpa lokasi: seluruh Indonesia.
        initialCenter: _start?.point ?? indonesiaBounds.center,
        initialZoom: _start == null ? 3.3 : 15,
        minZoom: minMapZoom,
        maxZoom: 18,
        backgroundColor: YbColors.line,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onPositionChanged: _moved,
      ),
      children: const [OsmTiles()],
    ),
  );
}

/// Pin yang ujungnya tepat di tengah peta, terangkat selama petanya digeser.
class _Pin extends StatelessWidget {
  const _Pin({required this.lifted});

  final bool lifted;

  static const _size = 48.0;

  /// Ujung pin di ikonnya sedikit di atas tepi bawah kotaknya.
  static const _tip = _size * (22 / 24 - 0.5);

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: YbPalette.light.ink.withValues(alpha: 0.35),
              shape: BoxShape.circle,
            ),
          ),
          AnimatedContainer(
            duration: YbMotion.of(context, YbMotion.enter),
            curve: YbMotion.curve,
            transform: Matrix4.translationValues(
              0,
              -_tip - (lifted ? 10 : 0),
              0,
            ),
            child: Icon(
              Icons.location_on_rounded,
              size: _size,
              color: YbPalette.light.primary,
              shadows: const [
                Shadow(
                  color: Color(0x33000000),
                  blurRadius: 6,
                  offset: Offset(0, 2),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
