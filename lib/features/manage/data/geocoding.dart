import 'dart:convert';
import 'dart:io';

/// Tempat hasil pencarian lokasi GOR.
class GeoPlace {
  const GeoPlace({
    required this.latitude,
    required this.longitude,
    required this.label,
    required this.district,
    required this.area,
    this.name,
  });

  /// Nama tempatnya, misalnya "GOR Kertajaya". Null berarti tidak diberi tahu
  /// sumbernya; kosong berarti memang tidak bernama.
  final String? name;

  /// Nama yang pantas dipakai sebagai nama tempat main, atau kosong kalau
  /// hasilnya hanya jalan, nomor, atau koordinat.
  String get venueName {
    final text = (name ?? label.split(',').first).trim();
    final notVenue = RegExp(
      r'^(jalan|jl|jln|gang|gg|rt|rw|no|nomor)\b|^[-\d]|°',
      caseSensitive: false,
    );
    return notVenue.hasMatch(text) ? '' : text;
  }

  GeoPlace named(String name) => GeoPlace(
    latitude: latitude,
    longitude: longitude,
    label: label,
    district: district,
    area: area,
    name: name,
  );

  final double latitude;
  final double longitude;

  /// Alamat lengkap untuk ditampilkan ke pengurus.
  final String label;

  /// Kecamatan, misalnya "Gubeng". Kosong kalau tidak diketahui.
  final String district;

  /// Wilayah untuk filter Cari PB, misalnya "Surabaya Timur", atau nama
  /// kota/kabupaten di luar Surabaya.
  final String area;
}

/// Wilayah Surabaya per kecamatan (31 kecamatan).
const surabayaAreas = {
  'Surabaya Pusat': ['Bubutan', 'Genteng', 'Simokerto', 'Tegalsari'],
  'Surabaya Utara': [
    'Bulak',
    'Kenjeran',
    'Krembangan',
    'Pabean Cantian',
    'Semampir',
  ],
  'Surabaya Timur': [
    'Gubeng',
    'Gunung Anyar',
    'Mulyorejo',
    'Rungkut',
    'Sukolilo',
    'Tambaksari',
    'Tenggilis Mejoyo',
  ],
  'Surabaya Selatan': [
    'Dukuh Pakis',
    'Gayungan',
    'Jambangan',
    'Karang Pilang',
    'Sawahan',
    'Wiyung',
    'Wonocolo',
    'Wonokromo',
  ],
  'Surabaya Barat': [
    'Asemrowo',
    'Benowo',
    'Lakarsantri',
    'Pakal',
    'Sambikerep',
    'Sukomanunggal',
    'Tandes',
  ],
};

String _clean(String s) => s
    .replaceFirst(RegExp(r'^(Kecamatan|Kec\.)\s+', caseSensitive: false), '')
    .replaceFirst(RegExp(r'^(Kota|Kabupaten)\s+', caseSensitive: false), '')
    .trim();

String _key(String s) => _clean(s).toLowerCase().replaceAll(RegExp(r'\s+'), '');

/// Nama baku kecamatan Surabaya dan wilayahnya, atau null kalau bukan
/// kecamatan Surabaya. Spasi diabaikan, jadi "Dukuhpakis" dikenali sebagai
/// "Dukuh Pakis".
(String district, String area)? surabayaDistrict(String text) {
  final d = _key(text);
  for (final e in surabayaAreas.entries) {
    for (final k in e.value) {
      if (_key(k) == d) return (k, e.key);
    }
  }
  return null;
}

/// Wilayah Surabaya untuk kecamatan, atau null kalau bukan kecamatan
/// Surabaya.
String? surabayaAreaFor(String district) => surabayaDistrict(district)?.$2;

/// Kecamatan dan wilayah dari `address` hasil Nominatim.
(String district, String area) districtAndArea(Map<String, dynamic> address) {
  String? pick(List<String> keys) {
    for (final k in keys) {
      final v = address[k];
      if (v is String && v.trim().isNotEmpty) return _clean(v);
    }
    return null;
  }

  // Urutan: kecamatan dulu, baru kelurahan atau desa.
  final candidates = [
    for (final k in [
      'city_district',
      'suburb',
      'district',
      'municipality',
      'village',
      'quarter',
    ])
      ?pick([k]),
  ];
  for (final c in candidates) {
    final area = surabayaAreaFor(c);
    if (area != null) return (c, area);
  }
  final city =
      pick(['city', 'town', 'county', 'regency', 'state_district']) ?? '';
  return (candidates.firstOrNull ?? '', city);
}

