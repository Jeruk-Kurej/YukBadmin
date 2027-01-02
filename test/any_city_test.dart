import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/features/auth/state/auth_providers.dart';
import 'package:yukbadmin/features/competition/pages/competition_form_page.dart';
import 'package:yukbadmin/features/location/data/place_name.dart';
import 'package:yukbadmin/features/location/data/player_location.dart';
import 'package:yukbadmin/features/location/state/location_providers.dart';
import 'package:yukbadmin/features/manage/data/geocoding.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/moderation/data/moderation.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/features/pb/pages/public_members.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/shop/pages/shop_form.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

/// App ini untuk semua kota. Contohnya Lumajang, tempat salah satu penguji.
const _lumajang = PlayerLocation(
  latitude: -8.1335,
  longitude: 113.2244,
  name: 'Lumajang',
  area: 'Lumajang',
);

/// Nama yang belum lengkap: hanya dikenali layanan saran, yang menyebut
/// desanya, bukan kecamatannya.
class _OnlySuggests extends FakeGeocoding {
  const _OnlySuggests();

  static const _semeru = GeoPlace(
    latitude: -8.12,
    longitude: 113.21,
    label: 'GOR Semeru, Selokbesuki, Lumajang, Jawa Timur',
    district: 'Selokbesuki',
    area: 'Lumajang',
    name: 'GOR Semeru',
    detail: 'Selokbesuki, Lumajang, Jawa Timur',
  );

  @override
  Future<List<GeoPlace>> search(String query) async => const [];

  @override
  Future<List<GeoPlace>> suggest(
    String query, {
    (double, double)? near,
  }) async => const [_semeru];

  @override
  Future<GeoPlace?> reverse(double latitude, double longitude) async =>
      const GeoPlace(
        latitude: -8.121,
        longitude: 113.211,
        label: 'Jalan Gajah Mada, Sukodono, Lumajang',
        district: 'Sukodono',
        area: 'Lumajang',
      );
}

