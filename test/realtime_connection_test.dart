import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yukbadmin/app/realtime_sync.dart';

/// Server Realtime tiruan di komputer ini. Menjawab seperti server Supabase:
/// izin masuk yang kedaluwarsa ditolak, dan perubahan baru dikirim sesudah
/// pesan "Subscribed to PostgreSQL".
class _Server {
  _Server._(this._http) {
    _http.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      _sockets.add(socket);
      socket.listen((text) => _answer(socket, jsonDecode(text as String)));
    });
  }

  static Future<_Server> start() async =>
      _Server._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _http;
  final _sockets = <WebSocket>[];

  /// Izin masuk tiap permintaan sambung, urut.
  final joins = <String?>[];
  final expired = <String>{};

  /// Pesan "Subscribed to PostgreSQL" ditahan sampai [ready] dipanggil.
  var holdReady = false;
  void Function()? _ready;
  void Function(Map<String, Object?> data)? _send;

  String get url => 'http://127.0.0.1:${_http.port}';

  void _answer(WebSocket socket, Object? message) {
    final [joinRef, ref, topic, event, payload] = message! as List;
    void send(Object? ref, String event, Map<String, Object?> payload) {
      if (!_sockets.contains(socket)) return;
      socket.add(jsonEncode([joinRef, ref, topic, event, payload]));
    }

    void reply(String status, Map<String, Object?> response) =>
        send(ref, 'phx_reply', {'status': status, 'response': response});
    if (event != 'phx_join') return reply('ok', {});
    final body = payload as Map<String, Object?>;
    final token = body['access_token'] as String?;
    joins.add(token);
    if (expired.contains(token)) {
      return reply('error', {
        'reason': 'InvalidJWTToken: Token has expired 3600 seconds ago',
      });
    }
    final wanted =
        (body['config']! as Map<String, Object?>)['postgres_changes']! as List;
    final tables = [
      for (final (i, t) in wanted.indexed) {...t as Map, 'id': i + 1},
    ];
    reply('ok', {'postgres_changes': tables});
    _ready = () => socket.add(
      jsonEncode([
        joinRef,
        null,
        topic,
        'system',
        {
          'status': 'ok',
          'extension': 'postgres_changes',
          'message': 'Subscribed to PostgreSQL',
        },
      ]),
    );
    _send = (data) => socket.add(
      jsonEncode([
        joinRef,
        null,
        topic,
        'postgres_changes',
        {
          'ids': [tables.firstWhere((t) => t['table'] == data['table'])['id']],
          'data': data,
        },
      ]),
    );
    if (!holdReady) ready();
  }

  void ready() => _ready!();

  /// Mengabarkan satu baris yang diubah.
  void change(String table, Map<String, Object?> row) => _send!({
    'schema': 'public',
    'table': table,
    'commit_timestamp': '2026-12-30T00:00:00Z',
    'type': 'UPDATE',
    'columns': [
      for (final k in row.keys) {'name': k, 'type': 'text'},
    ],
    'record': row,
    'old_record': <String, Object?>{},
    'errors': null,
  });

  /// Memutus semua sambungan, seperti internet yang hilang.
  Future<void> drop() async {
    final open = [..._sockets];
    _sockets.clear();
    for (final s in open) {
      await s.close(WebSocketStatus.goingAway);
    }
  }

  Future<void> stop() async {
    await drop();
    await _http.close(force: true);
  }
}

void main() {
  late _Server server;
  late SupabaseClient client;
  late List<RealtimeChange> got;
  late int connected;
  StreamSubscription<RealtimeChange>? sub;

  setUp(() async {
    server = await _Server.start();
    client = SupabaseClient(
      server.url,
      'kunci',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    got = [];
    connected = 0;
  });

  tearDown(() async {
    await sub?.cancel();
    await client.dispose();
    await server.stop();
  });

  void listen() => sub = SupabaseRealtimeSource(
    client,
    retryAfter: const Duration(milliseconds: 100),
  ).changes(onConnected: () => connected++).listen(got.add);

  Future<void> until(bool Function() done) async {
    final limit = DateTime.now().add(const Duration(seconds: 4));
    while (!done()) {
      if (DateTime.now().isAfter(limit)) fail('Tidak terjadi dalam 4 detik.');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  test('app dibuka dengan izin masuk lama: kabar tetap sampai sesudah izinnya '
      'diperbarui', () async {
    server.expired.add('kedaluwarsa');
    await client.realtime.setAuth('kedaluwarsa');
    listen();
    await until(() => server.joins.isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(connected, 0);

    await client.realtime.setAuth('baru');
    await until(() => connected == 1);
    expect(server.joins.last, 'baru');
    server.change('join_requests', {'id': 'r-1', 'status': 'diterima'});
    await until(() => got.isNotEmpty);
    expect(got.single.table, 'join_requests');
    expect(got.single.row, {'id': 'r-1', 'status': 'diterima'});
  });

  test('app lama ditinggal lalu dibuka lagi: menyambung dengan izin baru', () async {
    listen();
    await until(() => connected == 1);
    // Yang dikerjakan supabase_flutter saat app diminimalkan lalu dibuka lagi:
    // soketnya ditutup, dibuka, dan bergabung dengan izin terakhir.
    await client.realtime.disconnect();
    server.expired.add('kunci');
    // ignore: invalid_use_of_internal_member
    await client.realtime.connect();
    for (final channel in client.realtime.channels) {
      // ignore: invalid_use_of_internal_member
      channel.forceRejoin();
    }
    await until(() => server.joins.length >= 2);
    await client.realtime.setAuth('baru');
    await until(() => connected == 2);
    expect(server.joins.last, 'baru');
  });

  test('izin yang lama sekali diperbarui: terus dicoba', () async {
    server.expired.add('kedaluwarsa');
    await client.realtime.setAuth('kedaluwarsa');
    listen();
    await until(() => server.joins.length >= 3);
    await client.realtime.setAuth('baru');
    await until(() => connected == 1);
  });

  test('tersambung baru dikabarkan sesudah server siap mengirim', () async {
    server.holdReady = true;
    listen();
    await until(() => server.joins.isNotEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(connected, 0);
    server.ready();
    await until(() => connected == 1);
    expect(server.joins, hasLength(1));
  });

  test('putus lalu tersambung lagi: dikabarkan lagi', () async {
    listen();
    await until(() => connected == 1);
    await server.drop();
    await until(() => connected == 2);
    server.change('members', {'id': 'm-1'});
    await until(() => got.isNotEmpty);
    expect(got.single.table, 'members');
  });

  test('berhenti mendengarkan: tidak menyambung lagi', () async {
    server.expired.add('kunci');
    listen();
    await until(() => server.joins.isNotEmpty);
    await sub!.cancel();
    sub = null;
    final before = server.joins.length;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(server.joins, hasLength(before));
  });
}