/// Koordinat dari link Google Maps yang panjang, atau null kalau tidak ada.
/// Dikenali: `@lat,lng`, `!3dlat!4dlng`, `q=`/`query=`/`ll=`/`destination=`
/// berisi `lat,lng`.
(double, double)? coordsFromMapsUrl(String url) {
  final text = Uri.decodeFull(url);
  final patterns = [
    RegExp(r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)'),
    RegExp(r'@(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)'),
    RegExp(
      r'[?&](?:q|query|ll|destination|center)=(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)',
    ),
  ];
  for (final p in patterns) {
    final m = p.firstMatch(text);
    if (m == null) continue;
    final lat = double.tryParse(m.group(1)!);
    final lng = double.tryParse(m.group(2)!);
    if (lat == null || lng == null) continue;
    if (lat.abs() > 90 || lng.abs() > 180) continue;
    return (lat, lng);
  }
  return null;
}

/// Nama tempat dari link Google Maps tanpa koordinat, misalnya
/// `/maps/place/GOR+Kertajaya/` atau `?q=GOR+Kertajaya`.
String? placeFromMapsUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  final i = uri.pathSegments.indexOf('place');
  if (i >= 0 && i + 1 < uri.pathSegments.length) {
    return uri.pathSegments[i + 1].replaceAll('+', ' ');
  }
  final q = uri.queryParameters['q'] ?? uri.queryParameters['query'];
  return q?.replaceAll('+', ' ');
}

/// Teks alamat dari Google kadang menempel ("No. 9Jl. Raya", "No.56Pradah");
/// beri spasi sebelum huruf besar yang menempel.
String _spaced(String s) => s
    .replaceAllMapped(RegExp(r'([a-z0-9.])([A-Z])'), (m) => '${m[1]} ${m[2]}')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Bagian alamat dari nama tempat di link Google Maps, dengan spasi yang
/// sudah dirapikan.
List<String> mapsAddressParts(String place) => [
  for (final p in _spaced(_withoutPlusCode(place)).split(','))
    if (p.trim().isNotEmpty) p.trim(),
];

/// Google kadang mengawali nama tempat dengan Plus Code ("MQ59+Q8J"), yang
/// tidak berarti bagi pemain. Kodenya dibuang.
String _withoutPlusCode(String place) => place.replaceFirst(
  RegExp(
    r'^\s*[23456789CFGHJMPQRVWX]{2,8}[+ ][23456789CFGHJMPQRVWX]{2,3}\b[\s,]*',
  ),
  '',
);

/// Kecamatan Surabaya yang disebut di alamat Google, kalau ada.
(String district, String area)? districtFromAddress(String place) {
  for (final p in mapsAddressParts(place)) {
    final hit = surabayaDistrict(p);
    if (hit != null) return hit;
  }
  return null;
}

/// Singkatan gelar di nama jalan. Google menulisnya disingkat ("Jl. Kol.
/// Sukardi"), OpenStreetMap biasanya lengkap ("Jalan Kolonel Sukardi").
const _streetAbbreviations = {
  'kol': 'Kolonel',
  'jend': 'Jenderal',
  'jen': 'Jenderal',
  'letjen': 'Letnan Jenderal',
  'mayjen': 'Mayor Jenderal',
  'mayjend': 'Mayor Jenderal',
  'brigjen': 'Brigadir Jenderal',
  'laksda': 'Laksamana Muda',
  'let': 'Letnan',
  'kapt': 'Kapten',
  'serma': 'Sersan Mayor',
  'dr': 'Dokter',
  'prof': 'Profesor',
  'ir': 'Insinyur',
  'kh': 'Kyai Haji',
  'h': 'Haji',
  'hr': 'Haji Raden',
};

