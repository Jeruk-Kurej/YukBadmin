import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/yb_widgets.dart';
import '../../location/data/location_search.dart';
import '../../location/data/place_name.dart';
import '../../location/data/venue_search.dart';
import '../../location/state/location_providers.dart';
import '../../pb/data/pb_models.dart' show Pb;
import '../../pb/state/providers.dart' show pbListProvider;
import '../data/geocoding.dart';
import 'location_picker.dart';
import 'manage_widgets.dart' show webUri;

final geocodingProvider = Provider<GeocodingService>((ref) => OsmGeocoding());

/// Lokasi PB yang dipilih: titik, alamat, kecamatan, dan kotanya.
class PbLocation {
  const PbLocation({
    required this.latitude,
    required this.longitude,
    required this.district,
    required this.area,
    this.label = '',
    this.link,
    this.name = '',
  });

  /// Nama tempat dari hasil pencarian; kosong kalau tidak bernama.
  final String name;

  final double latitude;
  final double longitude;
  final String district;
  final String area;
  final String label;

  /// Link Google Maps yang ditempel, kalau lokasi berasal dari link.
  final String? link;

  /// Ada titik di peta (0,0 berarti hanya alamat, misalnya data lama).
  bool get hasPoint => latitude != 0 || longitude != 0;

  /// Link Google Maps untuk lokasi ini: link yang ditempel, atau link dari
  /// titiknya.
  String? get mapsLink =>
      link ??
      (hasPoint
          ? Uri.https('www.google.com', '/maps/search/', {
              'api': '1',
              'query': '$latitude,$longitude',
            }).toString()
          : null);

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
    name: p.venueName,
  );
}

/// Satu kolom lokasi (toko, tempat lomba, dan di dalam [VenueField] untuk
/// PB): ketik nama tempat atau alamat lalu pilih hasilnya, atau tempel link
/// Google Maps. Kecamatan dan kotanya terisi sendiri; pin bisa digeser lewat
/// peta kecil.
class LocationField extends ConsumerStatefulWidget {
  const LocationField({
    super.key,
    required this.value,
    required this.onChanged,
    this.errorText,
    this.hint = 'Nama, alamat, link Maps',
    this.markerPath,
    this.pinOnly = false,
  });

  /// Hanya peta kecil dengan pin yang bisa digeser, tanpa kolom pencarian
  /// dan alamat.
  final bool pinOnly;

  /// Logo PB atau toko yang menjadi penanda di peta kecil.
  final String? markerPath;

  final PbLocation? value;
  final ValueChanged<PbLocation?> onChanged;
  final String? errorText;
  final String hint;

  @override
  ConsumerState<LocationField> createState() => _LocationFieldState();
}

class _LocationFieldState extends ConsumerState<LocationField> {
  final _query = TextEditingController();
  var _loading = false;
  String? _error;
  List<GeoPlace> _results = const [];

  /// Tempat main PB lain yang namanya cocok. Banyak GOR belum tercatat di
  /// peta.
  List<ClubPlace> _clubs = const [];

  /// [_results] baru saran, jadi alamatnya masih dibaca dari titiknya.
  var _rough = false;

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
      _clubs = const [];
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
          final found = PbLocation.of(place);
          widget.onChanged(
            PbLocation(
              latitude: found.latitude,
              longitude: found.longitude,
              district: found.district,
              area: found.area,
              label: found.label,
              name: found.name,
              link: webUri(text)?.toString(),
            ),
          );
        }
      } else {
        var found = await geo.search(text);
        // Layanan alamat hanya mengenal nama yang lengkap.
        final rough = found.isEmpty;
        if (rough) found = await geo.findVenue(text, near: _near);
        if (!mounted) return;
        final clubs = clubPlaces(
          ref.read(pbListProvider).value ?? const <Pb>[],
          text,
        );
        if (found.isEmpty && clubs.isEmpty) {
          setState(
            () => _error = 'Lokasi tidak ditemukan. Coba tambahkan kecamatan atau kotanya, atau tempel link Google Maps.',
          );
        } else if (found.length == 1 && !rough) {
          widget.onChanged(PbLocation.of(found.single));
        } else {
          setState(() {
            _clubs = clubs;
            _results = [
              for (final p in found)
                if (!clubs.any((c) => samePlace(c.location, p))) p,
            ];
            _rough = rough;
          });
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

  /// Yang di sekitar pengurusnya didahulukan. Cukup tahu kira-kira daerahnya.
  (double, double)? get _near {
    final from = ref.read(playerLocationProvider);
    if (from == null) return null;
    double coarse(double degrees) => double.parse(degrees.toStringAsFixed(1));
    return (coarse(from.latitude), coarse(from.longitude));
  }

  void _chooseClub(ClubPlace club) {
    setState(() {
      _results = const [];
      _clubs = const [];
    });
    final place = club.location;
    widget.onChanged(
      PbLocation(
        latitude: place.latitude,
        longitude: place.longitude,
        district: club.pb.district,
        area: club.pb.area,
        label: '${club.pb.venue}, ${place.area}',
        name: club.pb.venue,
      ),
    );
  }

  Future<void> _choose(GeoPlace place) async {
    if (_loading) return;
    var chosen = place;
    if (_rough) {
      setState(() => _loading = true);
      chosen = await ref.read(geocodingProvider).exact(place);
      if (!mounted) return;
    }
    setState(() {
      _loading = false;
      _results = const [];
      _clubs = const [];
    });
    widget.onChanged(PbLocation.of(chosen));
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
    // Daftar PB sudah siap saat tombol cari ditekan.
    if (!widget.pinOnly) ref.listen(pbListProvider, (_, _) {});
    final value = widget.value;
    final error = _error ?? widget.errorText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.pinOnly)
          TextField(
            controller: _query,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _find(),
            decoration: InputDecoration(
              hintText: widget.hint,
              prefixIcon: Icon(Icons.place_outlined, color: YbColors.ink),
              suffixIcon: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: YbLoading(radius: 10),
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
        if (_results.isNotEmpty || _clubs.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Pilih lokasi yang benar', style: YbText.label()),
          const SizedBox(height: 6),
          YbGroup(
            look: YbCardLook.soft,
            children: [
              for (final c in _clubs)
                YbListRow(
                  icon: Icons.sports_tennis_rounded,
                  title: c.location.name,
                  subtitle: c.detail,
                  onTap: () => _chooseClub(c),
                ),
              for (final p in _results)
                YbListRow(
                  icon: Icons.place_outlined,
                  title: placeName(p),
                  subtitle: p.detail.isNotEmpty
                      ? p.detail
                      : placeLabel(p.district, p.area),
                  onTap: () => _choose(p),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Belum ada yang cocok? Tempel link tempatnya dari Google Maps.',
            style: YbText.label(),
          ),
        ],
        if (value != null) ...[
          if (!widget.pinOnly) const SizedBox(height: 10),
          if (!widget.pinOnly)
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
          if (value.hasPoint) ...[
            const SizedBox(height: 10),
            LocationPicker(
              key: ValueKey('${value.latitude},${value.longitude}'),
              latitude: value.latitude,
              longitude: value.longitude,
              markerPath: widget.markerPath,
              clearable: !widget.pinOnly,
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
