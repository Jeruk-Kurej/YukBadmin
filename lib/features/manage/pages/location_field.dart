import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../data/geocoding.dart';
import 'location_picker.dart';

final geocodingProvider = Provider<GeocodingService>(
  (ref) => NominatimGeocoding(),
);

/// Lokasi PB yang dipilih: titik, alamat, kecamatan, dan wilayah.
class PbLocation {
  const PbLocation({
    required this.latitude,
    required this.longitude,
    required this.district,
    required this.area,
    this.label = '',
  });

  final double latitude;
  final double longitude;
  final String district;
  final String area;
  final String label;

  PbLocation withPlace(GeoPlace p) => PbLocation(
    latitude: latitude,
    longitude: longitude,
    district: p.district.isEmpty ? district : p.district,
    area: p.area.isEmpty ? area : p.area,
    label: p.label,
  );

  static PbLocation of(GeoPlace p) => PbLocation(
    latitude: p.latitude,
    longitude: p.longitude,
    district: p.district,
    area: p.area,
    label: p.label,
  );
}

/// Satu kolom lokasi GOR (Daftarkan PB dan Profil PB): ketik nama tempat
/// atau alamat lalu pilih hasilnya, atau tempel link Google Maps. Kecamatan
/// dan wilayah terisi sendiri; pin bisa digeser lewat peta kecil.
class LocationField extends ConsumerStatefulWidget {
  const LocationField({
    super.key,
    required this.value,
    required this.onChanged,
    this.errorText,
  });

  final PbLocation? value;
  final ValueChanged<PbLocation?> onChanged;
  final String? errorText;

  @override
  ConsumerState<LocationField> createState() => _LocationFieldState();
}

class _LocationFieldState extends ConsumerState<LocationField> {
  final _query = TextEditingController();
  var _loading = false;
  String? _error;
  List<GeoPlace> _results = const [];

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _find() async {
    final text = _query.text.trim();
    if (text.isEmpty) {
      setState(
        () => _error =
            'Ketik nama GOR atau alamatnya, atau tempel link Google Maps.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _results = const [];
    });
    final geo = ref.read(geocodingProvider);
    try {
      if (looksLikeUrl(text)) {
        final place = await geo.fromMapsLink(text);
        if (!mounted) return;
        if (place == null) {
          setState(
            () => _error = 'Lokasi dari link ini belum ketemu. Ketik nama jalan dan kecamatannya, misalnya "Jl. Kolonel Sukardi, Bulak".',
          );
        } else {
          widget.onChanged(PbLocation.of(place));
        }
      } else {
        final found = await geo.search(text);
        if (!mounted) return;
        if (found.isEmpty) {
          setState(
            () => _error = 'Lokasi tidak ditemukan. Coba tambahkan kecamatan atau kotanya, atau tempel link Google Maps.',
          );
        } else if (found.length == 1) {
          widget.onChanged(PbLocation.of(found.single));
        } else {
          setState(() => _results = found);
        }
      }
    } on Object {
      if (mounted) {
        setState(
          () => _error = 'Pencarian lokasi butuh internet. Periksa koneksi lalu coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _moved(double lat, double lng) async {
    final current = widget.value;
    if (current == null) return;
    final moved = PbLocation(
      latitude: lat,
      longitude: lng,
      district: current.district,
      area: current.area,
      label: current.label,
    );
    widget.onChanged(moved);
    try {
      final place = await ref.read(geocodingProvider).reverse(lat, lng);
      if (place != null && mounted) widget.onChanged(moved.withPlace(place));
    } on Object {
      // Titik tetap tersimpan; alamat lama dipakai.
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = widget.value;
    final error = _error ?? widget.errorText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _query,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _find(),
          decoration: InputDecoration(
            hintText: 'Nama GOR, alamat, atau link Google Maps',
            prefixIcon: Icon(Icons.place_outlined, color: YbColors.ink),
            suffixIcon: _loading
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : IconButton(
                    tooltip: 'Cari lokasi',
                    onPressed: _find,
                    icon: Icon(Icons.search_rounded, color: YbColors.primary),
                  ),
            errorText: error,
            errorMaxLines: 3,
          ),
        ),
        if (_results.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Pilih lokasi yang benar', style: YbText.label()),
          const SizedBox(height: 6),
          YbGroup(
            children: [
              for (final p in _results)
                YbListRow(
                  icon: Icons.place_outlined,
                  title: p.label.split(',').first,
                  subtitle: [
                    p.district,
                    p.area,
                  ].where((s) => s.isNotEmpty).join(' · '),
                  onTap: () {
                    setState(() => _results = const []);
                    widget.onChanged(PbLocation.of(p));
                  },
                ),
            ],
          ),
        ],
        if (value != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: YbColors.surface,
              borderRadius: BorderRadius.circular(YbRadius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (value.label.isNotEmpty) ...[
                  Text(
                    value.label,
                    style: YbText.body(size: 13, color: YbColors.muted),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (value.latitude != 0 || value.longitude != 0) ...[
            const SizedBox(height: 10),
            LocationPicker(
              key: ValueKey('${value.latitude},${value.longitude}'),
              latitude: value.latitude,
              longitude: value.longitude,
              onChanged: (p) {
                if (p == null) {
                  widget.onChanged(null);
                } else {
                  _moved(p.latitude, p.longitude);
                }
              },
            ),
          ],
        ],
      ],
    );
  }
}