String _expandAbbreviations(String street) => street
    .replaceAllMapped(RegExp(r'\b([A-Za-z]+)\.(\s*)'), (m) {
      final full = _streetAbbreviations[m[1]!.toLowerCase()];
      return full == null ? m[0]! : '$full ';
    })
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Urutan pencarian untuk nama tempat dari link Google Maps tanpa
/// koordinat. Penulisan Google sering berbeda dengan OpenStreetMap, jadi
/// dicoba dari yang paling tepat (nama lengkap, nama jalan) sampai yang
/// paling umum (kelurahan). Kecamatan Surabaya, kalau disebut, selalu
/// menjadi percobaan terakhir supaya alamat paling tidak ketemu di tingkat
/// kecamatan. Paling banyak [max] percobaan.
List<String> mapsSearchQueries(String place, {int max = 6}) {
  final parts = mapsAddressParts(place);
  if (parts.isEmpty) return const [];
  final city =
      parts
          .where((p) => RegExp(r'surabaya', caseSensitive: false).hasMatch(p))
          .firstOrNull ??
      (parts.length > 2 ? parts[parts.length - 2] : null);
  String withCity(String q) =>
      city == null || q.contains(city) ? q : '$q, $city';
  final queries = <String>[parts.join(', '), withCity(parts.first)];

  // Nama jalan tanpa nomor rumah, misalnya "Jalan Raya Darmo Permai II".
  // Versi dengan singkatan dilengkapi dicoba lebih dulu.
  for (final p in parts) {
    final m = RegExp(
      r'\b(Jl\.?|Jln\.?|Jalan)\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(p);
    if (m == null) continue;
    final street = m[2]!
        .replaceFirst(
          RegExp(
            r'\s+(No\.?|Nomor|Blok|Kav\.?|RT|RW)\b.*$',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    if (street.isNotEmpty) {
      queries.add(withCity('Jalan ${_expandAbbreviations(street)}'));
      queries.add(withCity('Jalan $street'));
    }
    break;
  }

  // Kelurahan atau kawasan: bagian tanpa angka, selain kota, provinsi, dan
  // kecamatan (kecamatan disimpan untuk percobaan terakhir).
  final district = districtFromAddress(place);
  for (final p in parts.skip(1)) {
    if (p == city || RegExp(r'\d').hasMatch(p)) continue;
    if (RegExp(r'java|jawa|indonesia', caseSensitive: false).hasMatch(p)) {
      continue;
    }
    if (surabayaDistrict(p) != null) continue;
    queries.add(withCity(p));
  }

  final seen = <String>{};
  final unique = [
    for (final q in queries)
      if (seen.add(q.toLowerCase())) q,
  ];
  if (district == null) return unique.take(max).toList();
  final last = withCity(district.$1);
  return [
    ...unique.where((q) => q.toLowerCase() != last.toLowerCase()).take(max - 1),
    last,
  ];
}

bool looksLikeUrl(String s) {
  final t = s.trim().toLowerCase();
  return t.startsWith('http') ||
      t.startsWith('maps.app.goo.gl') ||
      t.startsWith('goo.gl/') ||
      t.contains('google.com/maps') ||
      t.contains('maps.google.');
}

/// Pencarian lokasi. Layar hanya mengenal antarmuka ini; tes memakai
/// tiruan supaya tidak menyentuh jaringan.
abstract interface class GeocodingService {
  /// Cari dari nama tempat atau alamat.
  Future<List<GeoPlace>> search(String query);

  /// Tempel link Google Maps: koordinat dibaca, lalu alamatnya dicari.
  Future<GeoPlace?> fromMapsLink(String url);

  /// Alamat untuk titik di peta.
  Future<GeoPlace?> reverse(double latitude, double longitude);
}

/// OpenStreetMap Nominatim (gratis, tanpa kunci API). Batasnya satu
/// permintaan per detik, cukup untuk mendaftarkan PB.
class NominatimGeocoding implements GeocodingService {
  NominatimGeocoding([HttpClient? client]) : _http = client ?? HttpClient();

  final HttpClient _http;
  static const _host = 'nominatim.openstreetmap.org';
  static const _agent = 'YukBadmin/1.0 (aplikasi tugas kuliah)';

  Future<Object?> _get(String path, Map<String, String> params) async {
    final uri = Uri.https(_host, path, {
      ...params,
      'format': 'jsonv2',
      'addressdetails': '1',
      'accept-language': 'id',
    });
    final req = await _http.getUrl(uri);
    req.headers.set(HttpHeaders.userAgentHeader, _agent);
    final res = await req.close().timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      throw HttpException('Pencarian lokasi gagal (${res.statusCode}).');
    }
    return jsonDecode(await res.transform(utf8.decoder).join());
  }

  GeoPlace _place(Map<String, dynamic> r) {
    final (district, area) = districtAndArea(
      (r['address'] as Map?)?.cast<String, dynamic>() ?? const {},
    );
    return GeoPlace(
      latitude: double.parse(r['lat'].toString()),
      longitude: double.parse(r['lon'].toString()),
      label: r['display_name'] as String? ?? '',
      district: district,
      area: area,
      // Jalan dan wilayah bukan nama tempat main.
      name: const {'highway', 'boundary', 'place'}.contains(r['category'])
          ? ''
          : r['name'] as String?,
    );
  }

  @override
  Future<List<GeoPlace>> search(String query) async {
    final rows = await _get('/search', {
      'q': query,
      'countrycodes': 'id',
      'limit': '5',
    });
    return [
      for (final r in rows! as List) _place((r as Map).cast<String, dynamic>()),
    ];
  }

  @override
  Future<GeoPlace?> reverse(double latitude, double longitude) async {
    final r = await _get('/reverse', {
      'lat': '$latitude',
      'lon': '$longitude',
      'zoom': '18',
    });
    if (r is! Map || r['lat'] == null) return null;
    return _place(r.cast<String, dynamic>());
  }

  /// Link pendek (`maps.app.goo.gl`) dibuka dulu untuk mendapat alamat
  /// lengkapnya, tanpa mengikuti halaman Google sampai habis.
  Future<String> _expand(String url) async {
    var current = url.trim();
    if (!current.startsWith('http')) current = 'https://$current';
    for (var i = 0; i < 4; i++) {
      if (coordsFromMapsUrl(current) != null) return current;
      // Halaman tempat Google sudah memuat nama dan alamatnya; tidak perlu
      // mengunduh halamannya.
      final host = Uri.tryParse(current)?.host ?? '';
      if (host.contains('google.') && placeFromMapsUrl(current) != null) {
        return current;
      }
      final req = await _http.getUrl(Uri.parse(current));
      req.followRedirects = false;
      final res = await req.close().timeout(const Duration(seconds: 10));
      await res.drain<void>();
      final next = res.headers.value(HttpHeaders.locationHeader);
      if (next == null) return current;
      current = Uri.parse(current).resolve(next).toString();
    }
    return current;
  }

  @override
  Future<GeoPlace?> fromMapsLink(String url) async {
    final full = await _expand(url);
    final coords = coordsFromMapsUrl(full);
    final name = placeFromMapsUrl(full);
    if (coords != null) {
      // Nama diambil dari link, bukan dari bangunan terdekat di peta.
      final place = await reverse(coords.$1, coords.$2);
      return place?.named(
        name == null ? '' : mapsAddressParts(name).firstOrNull ?? '',
      );
    }
    if (name == null || name.isEmpty) return null;
    return placeFromAddress(name, search, pause: _pause);
  }

  /// Nominatim meminta paling banyak satu permintaan per detik.
  static const _pause = Duration(milliseconds: 1100);
}

/// Mencari lokasi dari alamat teks link Google Maps (tanpa koordinat) dengan
/// beberapa percobaan [mapsSearchQueries]. Alamat yang ditampilkan memakai
/// teks Google, dan kecamatan dari teks itu lebih diutamakan daripada hasil
/// pencarian (titik jalan bisa jatuh di kecamatan sebelah).
Future<GeoPlace?> placeFromAddress(
  String place,
  Future<List<GeoPlace>> Function(String query) search, {
  Duration pause = Duration.zero,
}) async {
  final queries = mapsSearchQueries(place);
  for (final (i, q) in queries.indexed) {
    if (i > 0 && pause > Duration.zero) await Future<void>.delayed(pause);
    final hit = (await search(q)).firstOrNull;
    if (hit == null) continue;
    final known = districtFromAddress(place);
    return GeoPlace(
      latitude: hit.latitude,
      longitude: hit.longitude,
      label: mapsAddressParts(place).join(', '),
      district: known?.$1 ?? hit.district,
      area: known?.$2 ?? hit.area,
      name: mapsAddressParts(place).firstOrNull ?? '',
    );
  }
  return null;
}
