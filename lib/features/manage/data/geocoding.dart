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
  });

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

/// Wilayah Surabaya untuk kecamatan, atau null kalau bukan kecamatan
/// Surabaya.
String? surabayaAreaFor(String district) {
  final d = _clean(district).toLowerCase();
  for (final e in surabayaAreas.entries) {
    if (e.value.any((k) => k.toLowerCase() == d)) return e.key;
  }
  return null;
}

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
    if (coords != null) return reverse(coords.$1, coords.$2);
    final name = placeFromMapsUrl(full);
    if (name == null || name.isEmpty) return null;
    final found = await search(name);
    return found.firstOrNull;
  }
}
