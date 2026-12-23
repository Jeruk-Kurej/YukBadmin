import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/data/supabase_config.dart';
import 'package:yukbadmin/features/manage/data/manage_sync.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

class _Session extends SessionNotifier {
  @override
  SessionUser? build() =>
      const SessionUser(name: 'Pengurus', email: 'pengurus@contoh.id');

  void masuk(String email) => state = SessionUser(name: 'X', email: email);
  void keluar() => state = null;
}

/// Server tiruan. [jawab] memberi kode galat Postgres untuk satu kiriman, atau
/// null kalau diterima. `putus` meniru internet mati.
class _Server {
  String? Function(http.Request r)? jawab;
  var putus = false;
  final diterima = <String>[];

  late final client = SupabaseClient(
    'https://contoh.supabase.co',
    'kunci',
    httpClient: MockClient((r) async {
      if (putus) throw http.ClientException('putus');
      if (r.method == 'GET') return http.Response('[]', 200, request: r);
      final kode = jawab?.call(r);
      if (kode != null) {
        return http.Response(
          jsonEncode({'code': kode, 'message': 'ditolak'}),
          409,
          request: r,
        );
      }
      diterima.add('${r.method} ${r.url.path.split('/').last} ${r.body}');
      return http.Response('[]', 200, request: r);
    }),
  );
}

Future<void> _tunggu() =>
    Future<void>.delayed(const Duration(milliseconds: 150));

void main() {
  late _Server server;
  late MemoryLocalStore store;

  ProviderContainer buka() {
    final c = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(store),
        supabaseClientProvider.overrideWithValue(server.client),
        sessionProvider.overrideWith(_Session.new),
      ],
    );
    c.listen(manageProvider, (_, _) {});
    return c;
  }

  Future<ProviderContainer> denganPb() async {
    final c = buka();
    final pb = (await const SeedPbRepository().fetchAll()).first;
    c.read(manageProvider.notifier).registerPb(pb);
    await _tunggu();
    expect(server.diterima, isNotEmpty);
    server.diterima.clear();
    return c;
  }

  setUp(() {
    server = _Server();
    store = MemoryLocalStore();
  });

  test('keluar lalu masuk lagi tidak mengirim ulang seluruh PB', () async {
    final c = await denganPb();
    addTearDown(c.dispose);
    final session = c.read(sessionProvider.notifier) as _Session;
    session.keluar();
    await _tunggu();
    session.masuk('pengurus@contoh.id');
    await _tunggu();
    expect(c.read(manageProvider).pb, isNotNull);
    expect(server.diterima, isEmpty);

    // Perubahan sesudahnya tetap terkirim.
    c
        .read(manageProvider.notifier)
        .addMember(name: 'Bryan', type: MemberType.insidental);
    await _tunggu();
    expect(server.diterima.single, contains('Bryan'));
  });

  test('berganti akun tidak mengirim data akun sebelumnya', () async {
    final c = await denganPb();
    addTearDown(c.dispose);
    (c.read(sessionProvider.notifier) as _Session).masuk('lain@contoh.id');
    await _tunggu();
    expect(c.read(manageProvider).pb, isNull);
    expect(server.diterima, isEmpty);
  });

  test('satu yang ditolak tidak menahan yang lain', () async {
    final c = await denganPb();
    addTearDown(c.dispose);
    server.jawab = (r) => r.body.contains('Ditolak') ? '23514' : null;
    final n = c.read(manageProvider.notifier);
    n.addMember(name: 'Ditolak', type: MemberType.tetap);
    n.addMember(name: 'Diterima', type: MemberType.tetap);
    expect(await n.saved(), isFalse);
    expect(server.diterima.single, contains('Diterima'));
    expect(c.read(syncStatusProvider), SyncStatus.ditolak);
  });

  test('internet putus: perubahan tetap ada setelah app dibuka lagi', () async {
    final c = await denganPb();
    server.putus = true;
    final n = c.read(manageProvider.notifier);
    n.addMember(name: 'Tertunda', type: MemberType.tetap);
    expect(await n.saved(), isFalse);
    expect(c.read(syncStatusProvider), SyncStatus.tertunda);
    c.dispose();

    server.putus = false;
    final lagi = buka();
    addTearDown(lagi.dispose);
    lagi.read(manageProvider);
    await _tunggu();
    expect(server.diterima.single, contains('Tertunda'));
    expect(lagi.read(syncStatusProvider), SyncStatus.tersimpan);
  });

  test('tagihan yang sudah dibuat server tidak menghapus bukti member', () {
    const op = SyncOp(
      'dues',
      SyncKind.insert,
      {'event_id': 'e', 'member_id': 'm'},
      {
        'event_id': 'e',
        'member_id': 'm',
        'amount': 30000,
        'paid': false,
        'proof_path': null,
        'reminded_at': '2026-12-23T07:00:00Z',
      },
    );
    expect(valuesForExisting(op), {'reminded_at': '2026-12-23T07:00:00Z'});
    expect(
      SyncOp.fromJson(jsonDecode(jsonEncode(op.toJson()))).toJson(),
      op.toJson(),
    );
  });

  test('sesi masuk yang habis bukan penolakan', () {
    const izin = PostgrestException(message: 'x', code: '42501');
    expect(isRejected(izin, signedIn: false), isFalse);
    expect(isRejected(izin, signedIn: true), isTrue);
    for (final code in ['PGRST301', 'PGRST302', 'PGRST303']) {
      final token = PostgrestException(message: 'x', code: code);
      expect(isRejected(token, signedIn: true), isFalse, reason: code);
    }
  });

  test('server yang belum punya kolom, tabel, atau fungsinya menolak', () {
    for (final code in ['PGRST200', 'PGRST202', 'PGRST204', 'PGRST205']) {
      final lama = PostgrestException(message: 'x', code: code);
      expect(isRejected(lama, signedIn: true), isTrue, reason: code);
      expect(isRejected(lama, signedIn: false), isTrue, reason: code);
    }
  });

  test('kolom yang belum ada di server tidak menahan antrean', () async {
    final c = await denganPb();
    addTearDown(c.dispose);
    server.jawab = (r) => r.body.contains('Kolom') ? 'PGRST204' : null;
    final n = c.read(manageProvider.notifier);
    n.addMember(name: 'Kolom baru', type: MemberType.tetap);
    n.addMember(name: 'Sesudahnya', type: MemberType.tetap);
    expect(await n.saved(), isFalse);
    expect(server.diterima.single, contains('Sesudahnya'));
    expect(c.read(syncStatusProvider), SyncStatus.ditolak);
  });
}
