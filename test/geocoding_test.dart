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
}
