import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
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

/// Tab "Cari PB" di tab bar. Beranda juga punya tombol "Cari PB" di hero,
/// jadi teks saja tidak cukup untuk memilih tab.
Finder get cariPbTab =>
    find.descendant(of: find.byType(YbTabBar), matching: find.text('Cari PB'));

/// Pencarian lokasi tiruan: tes tidak menyentuh jaringan.
class FakeGeocoding implements GeocodingService {
  const FakeGeocoding();

  static const place = GeoPlace(
    latitude: -7.2795,
    longitude: 112.7639,
    label: 'GOR Kertajaya, Jalan Kertajaya, Gubeng, Surabaya',
    district: 'Gubeng',
    area: 'Surabaya Timur',
  );

  @override
  Future<List<GeoPlace>> search(String query) async => [place];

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
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nama tempat'),
    name,
  );
  await tester.pumpAndSettle();
}
