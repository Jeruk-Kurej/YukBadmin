import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/location/data/location_search.dart';
import 'package:yukbadmin/features/location/data/player_location.dart';
import 'package:yukbadmin/features/location/data/venue_search.dart';
import 'package:yukbadmin/features/location/state/location_providers.dart';
import 'package:yukbadmin/features/manage/data/geocoding.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/pb/state/providers.dart'
    show mapTilesEnabledProvider;

import 'test_helpers.dart';

/// Peta yang hanya mengenal [places] untuk tiap kata kunci.
class _Map extends FakeGeocoding {
  _Map(this.places);

  final Map<String, List<GeoPlace>> places;
  final asked = <String>[];
  final failing = <String>{};
  (double, double)? near;

  @override
  Future<List<GeoPlace>> search(String query) async => const [];

  @override
  Future<List<GeoPlace>> suggest(String query, {(double, double)? near}) async {
    asked.add(query);
    this.near = near;
    if (failing.contains(query)) throw Exception('sedang ramai');
    return places[query] ?? const [];
  }
}

GeoPlace _at(double latitude, double longitude, String name, String detail) =>
    GeoPlace(
      latitude: latitude,
      longitude: longitude,
      label: '$name, $detail',
      district: '',
      area: '',
      name: name,
      detail: detail,
    );

// Jawaban OpenStreetMap yang sebenarnya untuk "GOR Amerta".
final _bali = _at(-8.24, 115.09, 'Warung Amerta Sari', 'Gobleg, Banjar, Bali');
final _gedung = _at(
  -7.2682,
  112.7845,
  'Gedung Amerta',
  'Mulyorejo, Surabaya, Jawa Timur',
);
final _homes = _at(
  -7.3163,
  112.7976,
  'Amerta Residence',
  'Wonorejo, Surabaya, Jawa Timur',
);

const _surabaya = (-7.3, 112.7);

