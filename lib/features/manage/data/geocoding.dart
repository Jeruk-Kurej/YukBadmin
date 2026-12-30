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
    this.detail = '',
  });

  /// Alamat singkat di bawah namanya saat memilih hasil pencarian, misalnya
  /// "Jalan Citra Raya, Made, Surabaya, Jawa Timur".
  final String detail;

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

  /// Tempat yang sama dengan kecamatan dan kota dari [address].
  GeoPlace withAddress(GeoPlace address) => GeoPlace(
    latitude: latitude,
    longitude: longitude,
    label: label,
    district: address.district,
    area: address.area,
    name: name,
    detail: detail,
  );

  final double latitude;
  final double longitude;

  /// Alamat lengkap untuk ditampilkan ke pengurus.
  final String label;

  /// Kecamatan, misalnya "Gubeng". Kalau tidak tertulis di peta: kelurahan,
  /// atau nama kotanya. Kosong kalau alamatnya sama sekali tidak diketahui.
  final String district;

  /// Kota atau kabupaten, misalnya "Surabaya" atau "Lumajang".
  final String area;
}

/// Nama wilayah tanpa sebutan jenisnya: "Kec. Tebet" jadi "Tebet",
/// "Kabupaten Malang" jadi "Malang", "Lumajang Regency" jadi "Lumajang".
String _clean(String s) {
  final name = s
      .trim()
      .replaceFirst(
        RegExp(
          r'^(Kecamatan|Kec\.?|Kota Administrasi|Kota Adm\.?|Kota|Kabupaten|Kab\.?)\s+',
          caseSensitive: false,
        ),
        '',
      )
      .replaceFirst(
        RegExp(r'\s+(District|Regency|City)$', caseSensitive: false),
        '',
      )
      .trim();
  return _jakarta[name.toLowerCase()] ?? name;
}

/// Sebutan lain untuk Jakarta di OpenStreetMap dan Google.
const _jakarta = {
  'dki jakarta': 'Jakarta',
  'daerah khusus ibukota jakarta': 'Jakarta',
  'daerah khusus jakarta': 'Jakarta',
  'central jakarta': 'Jakarta Pusat',
  'north jakarta': 'Jakarta Utara',
  'west jakarta': 'Jakarta Barat',
  'south jakarta': 'Jakarta Selatan',
  'east jakarta': 'Jakarta Timur',
};

/// Kota di tiap provinsi, di luar Jakarta. Hanya untuk membaca hasil
/// [photonPlaces]: di kota-kota ini, kolom kabupatennya sering berisi nama
/// kecamatan.
const _cities = {
  'Aceh': {'Banda Aceh', 'Langsa', 'Lhokseumawe', 'Sabang', 'Subulussalam'},
  'Sumatera Utara': {
    'Binjai',
    'Gunungsitoli',
    'Medan',
    'Padangsidimpuan',
    'Pematangsiantar',
    'Sibolga',
    'Tanjungbalai',
    'Tebing Tinggi',
  },
  'Sumatera Barat': {
    'Bukittinggi',
    'Padang',
    'Padang Panjang',
    'Pariaman',
    'Payakumbuh',
    'Sawahlunto',
    'Solok',
  },
  'Riau': {'Dumai', 'Pekanbaru'},
  'Kepulauan Riau': {'Batam', 'Tanjungpinang'},
  'Jambi': {'Jambi', 'Sungai Penuh'},
  'Bengkulu': {'Bengkulu'},
  'Sumatera Selatan': {'Lubuklinggau', 'Pagar Alam', 'Palembang', 'Prabumulih'},
  'Kepulauan Bangka Belitung': {'Pangkalpinang'},
  'Lampung': {'Bandar Lampung', 'Metro'},
  'Banten': {'Cilegon', 'Serang', 'Tangerang', 'Tangerang Selatan'},
  'Jawa Barat': {
    'Bandung',
    'Banjar',
    'Bekasi',
    'Bogor',
    'Cimahi',
    'Cirebon',
    'Depok',
    'Sukabumi',
    'Tasikmalaya',
  },
  'Jawa Tengah': {
    'Magelang',
    'Pekalongan',
    'Salatiga',
    'Semarang',
    'Surakarta',
    'Tegal',
  },
  'Yogyakarta': {'Yogyakarta'},
  'Jawa Timur': {
    'Batu',
    'Blitar',
    'Kediri',
    'Madiun',
    'Malang',
    'Mojokerto',
    'Pasuruan',
    'Probolinggo',
    'Surabaya',
  },
  'Bali': {'Denpasar'},
  'Nusa Tenggara Barat': {'Bima', 'Mataram'},
  'Nusa Tenggara Timur': {'Kupang'},
  'Kalimantan Barat': {'Pontianak', 'Singkawang'},
  'Kalimantan Selatan': {'Banjarbaru', 'Banjarmasin'},
  'Kalimantan Tengah': {'Palangka Raya'},
  'Kalimantan Timur': {'Balikpapan', 'Bontang', 'Samarinda'},
  'Kalimantan Utara': {'Tarakan'},
  'Sulawesi Utara': {'Bitung', 'Kotamobagu', 'Manado', 'Tomohon'},
  'Gorontalo': {'Gorontalo'},
  'Sulawesi Tengah': {'Palu'},
  'Sulawesi Selatan': {'Makassar', 'Palopo', 'Parepare'},
  'Sulawesi Tenggara': {'Baubau', 'Kendari'},
  'Maluku': {'Ambon', 'Tual'},
  'Maluku Utara': {'Ternate', 'Tidore Kepulauan'},
  'Papua': {'Jayapura'},
  'Papua Barat': {'Sorong'},
  'Papua Barat Daya': {'Sorong'},
};

