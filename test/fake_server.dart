import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';

/// Server Supabase tiruan. Mencatat semua panggilan yang mengubah data, urut.
class FakeServer {
  FakeServer({this.userId = 'akun-1', this.email = 'bryan@contoh.id'});

  String userId;
  String email;
  var offline = false;
  ManageState? pb;

  /// Fungsi yang ditolak server: nama ke (kode, pesan).
  final rejected = <String, (String, String)>{};
  final answers = <String, Object?>{};

  /// Baris untuk tabel yang tidak ikut [pb], disaring seperti di server.
  final tables = <String, List<Map<String, Object?>>>{};
  final calls = <String>[];

  /// Alamat tiap perintah hapus, lengkap dengan saringannya.
  final deletes = <Uri>[];
  final bodies = <String, Map<String, dynamic>>{};

  /// Alamat tiap permintaan baca, lengkap dengan kolom yang diminta.
  final reads = <Uri>[];
  var storageFails = false;

  late final client = SupabaseClient(
    'https://contoh.supabase.co',
    'kunci',
    httpClient: MockClient(_answer),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  Future<void> signIn() =>
      client.auth.signInWithPassword(email: email, password: 'latihan-123');

  Future<http.Response> _answer(http.Request r) async {
    if (offline) throw http.ClientException('putus');
    http.Response json(Object? body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      request: r,
      headers: const {'content-type': 'application/json; charset=utf-8'},
    );
    final path = r.url.path;
    final last = path.split('/').last;
    if (path.contains('/auth/')) {
      if (last != 'logout') return json(_session());
      calls.add('keluar');
      return http.Response('', 204, request: r);
    }
    if (path.contains('/rpc/')) {
      calls.add(last);
      // Tanpa parameter, isinya "null".
      final body = r.body.isEmpty ? null : jsonDecode(r.body);
      bodies[last] = {...?body as Map<String, dynamic>?};
      if (rejected[last] case (final code, final message)) {
        return json({'code': code, 'message': message}, 400);
      }
      return answers.containsKey(last)
          ? json(answers[last])
          : http.Response('', 204, request: r);
    }
    if (path.contains('/storage/')) {
      calls.add('berkas $last ${(jsonDecode(r.body) as Map)['prefixes']}');
      return storageFails
          ? json({'message': 'rusak', 'statusCode': '500'}, 500)
          : json(<Object>[]);
    }
    if (r.method != 'GET') {
      calls.add('${r.method} $last');
      if (r.method == 'DELETE') deletes.add(r.url);
      if (rejected['${r.method} $last'] case (final code, final message)) {
        return json({'code': code, 'message': message}, 400);
      }
      // Mengubah baris yang ada: yang cocok dikembalikan, seperti di server.
      final changed = r.method == 'PATCH' && tables.containsKey(last);
      return json(changed ? _rows(r, last) : <Object>[]);
    }
    reads.add(r.url);
    return json(_rows(r, last));
  }

  /// `?user_id=eq.akun-1&pbs.owner_id=eq.akun-1`
  static bool _matches(Map<String, Object?> row, String column, String test) {
    var cell = row as Object?;
    for (final part in column.split('.')) {
      cell = (cell as Map?)?[part];
    }
    final dot = test.indexOf('.');
    final value = test.substring(dot + 1);
    return switch (test.substring(0, dot)) {
      'eq' => '$cell' == value,
      'neq' => '$cell' != value,
      'is' => '$cell' == value,
      'gte' =>
        cell != null &&
            !DateTime.parse('$cell').isBefore(DateTime.parse(value)),
      final other => throw UnsupportedError(other),
    };
  }

  Object _rows(http.Request r, String table) {
    if (tables[table] case final rows?) {
      return [
        for (final row in rows)
          if (r.url.queryParameters.entries.every(
            (q) =>
                const {'select', 'order', 'limit'}.contains(q.key) ||
                _matches(row, q.key, q.value),
          ))
            row,
      ];
    }
    final data = pb;
    if (data == null) return <Object>[];
    final rows = manageRows(data);
    return switch (table) {
      'pbs' when r.headers['Accept']?.contains('object') ?? false => {
        ...rows['pbs']!.values.single,
        'member_count': data.members.length,
        'pb_sessions': <Object>[],
        'pb_private': {'payment_info': data.pb!.paymentInfo},
      },
      'pb_managers' when r.url.query.contains('user_id') => [
        {
          'pb_id': data.pb!.id,
          'role': 'pemilik',
          'pbs': {
            'name': data.pb!.name,
            'manager_whatsapp': data.pb!.manager.whatsapp,
          },
        },
      ],
      'members' => [
        for (final m in data.members)
          {...rows['members']![m.id]!, 'user_id': m.account},
      ],
      _ => <Object>[],
    };
  }

  Map<String, Object?> _session() {
    String part(Object json) =>
        base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
    final until = DateTime.now().add(const Duration(hours: 1));
    return {
      'access_token':
          '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
          '${part({'sub': userId, 'exp': until.millisecondsSinceEpoch ~/ 1000})}'
          '.tanda',
      'token_type': 'bearer',
      'expires_in': 3600,
      'refresh_token': 'segar',
      'user': {
        'id': userId,
        'aud': 'authenticated',
        'email': email,
        'email_confirmed_at': '2026-01-01T00:00:00Z',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': <String, Object?>{},
        'user_metadata': {'name': 'Bryan Carlie'},
      },
    };
  }
}