void main() {
  test('nama intinya: kata umum tempat main dibuang', () {
    expect(venueCore('GOR Amerta'), 'Amerta');
    expect(venueCore('gor bulutangkis  sudirman'), 'sudirman');
    expect(venueCore('Lapangan Badminton Pak Budi'), 'Pak Budi');
    expect(venueCore('Amerta Sport Center'), 'Amerta');
    // Tidak ada yang dibuang, atau tinggal kata umumnya.
    expect(venueCore('Kampus C'), isNull);
    expect(venueCore('GOR'), isNull);
    expect(venueCore('GOR UB'), isNull);
    expect(venueCore('Sport Center'), isNull);
  });

  group('mencari tempat main', () {
    Future<List<String>> find(
      _Map map,
      String query, {
      bool here = true,
    }) async => [
      for (final p in await map.findVenue(query, near: here ? _surabaya : null))
        placeName(p),
    ];

    test('GOR yang di peta disebut gedung tetap ketemu, dan yang di sekitar '
        'pemain di atas', () async {
      final map = _Map({
        'GOR Amerta': [_bali],
        'Gedung Amerta': [_gedung],
        'Amerta': [_homes, _gedung],
      });
      expect(await find(map, 'GOR Amerta'), [
        'Gedung Amerta',
        'Amerta Residence',
        'Warung Amerta Sari',
      ]);
      expect(map.asked, ['GOR Amerta', 'Gedung Amerta', 'Amerta']);
    });

    test('belum ada lokasi: gedungnya tetap di atas warung', () async {
      final map = _Map({
        'GOR Amerta': [_bali],
        'Gedung Amerta': [_gedung],
      });
      expect(
        (await find(map, 'GOR Amerta', here: false)).first,
        'Gedung Amerta',
      );
    });

    test(
      'GOR-nya langsung ketemu di dekat sini: tidak bertanya lagi',
      () async {
        final near = _at(
          -7.29,
          112.76,
          'GOR Bulutangkis Sudirman',
          'Manyar Sabrangan, Surabaya',
        );
        final map = _Map({
          'GOR Sudirman': [near],
        });
        expect(await find(map, 'GOR Sudirman'), ['GOR Bulutangkis Sudirman']);
        expect(map.asked, ['GOR Sudirman']);
      },
    );

    test('yang di kota lain mengalah dari yang dekat', () async {
      final far = _at(-7.12, 110.42, 'GOR Sudirman', 'Beringin, Semarang');
      final near = _at(-7.29, 112.76, 'GOR Bulutangkis Sudirman', 'Surabaya');
      final map = _Map({
        'GOR Sudirman': [far, near],
      });
      expect(await find(map, 'GOR Sudirman'), [
        'GOR Bulutangkis Sudirman',
        'GOR Sudirman',
      ]);
    });

    test('yang tidak menyebut namanya sama sekali tidak ikut', () async {
      final guitar = _at(-6.98, 106.72, 'Kerajaan Gitar', 'Gondrong, Jakarta');
      final street = _at(-7.28, 112.76, 'Jalan Kertajaya', 'Gubeng, Surabaya');
      final map = _Map({
        'GOR Kertajaya': [guitar],
        'Kertajaya': [street],
      });
      expect(await find(map, 'GOR Kertajaya'), ['Jalan Kertajaya']);
    });

    test('salah ketik: tebakan petanya tetap ditampilkan', () async {
      final guess = _at(-7.29, 112.76, 'GOR Sudirman', 'Surabaya');
      final map = _Map({
        'GOR Sudriman': [guess],
      });
      expect(await find(map, 'GOR Sudriman'), ['GOR Sudirman']);
    });

    test('percobaan kedua gagal: yang sudah ada tetap dipakai', () async {
      final map = _Map({
        'GOR Amerta': [_bali],
        'Amerta': [_homes],
      })..failing.add('Gedung Amerta');
      expect(await find(map, 'GOR Amerta'), [
        'Amerta Residence',
        'Warung Amerta Sari',
      ]);
    });

    test('tanpa internet: galatnya diteruskan', () async {
      final map = _Map({})..failing.add('GOR Amerta');
      expect(() => map.findVenue('GOR Amerta'), throwsException);
    });

    test('nama biasa dicari sekali', () async {
      final map = _Map({
        'Kampus C': [_homes],
      });
      await find(map, 'Kampus C');
      expect(map.asked, ['Kampus C']);
    });
  });

  group('di formulir PB, toko, dan lomba', () {
    late _Map map;
    PbLocation? chosen;

    Future<void> open(WidgetTester tester, {PlayerLocation? from}) async {
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      chosen = null;
      final c = ProviderContainer(
        overrides: [
          geocodingProvider.overrideWithValue(map),
          mapTilesEnabledProvider.overrideWithValue(false),
        ],
      );
      addTearDown(c.dispose);
      c.read(playerLocationProvider.notifier).set(from);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: buildYbTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: LocationField(value: null, onChanged: (v) => chosen = v),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> look(WidgetTester tester, String query) async {
      await tester.enterText(find.byType(TextField), query);
      await tester.tap(find.byTooltip('Cari lokasi'));
      await tester.pumpAndSettle();
    }

    testWidgets('dicari di sekitar pengurusnya', (tester) async {
      map = _Map({
        'GOR Amerta': [_bali],
        'Gedung Amerta': [_gedung],
      });
      await open(
        tester,
        from: const PlayerLocation(
          latitude: -7.2658,
          longitude: 112.7881,
          name: 'Kampus C',
          area: 'Mulyorejo, Surabaya',
        ),
      );
      await look(tester, 'GOR Amerta');
      expect(map.near, (-7.3, 112.8));
      expect(find.widgetWithText(YbListRow, 'Gedung Amerta'), findsOneWidget);
      // Kalau yang benar tidak ada di daftarnya, ada jalan lain.
      expect(find.textContaining('Google Maps'), findsWidgets);
    });

    testWidgets('GOR yang dipakai PB lain bisa langsung dipilih', (
      tester,
    ) async {
      map = _Map({});
      await open(tester);
      await look(tester, 'gor kertaj');
      final row = find.widgetWithText(YbListRow, 'GOR Kertajaya');
      expect(row, findsOneWidget);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(chosen!.name, 'GOR Kertajaya');
      expect(chosen!.district, 'Gubeng');
      expect(chosen!.area, 'Surabaya');
      expect(chosen!.hasPoint, isTrue);
    });
  });
}