/// Ada kecamatan yang namanya sama dengan kota di provinsi lain, misalnya
/// Depok di Sleman, jadi provinsinya ikut dicocokkan.
bool _isCity(String name, String state) =>
    _cities[state]?.any((c) => sameName(c, name)) ?? false;

/// Sebutan jenis, spasi, dan huruf besar diabaikan, jadi "Dukuhpakis" sama
/// dengan "Kec. Dukuh Pakis".
bool sameName(String a, String b) => _key(a) == _key(b);

String _key(String s) =>
    _clean(s).toLowerCase().replaceAll(RegExp(r'[\s-]+'), '');

/// Kecamatan dan kota dari `address` hasil Nominatim. Kuncinya berbeda-beda
/// per daerah: di kabupaten nama kabupatennya ada di `county`, di Jakarta kota
/// administrasinya ada di `city_district`.
(String district, String area) districtAndArea(Map<String, dynamic> address) {
  String at(String key) {
    final v = address[key];
    return v is String ? _clean(v) : '';
  }

  final inJakarta = at('city_district').startsWith('Jakarta ');
  final area = [
    at('county'),
    if (inJakarta) at('city_district'),
    for (final k in ['city', 'town', 'regency', 'state_district', 'state'])
      at(k),
  ].firstWhere((s) => s.isNotEmpty, orElse: () => '');
  final district = [
    at('municipality'),
    at('district'),
    if (!inJakarta) at('city_district'),
    for (final k in ['town', 'suburb', 'village', 'quarter']) at(k),
  ].firstWhere((s) => s.isNotEmpty && !sameName(s, area), orElse: () => area);
  return (district, area);
}

/// Kolom kota kadang diisi alamat lengkap, misalnya "Keputih, Sukolilo,
/// Surabaya" atau "Surabaya City, East Java, Indonesia". Kotanya ada di
/// akhir hasilnya, didahului kecamatannya.
List<String> _cityParts(String text) {
  final parts = [
    for (final p in text.split(','))
      if (p.trim().isNotEmpty) p.trim(),
  ];
  final named = parts.indexWhere(_cityTitle.hasMatch);
  return named < 0 ? parts : parts.sublist(0, named + 1);
}

final _cityTitle = RegExp(
  r'^(Kota|Kabupaten|Kab\.?)\s|\s(Regency|City)$',
  caseSensitive: false,
);

