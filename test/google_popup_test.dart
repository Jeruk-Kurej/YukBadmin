import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yukbadmin/core/data/supabase_config.dart';
import 'package:yukbadmin/features/auth/data/google_native.dart';
import 'package:yukbadmin/features/auth/state/auth_providers.dart';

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
    final first = requests.first;
    expect(first.url.queryParameters['grant_type'], 'id_token');
    expect(jsonDecode(first.body)['id_token'], 'token-uji');
  });
}
