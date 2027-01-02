import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/auth/state/auth_providers.dart';
import 'package:yukbadmin/features/location/data/device_location.dart';
import 'package:yukbadmin/features/location/data/player_location.dart';
import 'package:yukbadmin/features/location/state/location_providers.dart';
import 'package:yukbadmin/features/manage/data/geocoding.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

const _mulyorejo = PlayerLocation(
  latitude: -7.2658,
  longitude: 112.7881,
  name: 'Kampus C',
  area: 'Mulyorejo, Surabaya',
);
const _ciputra = GeoPlace(
  latitude: -7.2858,
  longitude: 112.6317,
  label: 'Universitas Ciputra, Made, Surabaya, Jawa Timur',
  district: 'Made',
  area: 'Surabaya',
  name: 'Universitas Ciputra',
  detail: 'Made, Surabaya, Jawa Timur',
);

/// Alamat di titik [_ciputra]. Saran pencarian menyebut kelurahannya.
const _sambikerep = GeoPlace(
  latitude: -7.2858,
  longitude: 112.6317,
  label: 'Jalan Citra Raya Niaga, Sambikerep, Surabaya',
  district: 'Sambikerep',
  area: 'Surabaya',
);

/// Pencarian yang jawabannya diatur tes.
class _Geo extends FakeGeocoding {
  _Geo(this.answer);

  Future<List<GeoPlace>> Function(String query) answer;
  final asked = <String>[];

  /// Titik yang ditanyakan alamatnya.
  final reversed = <(double, double)>[];
  bool offline = false;

  @override
  Future<List<GeoPlace>> suggest(String query, {(double, double)? near}) {
    asked.add(query);
    return answer(query);
  }

  @override
  Future<List<GeoPlace>> search(String query) async => const [];

  @override
  Future<GeoPlace?> reverse(double latitude, double longitude) async {
    reversed.add((latitude, longitude));
    if (offline) throw Exception('tidak ada internet');
    return latitude == _ciputra.latitude ? _sambikerep : FakeGeocoding.place;
  }
}