/// Hasil pencarian Photon. Tempat yang sama cukup sekali: OpenStreetMap
/// sering mencatat satu kampus sebagai gedung dan halte sekaligus, dan nama
/// kota sebagai titik pusatnya, batas wilayahnya, dan stasiunnya.
///
/// Kecamatan dan kotanya hanya untuk ditampilkan di daftar saran. Yang
/// disimpan dibaca dari titiknya, lihat [ExactAddress].
List<GeoPlace> photonPlaces(Object? json) {
  final found = <String, (int rank, GeoPlace place)>{};
  for (final f in (json! as Map)['features'] as List) {
    final p = ((f as Map)['properties'] as Map).cast<String, Object?>();
    String at(String key) => p[key]?.toString().trim() ?? '';
    final street = at('street');
    final name = at('name').isNotEmpty
        ? at('name')
        : street.isNotEmpty && at('housenumber').isNotEmpty
        ? '$street ${at('housenumber')}'
        : '';
    if (name.isEmpty || at('countrycode') != 'ID') continue;
    if (RegExp(r'^R[TW]\b').hasMatch(name)) continue;

    // Kota, kabupaten, atau kecamatan itu sendiri tidak mengisi kolomnya.
    String level(String key) => _clean(at('type') == key ? name : at(key));
    // Provinsi Jakarta ditulis "Jawa".
    final state = level('state') == 'Jawa' ? '' : level('state');
    final cityParts = _cityParts(level('city'));
    final city = cityParts.isEmpty ? '' : _clean(cityParts.last);
    final county = _isCity(city, state) ? '' : level('county');
    final area = [
      county,
      city,
      state,
    ].firstWhere((s) => s.isNotEmpty, orElse: () => '');
    // Di kabupaten, `city` berisi kecamatannya dan `district` desanya.
    final district = [
      if (county.isNotEmpty) city,
      if (cityParts.length > 1) _clean(cityParts[cityParts.length - 2]),
      level('district'),
    ].firstWhere((s) => s.isNotEmpty && !sameName(s, area), orElse: () => area);
    final detail = <String>[];
    for (final part in [
      if (!name.startsWith(street)) street,
      district,
      area,
      state,
    ]) {
      if (part.isEmpty || sameName(part, name)) continue;
      if (!detail.any((d) => sameName(d, part))) detail.add(part);
    }
    final [lon, lat, ...] = ((f['geometry'] as Map)['coordinates'] as List)
        .cast<num>();
    final place = GeoPlace(
      latitude: lat.toDouble(),
      longitude: lon.toDouble(),
      label: [name, ...detail].join(', '),
      district: district,
      area: area,
      name: name,
      detail: detail.join(', '),
    );
    final rank = switch (at('osm_key')) {
      'place' => 0,
      'railway' || 'public_transport' => 3,
      _ when at('osm_value') == 'bus_stop' => 3,
      'boundary' => 2,
      _ => 1,
    };
    final key = '${_key(name)}/${_key(area)}';
    final known = found[key];
    if (known == null || rank < known.$1) found[key] = (rank, place);
  }
  return [for (final (_, place) in found.values) place];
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

/// Letak kota di alamat Google, yang selalu ditulis
/// "nama, jalan, kelurahan, kecamatan, kota, provinsi dan kode pos".
int? _cityIndex(List<String> parts) {
  final named = parts.lastIndexWhere(_cityTitle.hasMatch);
  if (named > 0) return named;
  var last = parts.length - 1;
  if (last > 0 && parts[last].toLowerCase() == 'indonesia') last--;
  if (last > 0 && RegExp(r'\b\d{5}$').hasMatch(parts[last])) last--;
  return last > 0 && !_hasNumber(parts[last]) ? last : null;
}

bool _hasNumber(String s) => RegExp(r'\d').hasMatch(s);

/// Kecamatan dan kota yang disebut di alamat Google. Null kalau
/// kecamatannya tidak jelas tertulis.
(String district, String area)? districtFromAddress(String place) {
  final parts = mapsAddressParts(place);
  if (parts.isEmpty) return null;
  final city = _cityIndex(parts);
  // Bagian pertama itu nama tempatnya, bukan kecamatan.
  if (city == null || city < 2) return null;
  final district = parts[city - 1];
  if (_hasNumber(district) ||
      RegExp(r'^(jl|jln|jalan)\b', caseSensitive: false).hasMatch(district)) {
    return null;
  }
  return (_clean(district), _clean(parts[city]));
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
/// paling umum (kelurahan). Kecamatannya, kalau disebut, selalu menjadi
/// percobaan terakhir supaya alamat paling tidak ketemu di tingkat kecamatan.
/// Paling banyak [max] percobaan.
List<String> mapsSearchQueries(String place, {int max = 6}) {
  final parts = mapsAddressParts(place);
  if (parts.isEmpty) return const [];
  final cityAt = _cityIndex(parts);
  final city = cityAt == null ? null : _clean(parts[cityAt]);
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

  // Kelurahan atau kawasan: bagian tanpa angka di antara nama tempat dan
  // kecamatannya (kecamatan disimpan untuk percobaan terakhir).
  final district = districtFromAddress(place);
  final areaEnd = (cityAt ?? parts.length) - (district == null ? 0 : 1);
  for (final p in parts.take(areaEnd).skip(1)) {
    if (!_hasNumber(p)) queries.add(withCity(p));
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

/// Kata kunci untuk [GeocodingService.suggest]. "Jl" tidak dikenali di sana,
/// dan "kec tebet" atau "kota malang" malah menemukan kantor dan stasiunnya.
String suggestQuery(String text) {
  final query = text
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'\bjln?\b\.?', caseSensitive: false), 'Jalan');
  return query.replaceFirst(
    RegExp(
      r'^(kec(amatan)?|kab(upaten)?|kota(?! (lama|tua|baru)\b))\b\.? (?=.)',
      caseSensitive: false,
    ),
    '',
  );
}

/// Pencarian lokasi. Layar hanya mengenal antarmuka ini; tes memakai
/// tiruan supaya tidak menyentuh jaringan.
abstract interface class GeocodingService {
  /// Cari dari nama tempat atau alamat yang sudah selesai ditulis.
  Future<List<GeoPlace>> search(String query);

  /// Saran selagi nama tempatnya masih diketik, yang di sekitar [near] lebih
  /// dulu. Kecamatan dan kotanya belum tentu tepat, lihat [ExactAddress].
  Future<List<GeoPlace>> suggest(String query, {(double, double)? near});

  /// Tempel link Google Maps: koordinat dibaca, lalu alamatnya dicari.
  Future<GeoPlace?> fromMapsLink(String url);

  /// Alamat untuk titik di peta.
  Future<GeoPlace?> reverse(double latitude, double longitude);
}

extension ExactAddress on GeocodingService {
  /// Saran [place] dengan kecamatan dan kota yang dibaca dari titiknya. Tanpa
  /// internet, alamat dari sarannya yang dipakai.
  Future<GeoPlace> exact(GeoPlace place) async {
    try {
      final address = await reverse(
        place.latitude,
        place.longitude,
      ).timeout(const Duration(seconds: 6));
      if (address == null || address.area.isEmpty) return place;
      return place.withAddress(address);
    } on Object {
      return place;
    }
  }
}

/// Dua layanan OpenStreetMap yang gratis dan tanpa kunci API: Nominatim untuk
/// alamat, dan Photon untuk saran selagi mengetik (Nominatim melarangnya).
/// Keduanya hanya untuk pemakaian wajar, sekitar satu permintaan per detik.
class OsmGeocoding implements GeocodingService {
  OsmGeocoding([HttpClient? client])
    : _http =
          client ??
          (HttpClient()..connectionTimeout = const Duration(seconds: 10));

  final HttpClient _http;
  static const _agent = 'YukBadmin/1.0 (aplikasi tugas kuliah)';

  Future<HttpClientResponse> _open(Uri uri) async {
    final req = await _http.getUrl(uri);
    req.headers.set(HttpHeaders.userAgentHeader, _agent);
    return req.close().timeout(const Duration(seconds: 10));
  }

  Future<Object?> _json(HttpClientResponse res) async {
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw HttpException('Pencarian lokasi gagal (${res.statusCode}).');
    }
    return jsonDecode(await res.transform(utf8.decoder).join());
  }

  Future<Object?> _get(String path, Map<String, String> params) async => _json(
    await _open(
      Uri.https('nominatim.openstreetmap.org', path, {
        ...params,
        'format': 'jsonv2',
        'addressdetails': '1',
        'accept-language': 'id',
      }),
    ),
  );

  @override
  Future<List<GeoPlace>> suggest(String query, {(double, double)? near}) async {
    final uri = Uri.https('photon.komoot.io', '/api/', {
      'q': suggestQuery(query),
      'limit': '10',
      // Indonesia saja.
      'bbox': '94.9,-11.1,141.1,6.2',
      if (near case (final latitude, final longitude)) ...{
        'lat': '$latitude',
        'lon': '$longitude',
      },
    });
    var res = await _open(uri);
    // Sedang ramai: biasanya sudah bisa lagi sedetik kemudian.
    if (res.statusCode == HttpStatus.serviceUnavailable ||
        res.statusCode == HttpStatus.tooManyRequests) {
      await res.drain<void>();
      await Future<void>.delayed(_pause);
      res = await _open(uri);
    }
    return photonPlaces(await _json(res));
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

  /// Layanannya meminta paling banyak satu permintaan per detik.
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
    // Nama yang sama ditulis seperti di peta: "Dukuh Pakis", bukan
    // "Dukuhpakis".
    String spelled(String? google, String map) =>
        google == null || sameName(google, map) ? map : google;
    return GeoPlace(
      latitude: hit.latitude,
      longitude: hit.longitude,
      label: mapsAddressParts(place).join(', '),
      district: spelled(known?.$1, hit.district),
      area: spelled(known?.$2, hit.area),
      name: mapsAddressParts(place).firstOrNull ?? '',
    );
  }
  return null;
}
