import '../../manage/data/geocoding.dart';
import '../../pb/data/pb_models.dart';
import 'place_name.dart';
import 'player_location.dart';

/// Lokasi pemain dari tempat yang dipilih di hasil pencarian. Kalau yang
/// dipilih kotanya sendiri, kecamatan di tengah kotanya tidak ikut ditulis.
PlayerLocation locationOf(GeoPlace place) {
  final name = placeName(place);
  return PlayerLocation(
    latitude: place.latitude,
    longitude: place.longitude,
    name: name,
    area: sameName(name, place.area)
        ? place.area
        : placeLabel(place.district, place.area),
  );
}

/// Nama di baris hasil pencarian. Yang tidak bernama, misalnya dari link
/// Google Maps, memakai bagian depan alamatnya.
String placeName(GeoPlace place) =>
    [place.name?.trim() ?? '', place.label.split(',').first.trim()].firstWhere(
      (s) => s.isNotEmpty,
      orElse: () => placeLabel(place.district, place.area),
    );

/// Titik dari GPS atau pin di peta. Namanya kecamatan dan kotanya, atau
/// [unnamed] kalau alamatnya tidak ketemu.
PlayerLocation pointLocation(
  double latitude,
  double longitude,
  GeoPlace? address, {
  required String unnamed,
}) {
  final area = address == null
      ? ''
      : placeLabel(address.district, address.area);
  return PlayerLocation(
    latitude: latitude,
    longitude: longitude,
    name: area.isEmpty ? unnamed : area,
    area: area,
  );
}

/// Alamat di sekitar titik pemain, atau null kalau tidak ketemu. Titiknya
/// dibulatkan sekitar 100 meter dulu, karena OpenStreetMap tidak perlu tahu
/// persisnya.
Future<GeoPlace?> addressNear(
  GeocodingService geo,
  double latitude,
  double longitude,
) async {
  double rough(double degrees) => double.parse(degrees.toStringAsFixed(3));
  try {
    return await geo
        .reverse(rough(latitude), rough(longitude))
        .timeout(const Duration(seconds: 6));
  } on Object {
    return null;
  }
}

/// Tempat main PB yang nama tempatnya atau nama PB-nya cocok dengan [query],
/// dicocokkan dari awal tiap kata. Banyak GOR belum tercatat di
/// OpenStreetMap, jadi dicari juga di data app.
List<({PlayerLocation location, String detail})> clubPlaces(
  List<Pb> pbs,
  String query, {
  int max = 3,
}) {
  List<String> words(String text) =>
      text.toLowerCase().split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
        ..removeWhere((w) => w.isEmpty);
  final asked = words(query);
  if (asked.isEmpty) return const [];
  bool matches(String text) {
    final own = words(text);
    return asked.every((a) => own.any((w) => w.startsWith(a)));
  }

  final found = <String, ({PlayerLocation location, String detail})>{};
  for (final pb in pbs) {
    if (!pb.isOpen || pb.latitude == null || pb.longitude == null) continue;
    final byVenue = matches(pb.venue);
    if (!byVenue && !matches(pb.name)) continue;
    final (name, other) = byVenue ? (pb.venue, pb.name) : (pb.name, pb.venue);
    final area = placeLabel(pb.district, pb.area);
    found.putIfAbsent(
      '$name/$area'.toLowerCase(),
      () => (
        location: PlayerLocation(
          latitude: pb.latitude!,
          longitude: pb.longitude!,
          name: name,
          area: area,
        ),
        detail: '$other · $area',
      ),
    );
  }
  return found.values.take(max).toList();
}

/// [place] adalah [location] yang sama, tapi dari OpenStreetMap. Titiknya bisa
/// beda gerbang atau gedung.
bool samePlace(PlayerLocation location, GeoPlace place) =>
    sameName(location.name, placeName(place)) &&
    distanceKm(
          location.latitude,
          location.longitude,
          place.latitude,
          place.longitude,
        ) <
        1;