Pb _pb({
  String id = 'pb-tekung',
  double? latitude = -8.1772,
  double? longitude = 113.2848,
}) => Pb(
  id: id,
  name: 'PB Tekung Jaya',
  venue: 'GOR Tekung',
  district: 'Tekung',
  area: 'Lumajang',
  memberCount: 12,
  quota: 30,
  minLevel: Level.f,
  maxLevel: Level.d,
  memberTypes: const {MemberType.tetap},
  feePerSession: 15000,
  sessions: const [
    PbSession(
      weekday: 3,
      startHour: 19,
      startMinute: 0,
      endHour: 21,
      endMinute: 0,
      venue: 'GOR Tekung',
    ),
  ],
  about: '',
  rules: const [],
  manager: const PbManager(name: 'Pak Uji', whatsapp: '6281234567890'),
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

void main() {
  Future<ProviderContainer> open(
    WidgetTester tester,
    String route, {
    List<Pb>? pbs,
    PlayerLocation? from,
  }) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          pbRepositoryProvider.overrideWithValue(_Pbs(pbs ?? [_pb()])),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(playerLocationProvider.notifier).set(from);
    await tester.pumpAndSettle();
    c.read(routerProvider).go(route);
    await tester.pumpAndSettle();
    return c;
  }

  group('kartu PB', () {
    testWidgets('di Cari PB menulis kecamatan, kota, dan jaraknya', (
      tester,
    ) async {
      final c = await open(tester, '/cari');
      expect(find.textContaining(', Tekung, Lumajang'), findsOneWidget);

      c.read(playerLocationProvider.notifier).set(_lumajang);
      await tester.pumpAndSettle();
      expect(find.textContaining(', Tekung · 8,2 km'), findsOneWidget);
    });

    testWidgets('yang ringkas juga menulis jaraknya', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(body: PbListCard(pb: _pb())),
          ),
        ),
      );
      expect(find.text('Tekung, Lumajang · 12 member · Tetap'), findsOneWidget);
      ProviderScope.containerOf(tester.element(find.byType(PbListCard)))
          .read(playerLocationProvider.notifier)
          .set(_lumajang);
      await tester.pump();
      expect(
        find.text('Tekung, Lumajang · 8,2 km · 12 member · Tetap'),
        findsOneWidget,
      );
    });
  });

  testWidgets('Detail PB: alamat, jarak, dan Google Maps memakai kotanya '
      'sendiri', (tester) async {
    final launched = <String>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launch') {
        launched.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await open(tester, '/pb/pb-tekung', from: _lumajang);

    final maps = find.text('Google Maps');
    await tester.ensureVisible(maps);
    await tester.pumpAndSettle();
    expect(find.text('GOR Tekung, Tekung, Lumajang · 8,2 km'), findsWidgets);
    await tester.tap(maps);
    await tester.pump();
    expect(
      Uri.parse(launched.single).queryParameters['query'],
      'GOR Tekung, Tekung, Lumajang',
    );
  });

  group('peta PB', () {
    MapCamera camera(WidgetTester tester) => MapCamera.of(
      tester.element(
        find
            .descendant(
              of: find.byType(FlutterMap),
              matching: find.byType(MarkerLayer),
            )
            .first,
      ),
    );

    testWidgets('PB belum bertitik: seluruh Indonesia, bukan satu kota', (
      tester,
    ) async {
      await open(
        tester,
        '/cari/peta',
        pbs: [_pb(latitude: null, longitude: null)],
      );
      final view = camera(tester);
      expect(view.zoom, lessThan(6));
      expect(view.center.longitude, closeTo(118, 3));
    });

    testWidgets('lokasi pemain ditandai, dan PB terdekat langsung terlihat', (
      tester,
    ) async {
      final makassar = _pb(id: 'makassar', latitude: -5.14, longitude: 119.42);
      await open(tester, '/cari/peta', pbs: [makassar, _pb()], from: _lumajang);
      final bounds = camera(tester).visibleBounds;
      expect(bounds.contains(_lumajang.point), isTrue);
      expect(find.bySemanticsLabel('Lokasimu'), findsOneWidget);
      // Bukan sejauh Makassar, supaya yang dekat masih bisa dibedakan.
      expect(camera(tester).zoom, greaterThan(9));

      // Semuanya tetap bisa dilihat sekaligus.
      await tester.tap(find.byTooltip('Tampilkan semua PB'));
      await tester.pumpAndSettle();
      expect(
        camera(tester).visibleBounds.contains(
          PlayerLocation(
            latitude: makassar.latitude!,
            longitude: makassar.longitude!,
            name: '',
            area: '',
          ).point,
        ),
        isTrue,
      );
    });
  });

  group('formulir', () {
    PbLocation at(String district, String area, {String label = ''}) =>
        PbLocation(
          latitude: -8.1,
          longitude: 113.2,
          district: district,
          area: area,
          label: label,
        );

    testWidgets('nama yang belum lengkap dipilih dari sarannya', (
      tester,
    ) async {
      PbLocation? chosen;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mapTilesEnabledProvider.overrideWithValue(false),
            geocodingProvider.overrideWithValue(const _OnlySuggests()),
          ],
          child: MaterialApp(
            theme: buildYbTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: StatefulBuilder(
                  builder: (context, setState) => LocationField(
                    value: chosen,
                    onChanged: (v) => setState(() => chosen = v),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'gor semer');
      await tester.tap(find.byTooltip('Cari lokasi'));
      await tester.pumpAndSettle();
      // Baru saran, jadi pengurus yang memastikan walau hanya satu.
      expect(chosen, isNull);
      await tester.tap(find.text('GOR Semeru'));
      await tester.pumpAndSettle();
      expect(chosen!.name, 'GOR Semeru');
      expect((chosen!.district, chosen!.area), ('Sukodono', 'Lumajang'));
      expect((chosen!.latitude, chosen!.longitude), (-8.12, 113.21));
    });

    test('kota lomba dari lokasinya', () {
      expect(cityOf(at('Tekung', 'Lumajang')), 'Lumajang');
      expect(cityOf(at('Tebet', 'Jakarta Selatan')), 'Jakarta Selatan');
      expect(cityOf(at('', '', label: 'GOR X, Malang')), 'Malang');
    });

    test('toko menyimpan kecamatan dan kotanya', () {
      expect(shopDistrict(at('Tekung', 'Lumajang')), 'Tekung, Lumajang');
      // Toko lama: yang tersimpan hanya satu nama.
      expect(shopDistrict(at('Sukolilo', '')), 'Sukolilo');
    });
  });

  test('nama tempat yang sangat panjang tetap muat di server', () {
    final long = 'Kelurahan ${'Panjang ' * 8}'.trim();
    expect(placeLabel(long, 'Lumajang'), 'Lumajang');
    expect(placeLabel(long, '').length, lessThanOrEqualTo(60));
  });

  test('data lama dari server ditulis sebagai nama kotanya', () {
    expect(
      publicMemberFromRow({'name': 'Budi', 'area': 'Surabaya Timur'}).summary,
      'Surabaya',
    );
    expect(profileToPreferences({'area': 'Surabaya Timur'}).area, 'Surabaya');
    expect(profileToPreferences({'area': null}).area, isNull);
    final admin = AdminPb.fromRow({
      'id': 'a',
      'name': 'PB A',
      'venue': 'GOR A',
      'district': 'Bulak',
      'area': 'Surabaya Utara',
      'manager_name': 'Uji',
      'manager_whatsapp': '',
      'member_count': 3,
    });
    expect(admin.area, 'Surabaya');
  });
}
