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

  group('kecamatan dan wilayah', () {
    test('kecamatan Surabaya ke wilayahnya', () {
      expect(surabayaAreaFor('Gubeng'), 'Surabaya Timur');
      expect(surabayaAreaFor('Kecamatan Wonokromo'), 'Surabaya Selatan');
      expect(surabayaAreaFor('tegalsari'), 'Surabaya Pusat');
      expect(surabayaAreaFor('Sidoarjo'), isNull);
    });

    test('alamat Nominatim di Surabaya', () {
      expect(
        districtAndArea({
          'village': 'Airlangga',
          'city_district': 'Gubeng',
          'city': 'Surabaya',
        }),
        ('Gubeng', 'Surabaya Timur'),
      );
    });

    test('alamat di luar Surabaya memakai nama kota', () {
      expect(
        districtAndArea({
          'city_district': 'Waru',
          'county': 'Kabupaten Sidoarjo',
        }),
        ('Waru', 'Sidoarjo'),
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
      expect(districtFromAddress(place), ('Dukuh Pakis', 'Surabaya Selatan'));
      expect(surabayaAreaFor('Dukuhpakis'), 'Surabaya Selatan');
    });

    test('urutan pencarian dari paling tepat ke paling umum', () {
      expect(mapsSearchQueries(place), [
        mapsAddressParts(place).join(', '),
        'Badminton Corner Darmo Permai, Surabaya',
        'Jalan Raya Darmo Permai II, Surabaya',
        'Pradahkalikendal, Surabaya',
        // Kecamatan selalu jadi percobaan terakhir.
        'Dukuh Pakis, Surabaya',
      ]);
      expect(mapsSearchQueries(place, max: 2), [
        mapsAddressParts(place).join(', '),
        'Dukuh Pakis, Surabaya',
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
      expect(districtFromAddress(gor), ('Bulak', 'Surabaya Utara'));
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
                  area: 'Surabaya Barat',
                ),
              ]
            : const [];
      });
      expect(asked, hasLength(3));
      expect(found!.latitude, -7.276);
      // Kecamatan dari teks Google lebih diutamakan.
      expect(found.district, 'Dukuh Pakis');
      expect(found.area, 'Surabaya Selatan');
      expect(found.label, startsWith('Badminton Corner Darmo Permai, Ruko'));
    });

    test('tidak ketemu sama sekali', () async {
      expect(await placeFromAddress(place, (_) async => const []), isNull);
    });
  });
}
