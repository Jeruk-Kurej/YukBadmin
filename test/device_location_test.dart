import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:yukbadmin/features/location/data/device_location.dart';

/// HP tiruan: izin, GPS, dan pengaturannya diatur tes.
class _Phone extends GeolocatorPlatform {
  LocationPermission permission = LocationPermission.denied;

  /// Jawaban pemain saat izinnya ditanyakan.
  LocationPermission answer = LocationPermission.whileInUse;
  bool serviceOn = true;

  /// Status lokasinya tidak bisa dibaca di HP ini.
  bool unreadable = false;

  /// Saat lokasinya mati, Android menawarkan menyalakannya. Selama ini pemain
  /// membaca tawarannya, lalu menjawab [agrees].
  Duration reading = Duration.zero;
  bool agrees = false;

  /// Lokasinya menyala, tapi "Akurasi Lokasi" dari Google ditolak.
  bool gpsOnly = false;
  bool slow = false;
  Position? last;
  int asked = 0;
  final requests = <LocationSettings>[];
  final opened = <String>[];

  static Position at(double latitude, double longitude) => Position(
    latitude: latitude,
    longitude: longitude,
    timestamp: DateTime(2026),
    accuracy: 100,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    asked++;
    return permission = answer;
  }

  @override
  Future<bool> isLocationServiceEnabled() async =>
      unreadable ? throw PlatformException(code: 'ERROR') : serviceOn;

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) {
    requests.add(locationSettings!);
    return _find(locationSettings).timeout(locationSettings.timeLimit!);
  }

  Future<Position> _find(LocationSettings settings) async {
    if (!serviceOn) {
      await Future<void>.delayed(reading);
      if (!agrees) throw const LocationServiceDisabledException();
      serviceOn = true;
    }
    final viaGoogle =
        settings is! AndroidSettings || !settings.forceLocationManager;
    if (gpsOnly && viaGoogle) throw const LocationServiceDisabledException();
    if (slow) throw TimeoutException('GPS');
    return at(-8.13, 113.22);
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => last;

  @override
  Future<bool> openAppSettings() async {
    opened.add('app');
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    opened.add('lokasi');
    return true;
  }
}

void main() {
  late _Phone phone;
  const device = GeolocatorLocation();

  setUp(() => GeolocatorPlatform.instance = phone = _Phone());

  Future<LocationProblem?> problem() async {
    try {
      await device.now();
      return null;
    } on LocationException catch (e) {
      return e.problem;
    }
  }

  test('izin ditanyakan sekali, lalu titiknya didapat', () async {
    expect(await device.now(), (-8.13, 113.22));
    expect(await device.now(), (-8.13, 113.22));
    expect(phone.asked, 1);
  });

  test('ditolak sekali: masih bisa ditanya lagi', () async {
    phone.answer = LocationPermission.denied;
    expect(await problem(), LocationProblem.denied);
    expect(await problem(), LocationProblem.denied);
    expect(phone.asked, 2);
  });

  test('ditolak seterusnya: hanya bisa lewat pengaturan', () async {
    phone.answer = LocationPermission.deniedForever;
    expect(await problem(), LocationProblem.blocked);
    await device.openSettings(LocationProblem.blocked);
    expect(phone.opened, ['app']);
  });

  test('lokasi HP mati', () async {
    phone.serviceOn = false;
    expect(await problem(), LocationProblem.off);
    await device.openSettings(LocationProblem.off);
    expect(phone.opened, ['lokasi']);
  });

  test('iPhone dengan lokasi mati: izinnya tidak ditanyakan', () async {
    // iOS tidak pernah menjawab permintaan izin selama lokasinya mati.
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    phone.serviceOn = false;
    expect(await problem(), LocationProblem.off);
    expect(phone.asked, 0);
  });

  testWidgets('lokasi HP mati: ada waktu membaca tawaran menyalakannya', (
    tester,
  ) async {
    phone
      ..serviceOn = false
      ..agrees = true
      ..reading = const Duration(seconds: 40);
    final here = device.now();
    await tester.pump(const Duration(seconds: 40));
    expect(await here, (-8.13, 113.22));
  });

  test('"Akurasi Lokasi" dari Google ditolak: GPS-nya tetap dipakai', () async {
    phone.gpsOnly = true;
    expect(await device.now(), (-8.13, 113.22));
  });

  test('status lokasinya tidak terbaca: tetap dicoba', () async {
    phone.unreadable = true;
    expect(await device.now(), (-8.13, 113.22));
  });

  test(
    'Android ikut memakai GPS, iPhone tidak menunggu seteliti itu',
    () async {
      await device.now();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await device.now();
      expect(
        [for (final r in phone.requests) r.accuracy],
        [LocationAccuracy.high, LocationAccuracy.medium],
      );
    },
  );

  test('GPS lama menjawab: titik terakhir HP yang dipakai', () async {
    phone
      ..slow = true
      ..last = _Phone.at(-7.98, 112.63);
    expect(await device.now(), (-7.98, 112.63));
    phone.last = null;
    expect(await problem(), LocationProblem.notFound);
  });
}
