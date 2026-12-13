import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yukbadmin/core/data/supabase_config.dart';
import 'package:yukbadmin/features/auth/data/google_native.dart';
import 'package:yukbadmin/features/auth/signing_in.dart';
import 'package:yukbadmin/features/auth/state/auth_providers.dart';
import 'package:yukbadmin/main.dart';

/// Masuk Google lewat pop up akun di dalam app.
void main() {
  // Jalan cadangan (browser) memakai plugin, jadi binding harus ada.
  TestWidgetsFlutterBinding.ensureInitialized();

  (ProviderContainer, List<http.Request>) setUp(GoogleIdToken picker) {
    final requests = <http.Request>[];
    final client = SupabaseClient(
      'http://localhost:1',
      'kunci-uji',
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
      httpClient: MockClient((r) async {
        requests.add(r);
        return http.Response(jsonEncode({'msg': 'uji'}), 400, request: r);
      }),
    );
    final c = ProviderContainer(
      overrides: [
        supabaseClientProvider.overrideWithValue(client),
        googleIdTokenProvider.overrideWithValue(picker),
      ],
    );
    addTearDown(c.dispose);
    return (c, requests);
  }

  test(
    'pop up ditutup: tanpa pesan galat dan tanpa panggilan server',
    () async {
      final (c, requests) = setUp(() async => null);
      final outcome = await c.read(authServiceProvider).signInWithGoogle();
      expect(outcome.error, isNull);
      expect(requests, isEmpty);
    },
  );

  test('akun dipilih: ID token dikirim ke Supabase', () async {
    final (c, requests) = setUp(() async => 'token-uji');
    // Server uji menolak, jadi app lalu mencoba jalan browser.
    await c.read(authServiceProvider).signInWithGoogle();
    // Gagal di server: kerangka "sedang masuk" tidak boleh tertinggal.
    expect(c.read(signingInProvider), isFalse);
    final first = requests.first;
    expect(first.url.queryParameters['grant_type'], 'id_token');
    expect(jsonDecode(first.body)['id_token'], 'token-uji');
  });

  testWidgets('kerangka tampil selama masuk, muat di layar kecil', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );

    c.read(signingInProvider.notifier).start();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SigningInSkeleton), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Jaringan macet: kerangka tertutup sendiri.
    await tester.pump(const Duration(seconds: 21));
    await tester.pumpAndSettle();
    expect(find.byType(SigningInSkeleton), findsNothing);
  });
}
