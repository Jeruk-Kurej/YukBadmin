import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/auth/state/auth_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

void main() {
  test('mode lokal: masuk dengan Google ditolak dengan pesan', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final outcome = await c.read(authServiceProvider).signInWithGoogle();
    expect(outcome.error, AuthError.googleUnavailable);
    expect(c.read(sessionProvider), isNull);
  });

  test('tautan balik Google terdaftar di Android dan iOS', () {
    final uri = Uri.parse(googleRedirectUrl);
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:scheme="${uri.scheme}"'));
    expect(manifest, contains('android:host="${uri.host}"'));
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, contains('<string>${uri.scheme}</string>'));
  });

  testWidgets('baru masuk lewat Google tanpa preferensi diarahkan ke '
      'Preferensi, sekali saja', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );

    // Meniru hasil tautan balik: sesi masuk dan profil belum punya
    // preferensi.
    c.read(sessionProvider.notifier).signInDemo();
    c.read(pendingPreferencesProvider.notifier).set(true);
    await tester.pumpAndSettle();
    expect(find.text('Atur preferensi mainmu'), findsOneWidget);

    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    expect(c.read(pendingPreferencesProvider), isFalse);
    expect(find.text('Atur preferensi mainmu'), findsNothing);
  });

  testWidgets('tombol Google di mode lokal menampilkan pesan', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut dengan Google'));
    await tester.pump();
    expect(find.text(AuthError.googleUnavailable.message), findsOneWidget);
  });
}
