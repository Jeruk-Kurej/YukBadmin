import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/location/data/location_search.dart';
import 'package:yukbadmin/features/location/data/place_name.dart';
import 'package:yukbadmin/features/location/data/player_location.dart';
import 'package:yukbadmin/features/location/state/location_providers.dart';
import 'package:yukbadmin/features/manage/data/geocoding.dart';
import 'package:yukbadmin/features/pb/data/pb_codec.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

const _mulyorejo = PlayerLocation(
  latitude: -7.2658,
  longitude: 112.7881,
  name: 'Mulyorejo',
  area: 'Mulyorejo, Surabaya',
);
const _lumajang = PlayerLocation(
  latitude: -8.1333,
  longitude: 113.2167,
  name: 'Lumajang',
  area: 'Lumajang',
);

Pb _pb(
  String id, {
  double? latitude,
  double? longitude,
  Level min = Level.f,
  Level max = Level.s,
  String? name,
  String? venue,
  String district = 'Uji',
  String area = 'Surabaya',
}) => Pb(
  id: id,
  name: name ?? 'PB $id',
  venue: venue ?? 'GOR $id',
  district: district,
  area: area,
  memberCount: 0,
  quota: 30,
  minLevel: min,
  maxLevel: max,
  memberTypes: const {MemberType.tetap},
  feePerSession: 30000,
  sessions: const [
    PbSession(
      weekday: 3,
      startHour: 19,
      startMinute: 0,
      endHour: 21,
      endMinute: 0,
      venue: 'GOR',
    ),
  ],
  about: '',
  rules: const [],
  manager: const PbManager(name: 'Uji', whatsapp: '628123456789'),
  openForNewMembers: true,
  artSeed: 0,
  latitude: latitude,
  longitude: longitude,
);

class _Pbs implements PbRepository {
  const _Pbs(this.list);

  final List<Pb> list;

  @override
  Future<List<Pb>> fetchAll() async => list;
}

Future<ProviderContainer> _container(
  List<Pb> pbs, {
  Map<String, String>? cache,
}) async {
  final c = ProviderContainer(
    overrides: [
      pbRepositoryProvider.overrideWithValue(_Pbs(pbs)),
      if (cache != null)
        localStoreProvider.overrideWithValue(MemoryLocalStore(cache)),
    ],
  );
  addTearDown(c.dispose);
  c.listen(filteredPbProvider, (_, _) {});
  await c.read(pbListProvider.future);
  return c;
}

List<String> _ids(ProviderContainer c) => [
  for (final pb in c.read(filteredPbProvider).value!) pb.id,
];

