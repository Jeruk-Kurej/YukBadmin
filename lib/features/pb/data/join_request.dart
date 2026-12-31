import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/local_store.dart';
import '../../manage/data/manage_models.dart' show normalizeWhatsapp;
import 'pb_models.dart';

/// Status permintaan gabung PB.
enum JoinRequestStatus {
  menunggu('Menunggu diterima'),
  diterima('Diterima'),
  ditolak('Permintaan ditolak'),
  dibatalkan('Dibatalkan');

  const JoinRequestStatus(this.label);
  final String label;
}

/// Permintaan gabung dari pemain ke pengurus PB. Dikirim setelah sepakat
/// lewat WhatsApp atau karena pemain sudah lama main di PB itu.
class JoinRequest {
  const JoinRequest({
    required this.id,
    required this.pbId,
    required this.account,
    required this.name,
    required this.whatsapp,
    this.level,
    this.status = JoinRequestStatus.menunggu,
    this.memberId,
    required this.createdAt,
    this.decidedAt,
  });

  final String id;
  final String pbId;

  /// Penanda akun pemain: email di mode lokal, id Supabase Auth di server.
  final String account;
  final String name;

  /// Nomor ternormalisasi (62...).
  final String whatsapp;
  final Level? level;
  final JoinRequestStatus status;

  /// Catatan member yang tertaut setelah diterima.
  final String? memberId;
  final DateTime createdAt;

  /// Kapan diterima, ditolak, atau dibatalkan.
  final DateTime? decidedAt;

  JoinRequest copyWith({
    JoinRequestStatus? status,
    String? memberId,
    DateTime? decidedAt,
  }) => JoinRequest(
    id: id,
    pbId: pbId,
    account: account,
    name: name,
    whatsapp: whatsapp,
    level: level,
    status: status ?? this.status,
    memberId: memberId ?? this.memberId,
    createdAt: createdAt,
    decidedAt: decidedAt ?? this.decidedAt,
  );
}

Map<String, Object?> joinRequestToJson(JoinRequest r) => {
  'id': r.id,
  'pbId': r.pbId,
  'account': r.account,
  'name': r.name,
  'whatsapp': r.whatsapp,
  'level': r.level?.name,
  'status': r.status.name,
  'memberId': r.memberId,
  'createdAt': r.createdAt.toIso8601String(),
  'decidedAt': ?r.decidedAt?.toIso8601String(),
};

JoinRequest joinRequestFromJson(Object? json) {
  final m = json! as Map<String, Object?>;
  return JoinRequest(
    id: m['id']! as String,
    pbId: m['pbId']! as String,
    account: m['account']! as String,
    name: m['name']! as String,
    whatsapp: m['whatsapp']! as String,
    level: m['level'] == null
        ? null
        : Level.values.byName(m['level']! as String),
    status: JoinRequestStatus.values.byName(m['status']! as String),
    memberId: m['memberId'] as String?,
    createdAt: DateTime.parse(m['createdAt']! as String),
    decidedAt: DateTime.tryParse(m['decidedAt'] as String? ?? ''),
  );
}

/// Baris `join_requests` di Supabase ke [JoinRequest].
JoinRequest joinRequestFromRow(Map<String, dynamic> r) => JoinRequest(
  id: r['id'] as String,
  pbId: r['pb_id'] as String,
  account: r['user_id'] as String,
  name: r['name'] as String,
  whatsapp: r['whatsapp'] as String,
  level: r['level'] == null ? null : Level.values.byName(r['level'] as String),
  status: JoinRequestStatus.values.byName(r['status'] as String),
  memberId: r['member_id'] as String?,
  createdAt: DateTime.parse(r['created_at'] as String),
  decidedAt: DateTime.tryParse(r['decided_at'] as String? ?? ''),
);

/// Sumber data permintaan gabung. Layar hanya mengenal antarmuka ini.
abstract interface class JoinRequestRepository {
  /// Penanda akun yang sedang masuk, atau null.
  String? get account;

  /// Permintaan yang terlihat oleh akun ini: miliknya sendiri, dan milik
  /// PB yang ia urus.
  Future<List<JoinRequest>> fetch();

  Future<JoinRequest> create({
    required String pbId,
    required String name,
    required String whatsapp,
    Level? level,
  });

  Future<void> cancel(String id);
  Future<void> decline(String id);

  /// Menerima permintaan. [memberId] diisi untuk menautkan ke catatan member
  /// yang sudah ada; kosong untuk membuat member baru. Mengembalikan id
  /// catatan member.
  Future<String> accept(
    String id, {
    String? memberId,
    required MemberType type,
  });
}

