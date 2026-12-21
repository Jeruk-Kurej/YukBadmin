import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/manage/pages/location_picker.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

Widget _host({String? markerPath}) => ProviderScope(
  overrides: [mapTilesEnabledProvider.overrideWithValue(false)],
  child: MaterialApp(
    home: Scaffold(
      body: LocationPicker(
        latitude: -7.28,
        longitude: 112.75,
        markerPath: markerPath,
        onChanged: (_) {},
      ),
    ),
  ),
);

void main() {
  testWidgets('tanpa logo, titik memakai pin biasa', (tester) async {
    await tester.pumpWidget(_host());
    await tester.pump();
    expect(find.byIcon(Icons.location_on_rounded), findsOneWidget);
    expect(find.byKey(const ValueKey('penanda-profil')), findsNothing);
  });

  testWidgets('dengan logo, titik berupa profil PB atau toko', (tester) async {
    await tester.pumpWidget(_host(markerPath: '/tidak/ada/logo.png'));
    await tester.pump();
    expect(find.byKey(const ValueKey('penanda-profil')), findsOneWidget);
    expect(find.byIcon(Icons.location_on_rounded), findsNothing);
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(1.3),
        ),
        child: _host(markerPath: '/tidak/ada/logo.png'),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
