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

  /// Yang ditolak server, ke (kode, pesan): nama fungsi, atau cara dan nama
  /// tabelnya, misalnya 'GET members'.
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

  /// Kolom yang belum dikenal server, misalnya sebelum migrasinya dijalankan.
  final unknownColumns = <String>{};

  /// Baris yang ditolak server, per tabel. Satu baris yang ditolak membatalkan
  /// seluruh kirimannya.
  final badRows = <String, bool Function(Map<String, dynamic> row)>{};

  /// Isi tiap kiriman baris baru, urut.
  final inserted = <(String, List<Map<String, dynamic>>)>[];

  /// Dijalankan sebelum tiap permintaan dijawab, misalnya untuk menahannya.
  Future<void> Function(http.Request r)? before;

  /// Kunci utama tabel yang isinya ikut berubah saat dikirimi baris.
  static const _keys = {
    'members': ['id'],
    'session_events': ['id'],
    'attendance': ['event_id', 'member_id'],
    'rsvps': ['event_id', 'member_id'],
    'dues': ['event_id', 'member_id'],
  };

  late final client = SupabaseClient(
    'https://contoh.supabase.co',
    'kunci',
    httpClient: MockClient(_answer),
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );

  Future<void> signIn() =>
      client.auth.signInWithPassword(email: email, password: 'latihan-123');

  Future<http.Response> _answer(http.Request r) async {
    await before?.call(r);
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
      if (path.contains('/object/') && r.method == 'POST') {
        // Mengunggah (multipart) atau menyalin berkas yang sudah ada.
        final copy = last == 'copy' && !path.contains('/bukti-transfer/');
        calls.add(copy ? 'salin berkas' : 'unggah berkas');
        if (storageFails || rejected.containsKey(calls.last)) {
          return json({'message': 'rusak', 'statusCode': '500'}, 500);
        }
        return json({'Key': last});
      }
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
      if (r.method == 'POST') {
        final body = jsonDecode(r.body);
        final rows = [
          for (final row in body is List ? body : [body])
            (row as Map).cast<String, dynamic>(),
        ];
        inserted.add((last, rows));
        if (rows.any(badRows[last] ?? (_) => false)) {
          return json({'code': '23514', 'message': 'Baris ditolak.'}, 400);
        }
        if ((tables[last], _keys[last]) case (final all?, final keys?)) {
          final fresh = [
            for (final row in rows)
              if (!all.any((old) => keys.every((k) => old[k] == row[k]))) row,
          ];
          final ignore =
              r.headers['Prefer']?.contains('ignore-duplicates') ?? false;
          if (fresh.length < rows.length && !ignore) {
            return json({'code': '23505', 'message': 'Sudah ada.'}, 409);
          }
          all.addAll(fresh);
          return json(fresh, 201);
        }
        return json(rows, 201);
      }
      if ((tables[last], r.method) case (final all?, 'DELETE')) {
        all.removeWhere(_matching(r, last).toSet().contains);
      }
      // Mengubah baris yang ada: yang cocok dikembalikan, seperti di server.
      final changed = r.method == 'PATCH' && tables.containsKey(last);
      return json(changed ? _rows(r, last) : <Object>[]);
    }
    reads.add(r.url);
    if (rejected['GET $last'] case (final code, final message)) {
      return json({'code': code, 'message': message}, 400);
    }
    final columns = r.url.queryParameters['select'] ?? '';
    for (final c in unknownColumns) {
      if (RegExp('\\b$c\\b').hasMatch(columns)) {
        return json({
          'code': '42703',
          'message': 'column $last.$c does not exist',
        }, 400);
      }
    }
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
      // in.("a","b")
      'in' =>
        value
            .substring(1, value.length - 1)
            .split(',')
            .map((v) => v.replaceAll('"', ''))
            .contains('$cell'),
      'gte' =>
        cell != null &&
            !DateTime.parse('$cell').isBefore(DateTime.parse(value)),
      final other => throw UnsupportedError(other),
    };
  }

  /// Baris anak yang disaring [column], misalnya `dues` untuk
  /// `dues.member_id`. Null kalau saringannya untuk barisnya sendiri.
  static List<Object?>? _nested(Map<String, Object?> row, String column) =>
      switch (row[column.split('.').first]) {
        final List<Object?> rows when column.contains('.') => rows,
        _ => null,
      };

  /// [row] dengan kolom yang dikenal server dan baris anak yang cocok saja.
  /// Induknya tetap ikut walau tidak ada anak yang cocok, seperti di server.
  Map<String, Object?> _filterNested(
    Map<String, Object?> row,
    Iterable<MapEntry<String, String>> filters,
  ) {
    var out = {
      for (final cell in row.entries)
        if (!unknownColumns.contains(cell.key)) cell.key: cell.value,
    };
    for (final q in filters) {
      final rows = _nested(out, q.key);
      if (rows == null) continue;
      final dot = q.key.indexOf('.');
      out = {
        ...out,
        q.key.substring(0, dot): [
          for (final child in rows)
            if (_matches(
              (child! as Map).cast<String, Object?>(),
              q.key.substring(dot + 1),
              q.value,
            ))
              child,
        ],
      };
    }
    return out;
  }

  static Iterable<MapEntry<String, String>> _filters(http.Request r) =>
      r.url.queryParameters.entries.where(
        (q) => !const {
          'select',
          'order',
          'limit',
          'columns',
          'on_conflict',
        }.contains(q.key),
      );

  /// Baris [table] yang cocok dengan saringan di alamatnya.
  List<Map<String, Object?>> _matching(http.Request r, String table) => [
    for (final row in tables[table]!)
      if (_filters(r).every(
        (q) => _nested(row, q.key) != null || _matches(row, q.key, q.value),
      ))
        row,
  ];

  Object _rows(http.Request r, String table) {
    if (tables.containsKey(table)) {
      return [
        for (final row in _matching(r, table)) _filterNested(row, _filters(r)),
      ];
    }
    final data = pb;
    if (data == null) return <Object>[];
    final rows = manageRows(data);
    final pbRow = {
      ...rows['pbs']!.values.single,
      'member_count': data.members.length,
      'pb_sessions': <Object>[],
      'pb_private': {'payment_info': data.pb!.paymentInfo},
    };
    return switch (table) {
      'pbs' when r.headers['Accept']?.contains('object') ?? false => pbRow,
      'pbs' when r.url.queryParameters['id'] == 'eq.${data.pb!.id}' => [pbRow],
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
          if (r.url.queryParameters['user_id'] case final mine
              when mine == null || mine == 'eq.${m.account}')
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
