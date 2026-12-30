import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/manage/data/geocoding.dart';

void main() {
  group('membaca link Google Maps', () {
    test('format @lat,lng', () {
      expect(
        coordsFromMapsUrl(
          'https://www.google.com/maps/place/GOR+Kertajaya/@-7.2795,112.7639,17z/data=!3m1',
        ),
        (-7.2795, 112.7639),
      );
    });

    test('format !3d!4d lebih diutamakan daripada @', () {
      expect(
        coordsFromMapsUrl(
          'https://www.google.com/maps/place/X/@-7.30,112.70,15z/data=!4m6!3m5!3d-7.2795!4d112.7639',
        ),
        (-7.2795, 112.7639),
      );
    });

    test('format ?q=lat,lng', () {
      expect(coordsFromMapsUrl('https://maps.google.com/?q=-7.25,112.75'), (
        -7.25,
        112.75,
      ));
    });

    test('link tanpa koordinat', () {
      expect(coordsFromMapsUrl('https://maps.app.goo.gl/AbCdEf123'), isNull);
      expect(
        placeFromMapsUrl('https://www.google.com/maps/place/GOR+Kertajaya/'),
        'GOR Kertajaya',
      );
    });

    test('mengenali teks sebagai link atau pencarian', () {
      expect(looksLikeUrl('maps.app.goo.gl/AbC'), isTrue);
      expect(looksLikeUrl('https://www.google.com/maps/@-7,112,15z'), isTrue);
      expect(looksLikeUrl('GOR Kertajaya Gubeng'), isFalse);
    });
  });

  group('kecamatan dan kota dari alamat peta', () {
    // Bentuk alamat OpenStreetMap berbeda-beda per kota. Semuanya di bawah ini
    // alamat sungguhan.
    void expectPlace(Map<String, String> address, (String, String) place) =>
        expect(districtAndArea(address), place, reason: '$address');

    test('kota: kecamatannya didahulukan daripada nama kawasan', () {
      expectPlace(
        {
          'suburb': 'Citraland',
          'municipality': 'Lakarsantri',
          'city': 'Surabaya',
        },
        ('Lakarsantri', 'Surabaya'),
      );
      expectPlace(
        {'village': 'Airlangga', 'city_district': 'Gubeng', 'city': 'Surabaya'},
        ('Gubeng', 'Surabaya'),
      );
      expectPlace(
        {'suburb': 'Klojen', 'city': 'Kota Malang', 'district': 'Klojen'},
        ('Klojen', 'Malang'),
      );
      expectPlace(
        {
          'suburb': 'Babakan Ciamis',
          'district': 'Sumur Bandung',
          'city': 'Kota Bandung',
        },
        ('Sumur Bandung', 'Bandung'),
      );
      expectPlace(
        {
          'village': 'Dauh Puri Kelod',
          'town': 'Denpasar Barat',
          'city': 'Denpasar',
        },
        ('Denpasar Barat', 'Denpasar'),
      );
    });

    test('kabupaten: nama kabupatennya, bukan nama ibu kotanya', () {
      expectPlace(
        {'municipality': 'Waru', 'county': 'Kabupaten Sidoarjo'},
        ('Waru', 'Sidoarjo'),
      );
      expectPlace(
        {
          'hamlet': 'Banurejo',
          'town': 'Kepanjen',
          'county': 'Kabupaten Malang',
        },
        ('Kepanjen', 'Malang'),
      );
      expectPlace(
        {'village': 'Labruk Kidul', 'county': 'Lumajang'},
        ('Labruk Kidul', 'Lumajang'),
      );
    });

    test('Jakarta: kota administrasinya', () {
      expectPlace(
        {
          'village': 'Tebet Timur',
          'suburb': 'Tebet',
          'city_district': 'Jakarta Selatan',
          'city': 'Daerah Khusus Ibukota Jakarta',
        },
        ('Tebet', 'Jakarta Selatan'),
      );
    });

    test('kecamatan tidak tertulis di peta: tetap bisa dipakai', () {
      // Pusat kota Lumajang. Dulu kecamatannya kosong, jadi toko dan PB di
      // sana ditolak formulirnya.
      expectPlace(
        {'city': 'Lumajang', 'county': 'Lumajang', 'state': 'Jawa Timur'},
        ('Lumajang', 'Lumajang'),
      );
      expectPlace({'state': 'Jawa Timur'}, ('Jawa Timur', 'Jawa Timur'));
      expectPlace({}, ('', ''));
    });
  });

  group('pencarian nama tempat', () {
    List<GeoPlace> places(List<Map<String, Object?>> list) => photonPlaces({
      'features': [
        for (final p in list)
          {
            'geometry': {
              'coordinates': [112.6317, -7.2858],
            },
            'properties': {'countrycode': 'ID', 'state': 'Jawa Timur', ...p},
          },
      ],
    });

    test('nama, kecamatan, kota, dan titiknya', () {
      final p = places([
        {
          'name': 'Universitas Ciputra',
          'osm_key': 'amenity',
          'type': 'house',
          'street': 'Jalan Citra Raya Niaga',
          'locality': 'RW 07',
          'district': 'Made',
          'city': 'Surabaya',
        },
      ]).single;
      expect(p.name, 'Universitas Ciputra');
      expect((p.district, p.area), ('Made', 'Surabaya'));
      expect((p.latitude, p.longitude), (-7.2858, 112.6317));
      expect(p.detail, 'Jalan Citra Raya Niaga, Made, Surabaya, Jawa Timur');
    });

    test('kabupaten dan kecamatan juga bisa dicari', () {
      final [kab, kec] = places([
        {'name': 'Lumajang', 'osm_key': 'boundary', 'type': 'county'},
        {
          'name': 'Kepanjen',
          'osm_key': 'place',
          'type': 'city',
          'county': 'Kabupaten Malang',
        },
      ]);
      expect((kab.district, kab.area), ('Lumajang', 'Lumajang'));
      expect(kab.detail, 'Jawa Timur');
      expect((kec.district, kec.area), ('Kepanjen', 'Malang'));
      expect(kec.detail, 'Malang, Jawa Timur');
    });

    test('di kabupaten, kecamatannya ada di kolom city', () {
      final [tekung, sekolah] = places([
        {
          'name': 'Tekung',
          'osm_key': 'place',
          'type': 'city',
          'county': 'Lumajang',
        },
        {
          'name': 'MTS Negeri 9 Sleman',
          'osm_key': 'amenity',
          'type': 'house',
          'street': 'Gang Sidomawar',
          'district': 'Maguwoharjo',
          'city': 'Depok',
          'county': 'Sleman',
          'state': 'Yogyakarta',
        },
      ]);
      expect((tekung.district, tekung.area), ('Tekung', 'Lumajang'));
      expect((sekolah.district, sekolah.area), ('Depok', 'Sleman'));
      expect(sekolah.detail, 'Gang Sidomawar, Depok, Sleman, Yogyakarta');
    });

    test('Jakarta tidak ditulis di Pulau Jawa', () {
      final p = places([
        {
          'name': 'Bursa Efek Jakarta',
          'osm_key': 'building',
          'type': 'house',
          'district': 'Kebayoran Baru',
          'city': 'DKI Jakarta',
          'state': 'Jawa',
        },
      ]).single;
      expect((p.district, p.area), ('Kebayoran Baru', 'Jakarta'));
      expect(p.detail, 'Kebayoran Baru, Jakarta');
    });

    test('alamat bernomor tanpa nama memakai jalan dan nomornya', () {
      final p = places([
        {
          'osm_key': 'building',
          'type': 'house',
          'street': 'Jalan Kertajaya',
          'housenumber': '12',
          'district': 'Gubeng',
          'city': 'Surabaya',
        },
      ]).single;
      expect(p.name, 'Jalan Kertajaya 12');
      expect(p.detail, 'Gubeng, Surabaya, Jawa Timur');
    });

    test('jalan memakai nama jalannya', () {
      final p = places([
        {
          'name': 'Jalan Kertajaya',
          'osm_key': 'highway',
          'type': 'street',
          'district': 'Gubeng',
          'city': 'Surabaya',
        },
      ]).single;
      expect(p.name, 'Jalan Kertajaya');
      expect(p.detail, 'Gubeng, Surabaya, Jawa Timur');
    });

    test('tempat yang sama cukup sekali, dan halte mengalah', () {
      final found = places([
        {
          'name': 'Universitas Ciputra',
          'osm_key': 'highway',
          'osm_value': 'bus_stop',
          'district': 'Lakarsantri',
          'city': 'Surabaya',
        },
        {
          'name': 'Universitas Ciputra',
          'osm_key': 'amenity',
          'osm_value': 'university',
          'district': 'Made',
          'city': 'Surabaya',
        },
        {
          'name': 'Universitas Ciputra',
          'osm_key': 'amenity',
          'district': 'Panambungan',
          'city': 'Makassar',
          'state': 'Sulawesi Selatan',
        },
      ]);
      expect(
        [for (final p in found) (p.district, p.area)],
        [('Made', 'Surabaya'), ('Panambungan', 'Makassar')],
      );
    });

    test(
      'nama kota: pusat kotanya, bukan tengah kabupaten atau stasiunnya',
      () {
        final found = photonPlaces({
          'features': [
            for (final (key, type, lon, lat, city) in [
              ('boundary', 'county', 113.1437, -8.1238, null),
              ('place', 'city', 113.2244, -8.1352, null),
              ('railway', 'house', 113.2494, -7.9942, 'Klakah'),
            ])
              {
                'geometry': {
                  'coordinates': [lon, lat],
                },
                'properties': {
                  'name': 'Lumajang',
                  'countrycode': 'ID',
                  'osm_key': key,
                  'type': type,
                  'city': ?city,
                  if (type != 'county') 'county': 'Lumajang',
                  'state': 'Jawa Timur',
                },
              },
          ],
        }).single;
        expect((found.latitude, found.longitude), (-8.1352, 113.2244));
      },
    );

    test('kota besar: yang di kolom kabupaten itu kecamatannya', () {
      final [bandung, jogja] = places([
        {
          'name': 'Alun-Alun Kota Bandung',
          'osm_key': 'leisure',
          'type': 'house',
          'district': 'Balong Gede',
          'city': 'Bandung',
          'county': 'Lengkong',
          'state': 'Jawa Barat',
        },
        // Letaknya di kota, tapi kabupatennya ditulis kecamatan di Sleman.
        {
          'name': 'Taman Pintar',
          'osm_key': 'tourism',
          'type': 'house',
          'district': 'Ngupasan',
          'city': 'Yogyakarta',
          'county': 'Depok',
          'state': 'Yogyakarta',
        },
      ]);
      expect((bandung.district, bandung.area), ('Balong Gede', 'Bandung'));
      expect(bandung.detail, 'Balong Gede, Bandung, Jawa Barat');
      expect((jogja.district, jogja.area), ('Ngupasan', 'Yogyakarta'));
      expect(jogja.detail, 'Ngupasan, Yogyakarta');
    });

    test('kota yang diisi alamat lengkap dirapikan', () {
      final [puncak, klinik] = places([
        {
          'name': 'Apartemen Puncak Kertajaya',
          'osm_key': 'building',
          'type': 'house',
          'district': 'Keputih',
          'city': 'Keputih, Sukolilo, Surabaya',
        },
        {
          'name': 'Miracle',
          'osm_key': 'amenity',
          'type': 'house',
          'district': 'Manyar Sabrangan',
          'city': 'Surabaya City, East Java, Indonesia',
        },
      ]);
      expect((puncak.district, puncak.area), ('Sukolilo', 'Surabaya'));
      expect(puncak.detail, 'Sukolilo, Surabaya, Jawa Timur');
      expect((klinik.district, klinik.area), ('Manyar Sabrangan', 'Surabaya'));
    });

    test('batas RT dan RW bukan tempat yang dicari', () {
      expect(
        places([
          {'name': 'RW 09 Kel. Oro Oro Dowo', 'osm_key': 'boundary'},
          {'name': 'RT 03', 'osm_key': 'boundary'},
        ]),
        isEmpty,
      );
    });

    test('singkatan yang biasa diketik dilengkapi', () {
      expect(suggestQuery('jl kertajaya'), 'Jalan kertajaya');
      expect(suggestQuery(' Jl. Ijen  25 '), 'Jalan Ijen 25');
      expect(suggestQuery('gor jln sudirman'), 'gor Jalan sudirman');
      expect(suggestQuery('kec. tebet'), 'tebet');
      expect(suggestQuery('Kabupaten Lumajang'), 'Lumajang');
      expect(suggestQuery('kab lumajang'), 'lumajang');
      expect(suggestQuery('kota malang'), 'malang');
      // Nama tempatnya memang diawali "Kota".
      expect(suggestQuery('kota lama semarang'), 'kota lama semarang');
      expect(suggestQuery('kabupaten'), 'kabupaten');
    });

    test('saran yang dipilih: kecamatan dan kotanya dibaca dari titiknya', () {
      const saran = GeoPlace(
        latitude: -7.2858,
        longitude: 112.6317,
        label: 'Universitas Ciputra, Made, Surabaya, Jawa Timur',
        district: 'Made',
        area: 'Surabaya',
        name: 'Universitas Ciputra',
        detail: 'Made, Surabaya, Jawa Timur',
      );
      const alamat = GeoPlace(
        latitude: -7.28,
        longitude: 112.63,
        label: 'Jalan Citra Raya Niaga, Sambikerep, Surabaya',
        district: 'Sambikerep',
        area: 'Surabaya',
      );
      final p = saran.withAddress(alamat);
      expect((p.district, p.area), ('Sambikerep', 'Surabaya'));
      expect((p.name, p.latitude), ('Universitas Ciputra', -7.2858));
      expect(p.label, saran.label);
    });

    test('di luar Indonesia dan yang tidak bernama dilewati', () {
      expect(
        places([
          {'name': 'Johor Bahru', 'countrycode': 'MY'},
          {'osm_key': 'highway'},
        ]),
        isEmpty,
      );
    });
  });

  group('link pendek Google tanpa koordinat', () {
    const place =
        'Badminton Corner Darmo Permai, Ruko No. 9Jl. Raya Darmo Permai II '
        'No.56Pradahkalikendal, Pradahkalikendal, Dukuhpakis, Surabaya, '
        'East Java 60226';

    test('alamat dirapikan dan kecamatan dikenali tanpa spasi', () {
      expect(
        mapsAddressParts(place)[1],
        'Ruko No. 9 Jl. Raya Darmo Permai II No.56 Pradahkalikendal',
      );
      expect(districtFromAddress(place), ('Dukuhpakis', 'Surabaya'));
    });

    test('kecamatan dan kota dari alamat Google di kota mana pun', () {
      const cases = {
        // Bahasa Indonesia.
        'Toko Raket, Jl. Panglima Sudirman No.12, Tompokersan, Kec. Lumajang, '
            'Kabupaten Lumajang, Jawa Timur 67316': (
          'Lumajang',
          'Lumajang',
        ),
        'GOR Lila Bhuana, Jl. Melati No.1, Dangin Puri Kangin, Kec. Denpasar '
            'Utara, Kota Denpasar, Bali 80233, Indonesia': (
          'Denpasar Utara',
          'Denpasar',
        ),
        'GOR Tebet, Jl. Tebet Raya, Kec. Tebet, Kota Jakarta Selatan, Daerah '
            'Khusus Ibukota Jakarta 12810': (
          'Tebet',
          'Jakarta Selatan',
        ),
        // Bahasa Inggris.
        'Badminton Hall, Jl. Ahmad Yani 5, Citrodiwangsan, Lumajang District, '
            'Lumajang Regency, East Java 67311': (
          'Lumajang',
          'Lumajang',
        ),
        'GOR AMERTA, Jl. Kol. Sukardi III No.3, Kompleks Kenjeran, Bulak, '
            'Surabaya, East Java 60121': (
          'Bulak',
          'Surabaya',
        ),
      };
      cases.forEach(
        (text, place) => expect(districtFromAddress(text), place, reason: text),
      );
    });

    test('alamat tanpa kecamatan yang jelas tidak ditebak', () {
      expect(districtFromAddress('GOR Kertajaya'), isNull);
      expect(
        districtFromAddress(
          'GOR X, Jl. Raya Darmo 10, Surabaya, East Java 60265',
        ),
        isNull,
      );
    });

    test('urutan pencarian dari paling tepat ke paling umum', () {
      expect(mapsSearchQueries(place), [
        mapsAddressParts(place).join(', '),
        'Badminton Corner Darmo Permai, Surabaya',
        'Jalan Raya Darmo Permai II, Surabaya',
        'Pradahkalikendal, Surabaya',
        // Kecamatan selalu jadi percobaan terakhir.
        'Dukuhpakis, Surabaya',
      ]);
      expect(mapsSearchQueries(place, max: 2), [
        mapsAddressParts(place).join(', '),
        'Dukuhpakis, Surabaya',
      ]);
    });

    test('Plus Code Google di depan nama tempat dibuang', () {
      expect(
        mapsAddressParts('MQ59+Q8J Oranges Badminton, Surabaya').first,
        'Oranges Badminton',
      );
      expect(
        mapsAddressParts('MQ59 Q8J, Jl. Raya Darmo, Surabaya').first,
        'Jl. Raya Darmo',
      );
      // Nama biasa tidak tersentuh.
      expect(
        mapsAddressParts('GOR Kertajaya, Surabaya').first,
        'GOR Kertajaya',
      );
    });

    test('singkatan gelar di nama jalan dilengkapi', () {
      const gor =
          'GOR AMERTA, Jl. Kol. Sukardi III No.3, Kompleks Kenjeran, Bulak, '
          'Surabaya, East Java 60121';
      expect(mapsSearchQueries(gor), [
        mapsAddressParts(gor).join(', '),
        'GOR AMERTA, Surabaya',
        'Jalan Kolonel Sukardi III, Surabaya',
        'Jalan Kol. Sukardi III, Surabaya',
        'Kompleks Kenjeran, Surabaya',
        'Bulak, Surabaya',
      ]);
    });

    test('memakai hasil pencarian pertama yang ketemu', () async {
      final asked = <String>[];
      final found = await placeFromAddress(place, (q) async {
        asked.add(q);
        return q.startsWith('Jalan')
            ? const [
                GeoPlace(
                  latitude: -7.276,
                  longitude: 112.690,
                  label: 'Jalan Raya Darmo Permai II, Sukomanunggal',
                  district: 'Sukomanunggal',
                  area: 'Surabaya',
                ),
              ]
            : const [];
      });
      expect(asked, hasLength(3));
      expect(found!.latitude, -7.276);
      // Kecamatan dari teks Google lebih diutamakan.
      expect(found.district, 'Dukuhpakis');
      expect(found.area, 'Surabaya');
      expect(found.label, startsWith('Badminton Corner Darmo Permai, Ruko'));
    });

    test('kecamatan yang sama ditulis seperti di peta', () async {
      final found = await placeFromAddress(
        place,
        (q) async => const [
          GeoPlace(
            latitude: -7.29,
            longitude: 112.70,
            label: 'Badminton Corner',
            district: 'Dukuh Pakis',
            area: 'Surabaya',
          ),
        ],
      );
      expect(found!.district, 'Dukuh Pakis');
    });

    test('tidak ketemu sama sekali', () async {
      expect(await placeFromAddress(place, (_) async => const []), isNull);
    });
  });
}