void main() {
  late FakeDeviceLocation device;
  late _Geo geo;

  setUp(() {
    device = FakeDeviceLocation();
    geo = _Geo((_) async => const [_ciputra]);
  });

  Future<ProviderContainer> open(
    WidgetTester tester, {
    String route = '/cari',
    PlayerLocation? from,
    List<PlayerLocation> recent = const [],
    Size size = const Size(390, 1400),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          geocodingProvider.overrideWithValue(geo),
          deviceLocationProvider.overrideWithValue(device),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(playerLocationProvider.notifier).set(from);
    for (final l in recent.reversed) {
      c.read(recentLocationsProvider.notifier).add(l);
    }
    await tester.pumpAndSettle();
    c.read(routerProvider).go(route);
    await tester.pumpAndSettle();
    return c;
  }

  Future<ProviderContainer> openPage(
    WidgetTester tester, {
    PlayerLocation? from,
    List<PlayerLocation> recent = const [],
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    final c = await open(
      tester,
      from: from,
      recent: recent,
      size: size,
      textScale: textScale,
    );
    unawaited(c.read(routerProvider).push('/lokasi'));
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).last, text);
    // Dicari setelah berhenti mengetik sebentar.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  }

  /// Halaman teratas.
  String at(ProviderContainer c) => c
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .last
      .matchedLocation;

  /// Tempat asal urutannya, di samping "7 PB terdekat".
  Finder nearLink(String place) => find.widgetWithText(TextButton, place);

  Finder rowIcon(IconData icon) =>
      find.descendant(of: find.byType(YbListRow), matching: find.byIcon(icon));

  group('dari Cari PB', () {
    testWidgets('belum ada lokasi: diajak mengisi, lalu urut dari yang '
        'terdekat', (tester) async {
      final c = await open(tester);
      expect(find.textContaining('PB terdekat'), findsNothing);
      await tester.tap(find.text('Cari yang terdekat'));
      await tester.pumpAndSettle();
      expect(find.text('Pilih lokasi'), findsOneWidget);

      await tester.tap(find.text('Lokasi saat ini'));
      await tester.pumpAndSettle();
      expect(at(c), '/cari');
      expect(find.text('Cari yang terdekat'), findsNothing);
      expect(find.textContaining('PB terdekat'), findsOneWidget);
      expect(nearLink('Gubeng, Surabaya'), findsOneWidget);
      // PB Smash Surabaya bermain di Gubeng.
      expect(
        tester.widget<PbPhotoCard>(find.byType(PbPhotoCard).first).pb.district,
        'Gubeng',
      );
      expect(find.text('GOR Kertajaya, Gubeng · < 1 km'), findsOneWidget);
    });

    testWidgets('lokasinya bisa diganti dari sana', (tester) async {
      final c = await open(tester, from: _mulyorejo);
      await tester.tap(nearLink(_mulyorejo.name));
      await tester.pumpAndSettle();
      await type(tester, 'univ ciput');
      await tester.tap(find.text('Universitas Ciputra'));
      await tester.pumpAndSettle();
      expect(at(c), '/cari');
      // Yang tertulis nama tempat yang baru dipilih, bukan kecamatannya.
      expect(nearLink('Universitas Ciputra'), findsOneWidget);
    });

    testWidgets('nama tempat yang panjang paling banyak dua baris', (
      tester,
    ) async {
      const long = PlayerLocation(
        latitude: -7.2858,
        longitude: 112.6317,
        name:
            'Gedung Olahraga Serbaguna Universitas Islam Negeri Sunan Ampel '
            'Kampus Gunung Anyar',
        area: 'Gunung Anyar, Surabaya',
      );
      await open(
        tester,
        from: long,
        size: const Size(320, 640),
        textScale: 1.3,
      );
      // Sama tinggi dengan dua baris huruf 13.
      final line = tester.getSize(find.text('Pemula ke atlet')).height;
      expect(
        tester.getSize(find.text(long.name)).height,
        moreOrLessEquals(line * 2, epsilon: 2),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('mengetik nama tempat', () {
    testWidgets('nama yang belum lengkap sudah memberi saran', (tester) async {
      final c = await openPage(tester);
      await type(tester, 'univ ciput');
      expect(geo.asked, ['univ ciput']);
      expect(find.text('Made, Surabaya, Jawa Timur'), findsOneWidget);
      expect(find.textContaining('OpenStreetMap'), findsNothing);
      // Pilihan lain disembunyikan selama mencari.
      expect(find.text('Lokasi saat ini'), findsNothing);

      await tester.tap(find.text('Universitas Ciputra'));
      await tester.pumpAndSettle();
      // Kecamatannya dibaca dari titiknya, bukan dari sarannya.
      expect(c.read(playerLocationProvider)!.area, 'Sambikerep, Surabaya');
      expect(
        [for (final l in c.read(recentLocationsProvider)) l.name],
        ['Universitas Ciputra'],
      );
    });

    testWidgets('alamat titiknya gagal dibaca: memakai alamat sarannya', (
      tester,
    ) async {
      geo.offline = true;
      final c = await openPage(tester);
      await type(tester, 'univ ciput');
      await tester.tap(find.text('Universitas Ciputra'));
      await tester.pumpAndSettle();
      expect(c.read(playerLocationProvider)!.area, 'Made, Surabaya');
    });

    testWidgets('GOR tempat main PB ketemu walau tidak ada di peta', (
      tester,
    ) async {
      geo.answer = (_) async => const [];
      final c = await openPage(tester);
      await type(tester, 'kertaj');
      final row = find.widgetWithText(YbListRow, 'GOR Kertajaya');
      expect(row, findsOneWidget);
      expect(
        find.descendant(
          of: row,
          matching: find.text('PB Smash Surabaya · Gubeng, Surabaya'),
        ),
        findsOneWidget,
      );
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(c.read(playerLocationProvider)!.area, 'Gubeng, Surabaya');
    });

    testWidgets('GOR yang ada di keduanya cukup muncul sekali', (tester) async {
      final smash = (await const SeedPbRepository().fetchAll()).firstWhere(
        (pb) => pb.venue == 'GOR Kertajaya',
      );
      GeoPlace gor(double latitude, String detail) => GeoPlace(
        latitude: latitude,
        longitude: smash.longitude!,
        label: 'GOR Kertajaya, $detail',
        district: '',
        area: detail,
        name: 'GOR Kertajaya',
        detail: detail,
      );
      geo.answer = (_) async => [
        gor(smash.latitude! + 0.002, 'Surabaya'),
        // Namanya sama, tapi di kota lain.
        gor(-6.9, 'Bandung'),
      ];
      await openPage(tester);
      await type(tester, 'gor kertaj');
      expect(find.widgetWithText(YbListRow, 'GOR Kertajaya'), findsNWidgets(2));
      expect(find.text('Surabaya'), findsNothing);
      expect(find.text('Bandung'), findsOneWidget);
    });

    testWidgets('jawaban lama yang datang terlambat tidak dipakai', (
      tester,
    ) async {
      final slow = Completer<List<GeoPlace>>();
      geo.answer = (q) => q == 'univ'
          ? slow.future
          : Future.value(const [
              GeoPlace(
                latitude: -8.13,
                longitude: 113.22,
                label: 'Lumajang',
                district: 'Lumajang',
                area: 'Lumajang',
                name: 'Lumajang',
                detail: 'Jawa Timur',
              ),
            ]);
      await openPage(tester);
      await tester.enterText(find.byType(TextField).last, 'univ');
      await tester.pump(const Duration(milliseconds: 500));
      await type(tester, 'lumaj');
      slow.complete(const [_ciputra]);
      await tester.pumpAndSettle();
      expect(find.text('Lumajang'), findsOneWidget);
      expect(find.text('Universitas Ciputra'), findsNothing);
    });

    testWidgets('tidak ketemu: diarahkan ke peta', (tester) async {
      geo.answer = (_) async => const [];
      final c = await openPage(tester);
      await type(tester, 'qwerty');
      expect(find.text('Tempatnya belum ketemu'), findsOneWidget);
      expect(find.textContaining('link tempatnya dari Google Maps'), findsOne);
      await tester.tap(find.widgetWithText(FilledButton, 'Pilih di peta'));
      await tester.pumpAndSettle();
      expect(at(c), '/lokasi/peta');
    });

    testWidgets('yang dicari tidak ada di daftarnya: ada jalan lain', (
      tester,
    ) async {
      final c = await openPage(tester);
      await type(tester, 'univ ciput');
      expect(find.textContaining('link tempatnya dari Google Maps'), findsOne);
      await tester.tap(find.text('Pilih di peta'));
      await tester.pumpAndSettle();
      expect(at(c), '/lokasi/peta');
    });

    testWidgets('GOR yang di peta disebut gedung tetap ketemu', (tester) async {
      geo.answer = (q) async => [
        if (q == 'Gedung amerta')
          const GeoPlace(
            latitude: -7.2682,
            longitude: 112.7845,
            label: 'Gedung Amerta, Mulyorejo, Surabaya',
            district: 'Mulyorejo',
            area: 'Surabaya',
            name: 'Gedung Amerta',
            detail: 'Mulyorejo, Surabaya',
          ),
      ];
      await openPage(tester, from: _mulyorejo);
      await type(tester, 'gor amerta');
      expect(find.widgetWithText(YbListRow, 'Gedung Amerta'), findsOneWidget);
    });

    testWidgets('tanpa internet: bilang begitu, dan bisa dicoba lagi', (
      tester,
    ) async {
      geo.answer = (_) async => throw Exception('tidak ada internet');
      await openPage(tester);
      await type(tester, 'univ ciput');
      expect(find.text('Pencarian butuh internet'), findsOneWidget);

      geo.answer = (_) async => const [_ciputra];
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();
      expect(find.text('Universitas Ciputra'), findsOneWidget);
    });

    testWidgets('link Google Maps bisa ditempel', (tester) async {
      final c = await openPage(tester);
      await type(tester, 'https://maps.app.goo.gl/AbC');
      await tester.tap(find.widgetWithText(YbListRow, 'GOR Kertajaya'));
      await tester.pumpAndSettle();
      expect(c.read(playerLocationProvider)!.area, 'Gubeng, Surabaya');
    });
  });

  group('lokasi saat ini', () {
    testWidgets('tanpa internet, titiknya tetap dipakai', (tester) async {
      geo.offline = true;
      final c = await openPage(tester);
      await tester.tap(find.text('Lokasi saat ini'));
      await tester.pumpAndSettle();
      final here = c.read(playerLocationProvider)!;
      expect((here.latitude, here.longitude), (-7.28, 112.764));
      expect(nearLink('Lokasimu'), findsOneWidget);
      // Selalu ada di atas, jadi tidak perlu masuk daftar terakhir.
      expect(c.read(recentLocationsProvider), isEmpty);
    });

    testWidgets('yang dikirim untuk mencari alamatnya hanya titik kasar', (
      tester,
    ) async {
      device.point = (-7.2795123, 112.7639456);
      final c = await openPage(tester);
      await tester.tap(find.text('Lokasi saat ini'));
      await tester.pumpAndSettle();
      expect(geo.reversed, [(-7.28, 112.764)]);
      expect(c.read(playerLocationProvider)!.latitude, -7.2795123);
    });

    testWidgets('mulai mengetik membatalkan yang masih dicari', (tester) async {
      final gps = Completer<(double, double)>();
      device.waiting = gps.future;
      final c = await openPage(tester);
      await tester.tap(find.text('Lokasi saat ini'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Mencari lokasimu…'), findsOneWidget);
      await type(tester, 'univ ciput');
      gps.complete((-7.28, 112.764));
      await tester.pumpAndSettle();
      expect(at(c), '/lokasi');
      expect(c.read(playerLocationProvider), isNull);
    });

    testWidgets('ditolak sekali: bisa ditekan lagi', (tester) async {
      device.problem = LocationProblem.denied;
      final c = await openPage(tester);
      await tester.tap(find.text('Lokasi saat ini'));
      await tester.pumpAndSettle();
      expect(find.text(LocationProblem.denied.message), findsOneWidget);
      // Pembaca layar langsung membacakannya.
      expect(
        tester.getSemantics(find.text(LocationProblem.denied.message)),
        isSemantics(isLiveRegion: true),
      );
      expect(at(c), '/lokasi');

      device.problem = null;
      await tester.tap(find.text('Lokasi saat ini'));
      await tester.pumpAndSettle();
      expect(at(c), '/cari');
    });

    for (final problem in [LocationProblem.blocked, LocationProblem.off]) {
      testWidgets('$problem: buka pengaturan, lalu dicoba lagi sendiri', (
        tester,
      ) async {
        device.problem = problem;
        final c = await openPage(tester);
        await tester.tap(find.text('Lokasi saat ini'));
        await tester.pumpAndSettle();
        expect(find.text(problem.message), findsOneWidget);
        await tester.tap(find.text(problem.action!));
        await tester.pump();
        expect(device.opened, [problem]);

        // Kembali dari pengaturan HP.
        device.problem = null;
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await tester.pumpAndSettle();
        expect(at(c), '/cari');
        expect(c.read(playerLocationProvider)!.area, 'Gubeng, Surabaya');
      });
    }
  });

  group('pilih di peta', () {
    FilledButton use(WidgetTester tester) =>
        tester.widget(find.widgetWithText(FilledButton, 'Pakai lokasi ini'));

    testWidgets('dari lokasi sekarang: alamat titiknya tertulis', (
      tester,
    ) async {
      final c = await openPage(tester, from: _mulyorejo);
      await tester.tap(find.text('Pilih di peta'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(FlutterMap), const Offset(80, 60));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(find.text('Gubeng, Surabaya'), findsOneWidget);
      await tester.tap(find.text('Pakai lokasi ini'));
      await tester.pumpAndSettle();
      expect(at(c), '/cari');
      final chosen = c.read(playerLocationProvider)!;
      expect(chosen.area, 'Gubeng, Surabaya');
      // Titik pin-nya, bukan titik alamat terdekatnya.
      expect(chosen.latitude, isNot(FakeGeocoding.place.latitude));
      expect(chosen.latitude, greaterThan(_mulyorejo.latitude));
    });

    testWidgets('bisa diperbesar dan diperkecil', (tester) async {
      await openPage(tester, from: _mulyorejo);
      await tester.tap(find.text('Pilih di peta'));
      await tester.pumpAndSettle();
      await expectMapZooms(tester);
      expect(find.text('© OpenStreetMap'), findsOneWidget);
    });

    testWidgets('masih terlalu jauh: diminta memperbesar dulu', (tester) async {
      await openPage(tester);
      await tester.tap(find.text('Pilih di peta'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Perbesar petanya'), findsOneWidget);
      expect(use(tester).onPressed, isNull);

      // Atau langsung ke lokasi HP-nya.
      await tester.tap(find.byTooltip('Ke lokasiku'));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(use(tester).onPressed, isNotNull);
      expect(find.text('Gubeng, Surabaya'), findsOneWidget);
    });

    testWidgets('alamatnya tidak ketemu: titiknya tetap bisa dipakai', (
      tester,
    ) async {
      geo.offline = true;
      final c = await openPage(tester, from: _mulyorejo);
      await tester.tap(find.text('Pilih di peta'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(FlutterMap), const Offset(80, 60));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      await tester.tap(find.text('Pakai lokasi ini'));
      await tester.pumpAndSettle();
      expect(at(c), '/cari');
      expect(c.read(playerLocationProvider), isNot(_mulyorejo));
    });
  });

  group('terakhir dipakai', () {
    const lumajang = PlayerLocation(
      latitude: -8.13,
      longitude: 113.22,
      name: 'Alun-alun Lumajang',
      area: 'Lumajang',
    );

    testWidgets('sekali tekan, dan yang sedang dipakai tidak diulang', (
      tester,
    ) async {
      final c = await openPage(
        tester,
        from: _mulyorejo,
        recent: [_mulyorejo, lumajang],
      );
      expect(rowIcon(Icons.history_rounded), findsOneWidget);
      await tester.tap(find.text('Alun-alun Lumajang'));
      await tester.pumpAndSettle();
      expect(c.read(playerLocationProvider), lumajang);
      expect(nearLink('Alun-alun Lumajang'), findsOneWidget);
    });

    testWidgets('bisa dihapus, juga lokasi yang sedang dipakai', (
      tester,
    ) async {
      final c = await openPage(tester, from: _mulyorejo, recent: [lumajang]);
      await tester.tap(find.byTooltip('Hapus lokasi terakhir'));
      await tester.pumpAndSettle();
      expect(c.read(recentLocationsProvider), isEmpty);
      expect(find.text('Terakhir dipakai'), findsNothing);

      await tester.tap(find.byTooltip('Hapus lokasiku'));
      await tester.pumpAndSettle();
      expect(c.read(playerLocationProvider), isNull);
      expect(find.text('Dipakai sekarang'), findsNothing);
    });
  });

  group('filter jarak', () {
    Future<void> openFilter(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Filter'));
      await tester.pumpAndSettle();
    }

    testWidgets('pilihannya muncul setelah lokasi diisi', (tester) async {
      final c = await open(tester, from: _mulyorejo);
      await openFilter(tester);
      expect(find.text('Jarak'), findsOneWidget);
      await tester.tap(find.text('5 km'));
      await tester.pumpAndSettle();
      final show = find.textContaining('Tampilkan ');
      final count = int.parse(tester.widget<Text>(show).data!.split(' ')[1]);
      await tester.tap(show);
      await tester.pumpAndSettle();
      expect(c.read(filterProvider).maxKm, 5);
      expect(c.read(filteredPbProvider).value, hasLength(count));
      expect(find.byTooltip('Filter, 1 dipakai'), findsOneWidget);
    });

    testWidgets('belum ada lokasi: bisa diisi dari sana', (tester) async {
      await open(tester);
      await openFilter(tester);
      expect(find.text('5 km'), findsNothing);
      await tester.tap(find.text('Isi lokasimu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lokasi saat ini'));
      await tester.pumpAndSettle();
      expect(find.text('Filter PB'), findsOneWidget);
      expect(find.text('5 km'), findsOneWidget);
    });

    testWidgets('belum ada PB di sekitarnya: tidak ditawarkan', (tester) async {
      await open(
        tester,
        from: const PlayerLocation(
          latitude: -5.14,
          longitude: 119.42,
          name: 'Makassar',
          area: 'Makassar',
        ),
      );
      await openFilter(tester);
      expect(find.text('Jarak'), findsNothing);
    });
  });

  group('Preferensi', () {
    testWidgets('lokasi dipilih di halaman yang sama, dan baru dipakai '
        'setelah disimpan', (tester) async {
      final c = await open(tester, route: '/akun');
      unawaited(c.read(routerProvider).push('/preferensi/ubah'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih lokasimu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lokasi saat ini'));
      await tester.pumpAndSettle();
      expect(at(c), '/preferensi/ubah');
      expect(find.text('Gubeng, Surabaya'), findsOneWidget);
      expect(c.read(playerLocationProvider), isNull);

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(c.read(preferencesProvider).area, 'Gubeng, Surabaya');
      expect(c.read(playerLocationProvider)!.area, 'Gubeng, Surabaya');
    });

    testWidgets('bisa dihapus, juga baru setelah disimpan', (tester) async {
      final c = await open(tester, route: '/akun', from: _mulyorejo);
      c
          .read(preferencesProvider.notifier)
          .save(const PlayerPreferences(area: 'Mulyorejo, Surabaya'));
      unawaited(c.read(routerProvider).push('/preferensi/ubah'));
      await tester.pumpAndSettle();
      expect(find.text('Mulyorejo, Surabaya'), findsOneWidget);
      await tester.tap(find.byTooltip('Hapus lokasi'));
      await tester.pumpAndSettle();
      expect(find.text('Pilih lokasimu'), findsOneWidget);
      expect(c.read(playerLocationProvider), _mulyorejo);

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(c.read(preferencesProvider).area, isNull);
      expect(c.read(playerLocationProvider), isNull);
    });

    testWidgets('lokasi dari Cari PB ikut tertulis, tapi tidak tertimpa', (
      tester,
    ) async {
      final c = await open(tester, route: '/akun', from: _mulyorejo);
      unawaited(c.read(routerProvider).push('/preferensi/ubah'));
      await tester.pumpAndSettle();
      expect(find.text('Mulyorejo, Surabaya'), findsOneWidget);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(c.read(preferencesProvider).area, 'Mulyorejo, Surabaya');
      expect(c.read(playerLocationProvider), _mulyorejo);
    });
  });

  group('siapa saja bisa mengisinya', () {
    testWidgets('tamu, tanpa masuk dulu', (tester) async {
      final c = await open(tester);
      c.read(sessionProvider.notifier).signOut();
      c.read(guestProvider.notifier).enter();
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/cari');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cari yang terdekat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lokasi saat ini'));
      await tester.pumpAndSettle();
      expect(at(c), '/cari');
      expect(nearLink('Gubeng, Surabaya'), findsOneWidget);
    });

    testWidgets('pemain baru, di layar preferensi pertamanya', (tester) async {
      final c = await open(tester, route: '/beranda');
      c.read(pendingPreferencesProvider.notifier).set(true);
      await tester.pumpAndSettle();
      expect(at(c), '/preferensi');
      await tester.tap(find.text('Pilih lokasimu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lokasi saat ini'));
      await tester.pumpAndSettle();
      expect(at(c), '/preferensi');
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      expect(c.read(preferencesProvider).area, 'Gubeng, Surabaya');
      expect(c.read(playerLocationProvider)!.area, 'Gubeng, Surabaya');
    });
  });

  group('HP kecil dengan huruf besar tidak meluber', () {
    const small = Size(320, 640);

    testWidgets('halaman lokasi', (tester) async {
      device.problem = LocationProblem.blocked;
      await openPage(
        tester,
        from: _mulyorejo,
        recent: [
          for (var i = 0; i < 5; i++)
            PlayerLocation(
              latitude: -7.0 - i,
              longitude: 112,
              name: 'Universitas Negeri Surabaya Kampus Lidah Wetan $i',
              area: 'Lakarsantri, Surabaya',
            ),
        ],
        size: small,
        textScale: 1.3,
      );
      await tester.tap(find.text('Lokasi saat ini'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await type(tester, 'univ');
      expect(tester.takeException(), isNull);
      geo.answer = (_) async => throw Exception('tidak ada internet');
      await type(tester, 'kampus');
      expect(tester.takeException(), isNull);
    });

    testWidgets('lokasi di Preferensi tetap rata kiri', (tester) async {
      final c = await open(
        tester,
        route: '/akun',
        from: _mulyorejo,
        size: small,
        textScale: 1.6,
      );
      unawaited(c.read(routerProvider).push('/preferensi/ubah'));
      await tester.pumpAndSettle();
      final place = find.text('Mulyorejo, Surabaya');
      await tester.scrollUntilVisible(
        place,
        100,
        scrollable: find.byType(Scrollable).last,
      );
      final lines = tester
          .renderObject<RenderParagraph>(place)
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 19),
          );
      expect(lines.length, greaterThan(1));
      expect({for (final line in lines) line.left}, hasLength(1));
    });

    testWidgets('pilih di peta', (tester) async {
      await openPage(tester, from: _mulyorejo, size: small, textScale: 1.3);
      await tester.tap(find.text('Pilih di peta'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
