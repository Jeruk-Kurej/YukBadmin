import '../../manage/data/geocoding.dart';
import 'location_search.dart';
import 'player_location.dart' show distanceKm;

/// Kata umum di nama tempat main. Tempat yang sama bisa ditulis "GOR Amerta"
/// di Google Maps dan "Gedung Amerta" di OpenStreetMap.
const _venueWords = {
  'gor',
  'gedung',
  'hall',
  'lapangan',
  'stadion',
  'arena',
  'sport',
  'sports',
  'center',
  'centre',
  'badminton',
  'bulutangkis',
  'bulu',
  'tangkis',
  'olahraga',
  'serbaguna',
};

/// Nama inti tempat main: "GOR Bulutangkis Amerta" jadi "Amerta". Null kalau
/// tidak ada kata umum yang dibuang, atau sisanya terlalu pendek untuk dicari.
String? venueCore(String query) {
  final words = query.trim().split(RegExp(r'\s+'));
  final all = words.length;
  bool common(String word) => _venueWords.contains(word.toLowerCase());
  while (words.isNotEmpty && common(words.first)) {
    words.removeAt(0);
  }
  while (words.isNotEmpty && common(words.last)) {
    words.removeLast();
  }
  final core = words.join(' ');
  return words.length == all || core.length < 3 ? null : core;
}

extension VenueSearch on GeocodingService {
  /// Seperti [suggest], tapi tempat main yang belum ketemu di sekitar [near]
  /// dicari lagi dengan sebutan lain. Yang benar-benar tempat main dan dekat
  /// tampil lebih dulu.
  Future<List<GeoPlace>> findVenue(
    String query, {
    (double, double)? near,
  }) async {
    final found = await suggest(query, near: near);
    final core = venueCore(query);
    if (core == null) return found;

    final asked = wordsOf(core);
    // 0 tempat main di sekitar sini, sampai 4 hanya disebut di alamatnya. Null
    // berarti tidak menyebut namanya sama sekali.
    int? rank(GeoPlace place) {
      final name = placeName(place);
      if (!mentions(name, asked)) {
        return mentions(place.detail, asked) ? 4 : null;
      }
      final venue = wordsOf(name).any(_venueWords.contains);
      final (latitude, longitude) = near ?? (place.latitude, place.longitude);
      final km = distanceKm(
        latitude,
        longitude,
        place.latitude,
        place.longitude,
      );
      return (km < _around ? 0 : 2) + (venue ? 0 : 1);
    }

    final more = found.any((p) => rank(p) == 0)
        ? const <List<GeoPlace>>[]
        : await Future.wait([
            for (final other in ['Gedung $core', core])
              suggest(other, near: near).catchError((_) => const <GeoPlace>[]),
          ]);
    final all = <GeoPlace>[];
    for (final place in [...found, ...more.expand((places) => places)]) {
      if (!all.any((p) => _same(p, place))) all.add(place);
    }
    final ranked = [
      for (var r = 0; r <= 4; r++)
        for (final place in all)
          if (rank(place) == r) place,
    ];
    // Salah ketik: yang ada hanya tebakan petanya.
    return ranked.isEmpty ? all : ranked;
  }
}

/// Jarak yang masih wajar untuk main, dalam kilometer.
const _around = 100;

bool _same(GeoPlace a, GeoPlace b) =>
    sameName(placeName(a), placeName(b)) &&
    distanceKm(a.latitude, a.longitude, b.latitude, b.longitude) < 1;