void main() {
  group('jarak', () {
    test('garis lurus dua titik di permukaan bumi', () {
      // Lumajang ke Mulyorejo kira-kira 107 km.
      expect(
        distanceKm(-8.1333, 113.2167, -7.2658, 112.7881),
        closeTo(107.5, 1),
      );
      expect(distanceKm(-7.2, 112.7, -7.2, 112.7), 0);
    });

    test('ditulis singkat, dan tidak seolah tepat sampai meter', () {
      expect(formatKm(0), '< 1 km');
      expect(formatKm(0.94), '< 1 km');
      expect(formatKm(1.14), '1,1 km');
      expect(formatKm(9.96), '10 km');
      expect(formatKm(11.7), '12 km');
      expect(formatKm(1234.4), '1.234 km');
    });

    test('PB tanpa titik di peta tidak punya jarak', () {
      expect(_mulyorejo.kmToPb(_pb('a')), isNull);
      expect(
        _mulyorejo.kmToPb(_pb('a', latitude: -7.2658, longitude: 112.7881)),
        0,
      );
    });
  });

  group('nama tempat', () {
    test('kecamatan dan kota, tanpa mengulang nama yang sama', () {
      expect(placeLabel('Mulyorejo', 'Surabaya'), 'Mulyorejo, Surabaya');
      expect(placeLabel('Lumajang', 'Lumajang'), 'Lumajang');
      expect(placeLabel('', 'Lumajang'), 'Lumajang');
      expect(placeLabel('Tekung', ''), 'Tekung');
    });

    test('wilayah Surabaya dari data lama ditulis sebagai kotanya', () {
      expect(cityName('Surabaya Timur'), 'Surabaya');
      expect(cityName('Surabaya Pusat'), 'Surabaya');
      expect(cityName('Surabaya'), 'Surabaya');
      // Ini memang nama kota.
      expect(cityName('Jakarta Selatan'), 'Jakarta Selatan');
      expect(cityName('Lumajang'), 'Lumajang');
    });

    test('PB lama di HP dan di server ikut dirapikan', () {
      final saved = {...pbToJson(_pb('a')), 'area': 'Surabaya Timur'};
      expect(pbFromJson(saved).area, 'Surabaya');
    });
  });

  group('tempat yang dipilih', () {
    GeoPlace place(String name, String district, String area) => GeoPlace(
      latitude: -7.25,
      longitude: 112.75,
      label: '$name, $area',
      district: district,
      area: area,
      name: name,
    );

    test('kota: tidak ditulis kecamatan di tengah kotanya', () {
      expect(
        locationOf(place('Surabaya', 'Genteng', 'Surabaya')).area,
        'Surabaya',
      );
      expect(
        locationOf(place('Kota Malang', 'Klojen', 'Malang')).area,
        'Malang',
      );
    });

    test('selain kota: kecamatan dan kotanya', () {
      final mall = locationOf(
        place('Tunjungan Plaza', 'Tegalsari', 'Surabaya'),
      );
      expect(
        (mall.name, mall.area),
        ('Tunjungan Plaza', 'Tegalsari, Surabaya'),
      );
      final tekung = locationOf(place('Tekung', 'Tekung', 'Lumajang'));
      expect(tekung.area, 'Tekung, Lumajang');
    });

    test('yang tidak bernama memakai bagian depan alamatnya', () {
      GeoPlace link(String label) => GeoPlace(
        latitude: -6.23,
        longitude: 106.85,
        label: label,
        district: 'Tebet',
        area: 'Jakarta Selatan',
        name: '',
      );
      expect(
        locationOf(link('Jalan Tebet Raya, Tebet, Jakarta Selatan')).name,
        'Jalan Tebet Raya',
      );
      expect(locationOf(link('')).name, 'Tebet, Jakarta Selatan');
    });

    test('tempat main PB dicari dari nama GOR atau nama PB-nya', () {
      Pb club(String name, String venue, {double? latitude = -8.17}) => _pb(
        name,
        name: name,
        venue: venue,
        district: 'Tekung',
        area: 'Lumajang',
        latitude: latitude,
        longitude: 113.28,
      );
      final pbs = [
        club('PB Garuda', 'GOR Tekung'),
        club('PB Elang', 'GOR Tekung'),
        club('PB Garuda Muda', 'GOR Merdeka'),
        club('PB Garuda Tua', 'GOR Lama', latitude: null),
      ];
      List<(String, String)> find(String q) => [
        for (final c in clubPlaces(pbs, q)) (c.location.name, c.detail),
      ];
      // GOR yang dipakai dua PB cukup sekali.
      expect(find('gor tek'), [('GOR Tekung', 'PB Garuda · Tekung, Lumajang')]);
      // PB tanpa titik di peta tidak bisa dipilih.
      expect(find('garuda'), [
        ('PB Garuda', 'GOR Tekung · Tekung, Lumajang'),
        ('PB Garuda Muda', 'GOR Merdeka · Tekung, Lumajang'),
      ]);
      expect(find('tidak ada'), isEmpty);
      // Dicocokkan dari awal kata: ada huruf "r" di "GOR Merdeka", tapi tidak
      // ada kata yang berawalan "r".
      expect(find('gor r'), isEmpty);
    });
  });

  group('urutan Cari PB', () {
    final dekat = _pb('dekat', latitude: -7.27, longitude: 112.79);
    final sedang = _pb('sedang', latitude: -7.35, longitude: 112.72);
    final jauh = _pb('jauh', latitude: -8.13, longitude: 113.22);

    test('terdekat dulu, dari kota mana pun', () async {
      final c = await _container([jauh, sedang, dekat]);
      c.read(playerLocationProvider.notifier).set(_mulyorejo);
      expect(_ids(c), ['dekat', 'sedang', 'jauh']);

      c.read(playerLocationProvider.notifier).set(_lumajang);
      expect(_ids(c), ['jauh', 'sedang', 'dekat']);
    });

    test('PB jauh yang levelnya cocok tidak melompati PB dekat', () async {
      final mahir = _pb(
        'mahir',
        latitude: -7.27,
        longitude: 112.79,
        min: Level.b,
      );
      final c = await _container([jauh, mahir]);
      c
          .read(preferencesProvider.notifier)
          .save(const PlayerPreferences(level: Level.f, weekdays: {3}));
      c.read(playerLocationProvider.notifier).set(_mulyorejo);
      expect(_ids(c), ['mahir', 'jauh']);
    });

    test('jarak yang tertulis sama: yang paling cocok dulu', () async {
      final mahir = _pb(
        'mahir',
        latitude: -7.27,
        longitude: 112.79,
        min: Level.b,
      );
      final c = await _container([mahir, dekat]);
      c
          .read(preferencesProvider.notifier)
          .save(const PlayerPreferences(level: Level.f));
      c.read(playerLocationProvider.notifier).set(_mulyorejo);
      expect(_ids(c), ['dekat', 'mahir']);
    });

    test('PB tanpa titik di peta ditaruh paling akhir', () async {
      final c = await _container([_pb('tanpa'), jauh, dekat]);
      c.read(playerLocationProvider.notifier).set(_mulyorejo);
      expect(_ids(c), ['dekat', 'jauh', 'tanpa']);
    });

    test('tanpa lokasi: yang cocok level dan harinya dulu, dan kotanya '
        'tidak ikut dihitung', () async {
      final mahir = _pb('mahir', min: Level.b);
      final malang = _pb('malang', area: 'Malang');
      final c = await _container([mahir, _pb('surabaya'), malang]);
      c
          .read(preferencesProvider.notifier)
          .save(const PlayerPreferences(level: Level.f));
      expect(_ids(c), ['surabaya', 'malang', 'mahir']);
    });
  });

  group('filter jarak', () {
    final dekat = _pb('dekat', latitude: -7.27, longitude: 112.79);
    final sedang = _pb('sedang', latitude: -7.35, longitude: 112.72);
    final jauh = _pb('jauh', latitude: -8.13, longitude: 113.22);

    test('hanya PB dalam jaraknya, dan dihitung sebagai satu filter', () async {
      final c = await _container([jauh, sedang, dekat, _pb('tanpa')]);
      c.read(playerLocationProvider.notifier).set(_mulyorejo);
      const filter = PbFilter(maxKm: 5);
      expect(filter.activeCount, 1);
      c.read(filterProvider.notifier).set(filter);
      expect(_ids(c), ['dekat']);
      c.read(filterProvider.notifier).set(const PbFilter(maxKm: 25));
      expect(_ids(c), ['dekat', 'sedang']);
    });

    test('tanpa lokasi, filter jarak tidak menyembunyikan apa pun', () async {
      final c = await _container([jauh, dekat]);
      c.read(filterProvider.notifier).set(const PbFilter(maxKm: 5));
      expect(_ids(c), hasLength(2));
    });

    test('pilihan yang belum ada PB-nya tidak ditawarkan', () {
      expect(kmChoices([dekat, sedang, jauh], _mulyorejo), [5, 10, 25]);
      expect(kmChoices([sedang, jauh], _mulyorejo), [25]);
      expect(kmChoices([dekat, sedang], _lumajang), isEmpty);
      expect(kmChoices([_pb('tanpa')], _mulyorejo), isEmpty);
    });

    test('lokasi diganti: filter jaraknya ikut dilepas', () async {
      final c = await _container([jauh, dekat]);
      c.read(playerLocationProvider.notifier).set(_mulyorejo);
      c
          .read(filterProvider.notifier)
          .set(const PbFilter(maxKm: 5, levels: {Level.f}));
      c.read(playerLocationProvider.notifier).set(_lumajang);
      expect(c.read(filterProvider).maxKm, isNull);
      expect(c.read(filterProvider).levels, {Level.f});
      expect(_ids(c), ['jauh', 'dekat']);
    });
  });

  group('lokasi tersimpan di HP', () {
    test('tetap ada setelah app ditutup', () async {
      final store = MemoryLocalStore();
      ProviderContainer open() => ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      final first = open();
      first.read(playerLocationProvider.notifier).set(_lumajang);
      first.read(recentLocationsProvider.notifier).add(_lumajang);
      first.dispose();

      final second = open();
      addTearDown(second.dispose);
      expect(second.read(playerLocationProvider), _lumajang);
      expect(second.read(recentLocationsProvider), [_lumajang]);
    });

    test('lokasi tamu ikut ke akunnya setelah masuk, lalu tidak tertinggal '
        'untuk orang lain di HP itu', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      c.listen(playerLocationProvider, (_, _) {});
      c.read(playerLocationProvider.notifier).set(_lumajang);
      c.read(sessionProvider.notifier).signInDemo();
      expect(c.read(playerLocationProvider), _lumajang);
      c.read(sessionProvider.notifier).signOut();
      expect(c.read(playerLocationProvider), isNull);
    });

    test('dibuang bersama data akun yang dihapus', () {
      expect(CacheKeys.perAccount, contains(CacheKeys.location));
      expect(CacheKeys.perAccount, contains(CacheKeys.recentLocations));
    });

    test('lima terakhir, tanpa kembar, yang terbaru di atas', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final recent = c.read(recentLocationsProvider.notifier);
      PlayerLocation at(int i) => PlayerLocation(
        latitude: -7.0 - i,
        longitude: 112,
        name: 'Tempat $i',
        area: 'Kota $i',
      );
      for (var i = 0; i < 7; i++) {
        recent.add(at(i));
      }
      recent.add(at(4));
      expect(
        [for (final l in c.read(recentLocationsProvider)) l.name],
        ['Tempat 4', 'Tempat 6', 'Tempat 5', 'Tempat 3', 'Tempat 2'],
      );
    });
  });

  group('preferensi', () {
    test('area kosong selama belum diisi, bukan kota tertentu', () {
      expect(const PlayerPreferences().area, isNull);
      final back = preferencesFromJson(
        preferencesToJson(const PlayerPreferences(level: Level.d)),
      );
      expect(back.area, isNull);
      expect(back.level, Level.d);
    });

    test('area lama tetap terbaca, sebagai nama kotanya', () {
      final back = preferencesFromJson({
        'level': 'd',
        'area': 'Surabaya Timur',
        'weekdays': [3],
      });
      expect(back.area, 'Surabaya');
    });
  });
}
