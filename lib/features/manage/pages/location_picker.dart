import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../../app/theme.dart';
import '../../../core/widgets/delete_button.dart';
import '../../../core/widgets/photo.dart';
import '../../location/pages/map_parts.dart' show OsmTiles;

/// Peta kecil dengan pin lokasi GOR atau toko. Tekan peta untuk memindahkan
/// pinnya.
class LocationPicker extends ConsumerStatefulWidget {
  const LocationPicker({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.onChanged,
    this.markerPath,
    this.clearable = true,
  });

  /// Menampilkan "Hapus titik". Tidak perlu kalau ada tombol ganti lokasi.
  final bool clearable;

  /// Logo PB atau toko yang dipakai sebagai penanda. Kosong: pin biasa.
  final String? markerPath;

  final double latitude;
  final double longitude;

  /// Dipanggil dengan titik baru, atau null saat titik dihapus.
  final void Function(LatLng? point) onChanged;

  @override
  ConsumerState<LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends ConsumerState<LocationPicker> {
  @override
  Widget build(BuildContext context) {
    final point = LatLng(widget.latitude, widget.longitude);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(YbRadius.md),
          child: SizedBox(
            height: 180,
            child: Semantics(
              label: 'Peta lokasi GOR. Titik sudah ditandai.',
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: point,
                  initialZoom: 15,
                  minZoom: 9,
                  maxZoom: 18,
                  backgroundColor: YbColors.line,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                  onTap: (_, p) => widget.onChanged(p),
                ),
                children: [
                  const OsmTiles(),
                  MarkerLayer(
                    markers: [
                      if (widget.markerPath == null ||
                          widget.markerPath!.isEmpty)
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
                        )
                      else
                        Marker(
                          point: point,
                          width: 52,
                          height: 52,
                          child: _ProfileMarker(path: widget.markerPath!),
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
                'Titik sudah ditandai. Tekan tempat lain untuk memindahkan.',
                style: YbText.body(size: 13, color: YbColors.muted),
              ),
            ),
            if (widget.clearable)
              YbDeleteButton(
                tooltip: 'Hapus titik',
                onPressed: () => widget.onChanged(null),
              ),
          ],
        ),
      ],
    );
  }
}

/// Penanda berupa lingkaran berisi logo PB atau toko, bergaya sama dengan pin
/// di peta Cari PB.
class _ProfileMarker extends StatelessWidget {
  const _ProfileMarker({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('penanda-profil'),
      decoration: BoxDecoration(
        color: YbColors.night,
        shape: BoxShape.circle,
        border: Border.all(color: YbColors.surface, width: 3),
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
          path: path,
          fallback: Icon(
            Icons.location_on_rounded,
            size: 24,
            color: YbColors.accent,
          ),
        ),
      ),
    );
  }
}