/// Mode lokal: semua permintaan disimpan bersama di HP ini (bukan per
/// akun), supaya alur gabung bisa dicoba dengan dua akun di satu HP.
/// Pembuatan member dan penautan dilakukan oleh `ManageNotifier`.
class LocalJoinRequestRepository implements JoinRequestRepository {
  LocalJoinRequestRepository(this.store, this.email, this.now);

  final LocalStore store;
  final String? email;
  final DateTime Function() now;

  static const key = 'v1.joinRequests';
  static final _random = Random();

  @override
  String? get account => email?.toLowerCase();

  List<JoinRequest> _all() => readCached(
    store,
    key,
    (j) => [for (final x in j! as List) joinRequestFromJson(x)],
    const <JoinRequest>[],
  );

  void _save(List<JoinRequest> all) =>
      writeCached(store, key, [for (final r in all) joinRequestToJson(r)]);

  void _decide(String id, JoinRequestStatus status, [String? memberId]) =>
      _save([
        for (final r in _all())
          if (r.id == id)
            r.copyWith(status: status, memberId: memberId, decidedAt: now())
          else
            r,
      ]);

  /// Membuang permintaan gabung milik akun ini saat akunnya dihapus.
  void forget() => _save([
    for (final r in _all())
      if (r.account != account) r,
  ]);

  @override
  Future<List<JoinRequest>> fetch() async => _all();

  @override
  Future<JoinRequest> create({
    required String pbId,
    required String name,
    required String whatsapp,
    Level? level,
  }) async {
    final me = account;
    if (me == null) throw StateError('Masuk dulu untuk minta gabung.');
    final all = _all();
    final pending = all.any(
      (r) =>
          r.pbId == pbId &&
          r.account == me &&
          r.status == JoinRequestStatus.menunggu,
    );
    if (pending) throw StateError('Permintaanmu masih menunggu.');
    final request = JoinRequest(
      id: 'jr-${now().microsecondsSinceEpoch}-${_random.nextInt(1 << 32)}',
      pbId: pbId,
      account: me,
      name: name.trim(),
      whatsapp: normalizeWhatsapp(whatsapp) ?? whatsapp,
      level: level,
      createdAt: now(),
    );
    _save([...all, request]);
    return request;
  }

  @override
  Future<void> cancel(String id) async =>
      _decide(id, JoinRequestStatus.dibatalkan);

  @override
  Future<void> decline(String id) async =>
      _decide(id, JoinRequestStatus.ditolak);

  /// Di mode lokal id member dibuat oleh pemanggil; nilai [memberId] wajib.
  @override
  Future<String> accept(
    String id, {
    String? memberId,
    required MemberType type,
  }) async {
    if (memberId == null) throw ArgumentError('memberId wajib di mode lokal');
    _decide(id, JoinRequestStatus.diterima, memberId);
    return memberId;
  }
}

/// Pesan galat untuk pengguna. Penolakan dari fungsi server sudah berbahasa
/// Indonesia; sisanya biasanya soal koneksi.
String joinRequestError(Object error) => error is PostgrestException
    ? error.message
    : 'Belum tersimpan. Periksa koneksi lalu coba lagi.';

/// Mode Supabase: tabel `join_requests` dan fungsi terima/tolak/batal.
class SupabaseJoinRequestRepository implements JoinRequestRepository {
  const SupabaseJoinRequestRepository(this.client);
  final SupabaseClient client;

  @override
  String? get account => client.auth.currentUser?.id;

  @override
  Future<List<JoinRequest>> fetch() async {
    final rows = await client
        .from('join_requests')
        .select()
        .order('created_at', ascending: false);
    return [for (final r in rows) joinRequestFromRow(r)];
  }

  @override
  Future<JoinRequest> create({
    required String pbId,
    required String name,
    required String whatsapp,
    Level? level,
  }) async {
    final row = await client
        .from('join_requests')
        .insert({
          'pb_id': pbId,
          'name': name.trim(),
          'whatsapp': normalizeWhatsapp(whatsapp) ?? whatsapp,
          'level': level?.name,
        })
        .select()
        .single();
    return joinRequestFromRow(row);
  }

  @override
  Future<void> cancel(String id) =>
      client.rpc('cancel_join_request', params: {'p_request': id});

  @override
  Future<void> decline(String id) =>
      client.rpc('decline_join_request', params: {'p_request': id});

  @override
  Future<String> accept(
    String id, {
    String? memberId,
    required MemberType type,
  }) async {
    final result = await client.rpc(
      'accept_join_request',
      params: {'p_request': id, 'p_member': memberId, 'p_type': type.name},
    );
    return result as String;
  }
}
