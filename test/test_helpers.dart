import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/location/data/device_location.dart';
import 'package:yukbadmin/features/location/pages/map_parts.dart';
import 'package:yukbadmin/features/manage/data/geocoding.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/auth/data/local_accounts.dart';

/// Masuk lewat layar "Masuk dengan email", bawaannya ke akun contoh.
Future<void> signInWithEmail(
  WidgetTester tester, {
  String email = demoEmail,
  String password = demoPassword,
}) async {
  await tester.tap(find.text('Masuk dengan email'));
  await tester.pumpAndSettle();
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), email);
  await tester.pumpAndSettle();
  await tester.enterText(fields.at(1), password);
  await tester.pumpAndSettle();
  final submit = find.widgetWithText(FilledButton, 'Masuk');
  await tester.ensureVisible(submit);
  await tester.pumpAndSettle();
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

/// Menggulir seperti jari sampai [finder] benar-benar bisa ditekan.
/// `ensureVisible` saja bisa menaruhnya di luar layar pada halaman yang
/// kepalanya ikut tergulir.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  final view = tester.view.physicalSize / tester.view.devicePixelRatio;
  final middle = Offset(view.width / 2, view.height / 2);
  for (var i = 0; i < 30 && finder.hitTestable().evaluate().isEmpty; i++) {
    final below = tester.getCenter(finder).dy > middle.dy;
    await tester.dragFrom(middle, Offset(0, below ? -120 : 120));
    await tester.pumpAndSettle();
  }
}

/// Mengisi tanggal di pemilih Material lewat mode ketik.
Future<void> enterDate(WidgetTester tester, DateTime date) async {
  final dialog = find.byType(DatePickerDialog);
  final words = MaterialLocalizations.of(tester.element(dialog));
  await tester.tap(find.byTooltip(words.inputDateModeButtonLabel));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.descendant(of: dialog, matching: find.byType(TextField)),
    words.formatCompactDate(date),
  );
  await tester.tap(find.text(words.okButtonLabel));
  await tester.pumpAndSettle();
}

/// Tab "Cari PB" di tab bar. Beranda juga punya tombol "Cari PB" di hero,
/// jadi teks saja tidak cukup untuk memilih tab.
Finder get cariPbTab =>
    find.descendant(of: find.byType(YbTabBar), matching: find.text('Cari PB'));

/// Lokasi HP tiruan: tidak meminta izin sungguhan.
class FakeDeviceLocation implements DeviceLocation {
  FakeDeviceLocation([this.problem]);

  /// Kalau diisi, lokasinya gagal didapat karena ini.
  LocationProblem? problem;

  /// Titik HP-nya: di Gubeng.
  (double, double) point = (-7.28, 112.764);

  /// Kalau diisi, GPS-nya baru menjawab setelah ini selesai.
  Future<(double, double)>? waiting;

  /// Pengaturan HP yang dibuka.
  final opened = <LocationProblem>[];

  @override
  Future<(double, double)> now() async {
    if (problem case final problem?) throw LocationException(problem);
    return waiting ?? point;
  }

  @override
  Future<void> openSettings(LocationProblem problem) async =>
      opened.add(problem);
}

/// Pencarian lokasi tiruan: tes tidak menyentuh jaringan.
class FakeGeocoding implements GeocodingService {
  const FakeGeocoding();

  static const place = GeoPlace(
    latitude: -7.2795,
    longitude: 112.7639,
    label: 'GOR Kertajaya, Jalan Kertajaya, Gubeng, Surabaya',
    district: 'Gubeng',
    area: 'Surabaya',
  );

  @override
  Future<List<GeoPlace>> search(String query) async => [place];

  @override
  Future<List<GeoPlace>> suggest(
    String query, {
    (double, double)? near,
  }) async => const [];

  @override
  Future<GeoPlace?> fromMapsLink(String url) async => place;

  @override
  Future<GeoPlace?> reverse(double latitude, double longitude) async => place;
}

/// Mengisi kolom "Tempat main" lewat pencarian tiruan.
Future<void> pickLocation(
  WidgetTester tester, [
  String query = 'GOR Kertajaya',
]) async {
  final input = find.descendant(
    of: find.byType(LocationField),
    matching: find.byType(TextField),
  );
  await tester.ensureVisible(input);
  await tester.pumpAndSettle();
  await tester.enterText(input, query);
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Cari lokasi'));
  await tester.pumpAndSettle();
}

/// Mengganti nama tempat main yang terisi dari pencarian.
Future<void> renameVenue(WidgetTester tester, String name) async {
  final button = find.text('Ubah nama');
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('nama-tempat')), name);
  await tester.pumpAndSettle();
}

/// Peta bisa dicubit dua jari ke luar dan ke dalam, dan diketuk dua kali.
Future<void> expectMapZooms(WidgetTester tester) async {
  double zoom() => MapCamera.of(tester.element(find.byType(OsmTiles))).zoom;

  Future<void> pinch({required double from, required double to}) async {
    final center = tester.getCenter(find.byType(FlutterMap));
    final left = await tester.startGesture(center - Offset(from, 0));
    final right = await tester.startGesture(center + Offset(from, 0));
    for (var i = 1; i <= 10; i++) {
      final x = from + (to - from) * i / 10;
      await left.moveTo(center - Offset(x, 0));
      await right.moveTo(center + Offset(x, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
  }

  final start = zoom();
  await pinch(from: 40, to: 120);
  final near = zoom();
  expect(near, greaterThan(start + 0.5));
  await pinch(from: 120, to: 40);
  final far = zoom();
  expect(far, lessThan(near - 0.5));

  final center = tester.getCenter(find.byType(FlutterMap));
  await tester.tapAt(center);
  await tester.pump(const Duration(milliseconds: 80));
  await tester.tapAt(center);
  await tester.pumpAndSettle();
  expect(zoom(), greaterThan(far + 0.5));
}
