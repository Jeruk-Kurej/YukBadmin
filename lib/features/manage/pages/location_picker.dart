import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../../app/theme.dart';
import '../../pb/state/providers.dart' show mapTilesEnabledProvider;

/// Titik pusat Surabaya, dipakai kalau PB belum punya lokasi.
const _surabaya = LatLng(-7.2900, 112.7500);

/// Peta kecil untuk menandai lokasi GOR (Daftarkan PB dan Profil PB).
/// Tekan peta untuk menaruh pin; PB yang punya titik muncul di peta Cari PB.
class LocationPicker extends ConsumerStatefulWidget {
  const LocationPicker({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.onChanged,
  });

  final double? latitude;
  final double? longitude;

  /// Dipanggil dengan titik baru, atau null saat titik dihapus.
  final void Function(LatLng? point) onChanged;

  @override
  ConsumerState<LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends ConsumerState<LocationPicker> {
  LatLng? get _point => widget.latitude == null || widget.longitude == null
      ? null
      : LatLng(widget.latitude!, widget.longitude!);

  @override
  Widget build(BuildContext context) {
    final point = _point;
    final tiles = ref.watch(mapTilesEnabledProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(YbRadius.md),
          child: SizedBox(
            height: 180,
            child: Semantics(
              label: point == null
                  ? 'Peta lokasi GOR. Tekan untuk menandai.'
                  : 'Peta lokasi GOR. Titik sudah ditandai.',
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: point ?? _surabaya,
                  initialZoom: point == null ? 11 : 15,
                  minZoom: 9,
                  maxZoom: 18,
                  backgroundColor: YbColors.line,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                  onTap: (_, p) => widget.onChanged(p),
                ),
                children: [
                  if (tiles)
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.oheb.yukbadmin',
                    ),
                  if (point != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: point,
                          width: 44,
                          height: 44,
                          alignment: Alignment.topCenter,
                          child: Icon(
                            Icons.location_on_rounded,
                            size: 44,
                            color: YbColors.primary,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                point == null
                    ? 'Tekan peta di lokasi GOR supaya PB-mu muncul di peta Cari PB.'
                    : 'Titik sudah ditandai. Tekan tempat lain untuk memindahkan.',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
            ),
            if (point != null)
              TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: () => widget.onChanged(null),
                child: const Text('Hapus titik'),
              ),
          ],
        ),
      ],
    );
  }
}
