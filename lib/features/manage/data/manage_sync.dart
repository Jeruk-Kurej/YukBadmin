import 'dart:async' show TimeoutException;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/widgets/photo.dart' show storagePrefix;

import '../../pb/data/pb_models.dart';
import '../../pb/data/supabase_pb_repository.dart' show pbFromRow;
import 'manage_codec.dart';
import 'manage_models.dart';

/// Baris tabel Supabase, dikelompokkan per tabel lalu per primary key.
typedef TableRows = Map<String, Map<String, Map<String, Object?>>>;

/// Urutan tabel dari induk ke anak. Insert dan update mengikuti urutan ini,
/// hapus kebalikannya.
const syncTables = [
  'pbs',
  'pb_private',
  'members',
  'session_events',
  'attendance',
  'rsvps',
  'dues',
  'session_expenses',
  'pb_managers',
];

/// Kolom primary key tiap tabel.
const _keys = {
  'pbs': ['id'],
  'pb_private': ['pb_id'],
  'members': ['id'],
  'session_events': ['id'],
  'attendance': ['event_id', 'member_id'],
  'rsvps': ['event_id', 'member_id'],
  'dues': ['event_id', 'member_id'],
  'session_expenses': ['id'],
  'pb_managers': ['id'],
};

String _two(int n) => n.toString().padLeft(2, '0');

/// [ManageState] sebagai baris tabel Supabase. `user_id` member tidak pernah
/// dikirim: penautan hanya lewat permintaan gabung. Foto member yang punya
/// akun juga tidak: server mengisinya dari foto profil akun itu, dan salinan
/// lama di HP pengurus tidak boleh menimpanya.
TableRows manageRows(ManageState s) {
  final pb = s.pb;
  final rows = <String, Map<String, Map<String, Object?>>>{
    for (final t in syncTables) t: {},
  };
  if (pb == null) return rows;
  rows['pbs']![pb.id] = {
    'id': pb.id,
    'name': pb.name,
    'venue': pb.venue,
    'district': pb.district,
    'area': pb.area,
    'quota': pb.quota,
    'min_level': pb.minLevel.name,
    'max_level': pb.maxLevel.name,
    'member_types': [for (final t in pb.memberTypes) t.name],
    'fee_per_session': pb.feePerSession,
    'monthly_fee': pb.monthlyFee,
    'about': pb.about,
    'rules': pb.rules,
    'manager_name': pb.manager.name,
    'manager_whatsapp': pb.manager.whatsapp,
    'open_for_new_members': pb.openForNewMembers,
    'art_seed': pb.artSeed,
    'latitude': pb.latitude,
    'longitude': pb.longitude,
    'founded_year': pb.foundedYear,
    'level_test': pb.levelTest,
    'logo_url': _remote(pb.logoPath),
    'photo_urls': [for (final p in pb.photoPaths) ?_remote(p)],
    'dues_system': duesSystemToJson(s.duesSystem),
    'courts': pb.courts,
    'fee_covers': pb.feeCovers.isEmpty
        ? null
        : [for (final item in pb.feeCovers) item.name],
    'coach_fee': pb.coachFee,
  };
  rows['pb_private']![pb.id] = {'pb_id': pb.id, 'payment_info': pb.paymentInfo};
  for (final m in s.members) {
    rows['members']![m.id] = {
      'id': m.id,
      'pb_id': pb.id,
      'name': m.name,
      'type': m.type.name,
      'level': m.level?.name,
      'whatsapp': m.whatsapp,
      if (m.account == null) 'photo_url': _remote(m.photoPath),
    };
  }
  for (final e in s.events) {
    final json = eventToJson(e);
    rows['session_events']![e.id] = {
      'id': e.id,
      'pb_id': pb.id,
      'title': e.title,
      'start_at': e.start.toUtc().toIso8601String(),
      'duration_minutes': e.durationMinutes,
      'venue': e.venue,
      'courts': e.courts,
      'attendance_saved': e.attendanceSaved,
      'bills_sent': e.billsSent,
      'quota': e.quota,
      'usage': json['usage'],
      'matches': json['matches'],
      'coach_fee': e.coachFee,
    };
    for (final m in e.attendees) {
      rows['attendance']!['${e.id}|$m'] = {'event_id': e.id, 'member_id': m};
    }
    for (final r in e.rsvps.entries) {
      rows['rsvps']!['${e.id}|${r.key}'] = {
        'event_id': e.id,
        'member_id': r.key,
        'status': r.value.name,
      };
    }
    for (final d in e.dues.entries) {
      rows['dues']!['${e.id}|${d.key}'] = {
        'event_id': e.id,
        'member_id': d.key,
        ..._dueColumns(d.value),
      };
    }
    for (final x in e.expenses) {
      rows['session_expenses']![x.id] = {
        'id': x.id,
        'event_id': e.id,
        'kind': x.kind.name,
        'amount': x.amount,
        'note': x.note,
        'created_at': x.at.toUtc().toIso8601String(),
      };
    }
  }
  for (final c in s.coManagers) {
    rows['pb_managers']![c.id] = {
      'id': c.id,
      'pb_id': pb.id,
      'role': 'pengurus',
      'status': c.status.name,
      'name': c.name,
      'whatsapp': c.whatsapp,
    };
  }
  return rows;
}

/// Path bukti di bucket `bukti-transfer` (tanpa awalan) untuk kolom
/// `proof_path`.
String? _storagePath(String? path) {
  const bucket = '${storagePrefix}bukti-transfer/';
  if (path == null) return null;
  return path.startsWith(bucket) ? path.substring(bucket.length) : path;
}

/// Hanya alamat web yang dikirim; path berkas di HP tidak berarti di HP lain.
String? _remote(String? path) =>
    path != null && path.startsWith('http') ? path : null;

Map<String, Object?> _dueColumns(Due d) => {
  'amount': d.amount,
  'paid': d.paid,
  'transferred': d.transferred,
  'paid_at': d.paidAt?.toUtc().toIso8601String(),
  'cancelled_at': d.cancelledAt?.toUtc().toIso8601String(),
  'reminded_at': d.remindedAt?.toUtc().toIso8601String(),
  'received': d.received,
  'received_at': d.receivedAt?.toUtc().toIso8601String(),
  'part_proofs': [for (final p in d.partProofs) _storagePath(p)],
  'proof_path': _storagePath(d.proof?.path),
  'proof_status': d.proof?.status.name,
  'proof_reason': d.proof?.reason,
  'proof_sent_at': d.proof?.sentAt.toUtc().toIso8601String(),
  'refund_status': d.refund?.status.name,
  'refund_cancelled_at': d.refund?.cancelledAt.toUtc().toIso8601String(),
  'refund_reason': d.refund?.reason,
  'refund_requested': d.refund?.requested ?? false,
  'refund_rejected': d.refund?.rejected ?? false,
  'refund_done_at': d.refund?.doneAt?.toUtc().toIso8601String(),
  'remind_next_at': d.remindNextAt?.toUtc().toIso8601String(),
  'remind_every_days': d.remindEveryDays,
};

/// Kolom pengingat otomatis. Dikirim terpisah dari kolom iuran lain, supaya
/// server yang belum mengenalnya tidak ikut menolak status bayarnya.
const _reminderColumns = {'remind_next_at', 'remind_every_days'};

/// Kolom uang yang masuk sebagian. Di iuran baru tidak dikirim selama masih
/// kosong, supaya server yang belum mengenalnya tidak menolak iurannya. Saat
/// berubah justru harus satu kiriman dengan kolom buktinya: kalau ditolak,
/// buktinya tetap menunggu dicek.
const _partialColumns = {'received', 'received_at', 'part_proofs'};

/// Cara bayar tanpa bukti. Dikirim terpisah, supaya server yang belum
/// mengenalnya tetap menerima status lunasnya.
const _methodColumn = 'transferred';

/// Kolom dari migrasi yang lebih baru daripada tabelnya. Dikirim terpisah dan
/// hanya kalau berubah, supaya server yang belum mengenalnya tetap menerima
/// kolom yang lain.
const _laterColumns = {
  'pbs': {'courts', 'fee_covers', 'coach_fee'},
  'session_events': {'coach_fee'},
};

/// Tagihannya sudah beres, jadi server mengosongkan jadwalnya sendiri.
bool _reminderEnded(Map<String, Object?> due) =>
    due['paid'] == true ||
    due['cancelled_at'] != null ||
    due['refund_status'] != null ||
    due['amount'] == 0;

/// Perubahan jadwal pengingat satu iuran, atau null kalau tidak ada.
SyncOp? _reminderOp(
  Map<String, Object?> key,
  Map<String, Object?>? before,
  Map<String, Object?> after,
) {
  if (_reminderEnded(after)) return null;
  final values = {for (final c in _reminderColumns) c: after[c]};
  if (values.entries.every((v) => v.value == before?[v.key])) return null;
  // Waktu dan pengulangan selalu sepasang.
  return SyncOp('dues', SyncKind.update, key, values);
}

enum SyncKind { insert, update, delete }

/// Satu perubahan untuk satu baris.
class SyncOp {
  const SyncOp(this.table, this.kind, this.key, [this.values = const {}]);

  final String table;
  final SyncKind kind;

  /// Nilai primary key.
  final Map<String, Object?> key;

  /// Kolom yang dikirim (semua untuk insert, yang berubah saja untuk update).
  final Map<String, Object?> values;

  Map<String, Object?> toJson() => {
    'table': table,
    'kind': kind.name,
    'key': key,
    'values': values,
  };

  static SyncOp fromJson(Object? json) {
    final m = json! as Map<String, Object?>;
    return SyncOp(
      m['table']! as String,
      SyncKind.values.byName(m['kind']! as String),
      (m['key']! as Map).cast<String, Object?>(),
      (m['values']! as Map).cast<String, Object?>(),
    );
  }

  @override
  String toString() => '$kind $table $key $values';
}

/// Batas tunggu satu kiriman, supaya sambungan yang macet tidak menahan
/// antrean selamanya.
const syncTimeout = Duration(seconds: 20);

/// True kalau server menolak isi perubahannya, jadi mencobanya lagi percuma.
/// Internet putus, server sibuk, dan sesi masuk yang kedaluwarsa bukan
/// penolakan: perubahannya tetap disimpan.
bool isRejected(Object error, {required bool signedIn}) {
  if (error is TimeoutException || error is! PostgrestException) return false;
  final code = error.code ?? '';
  // Izin ditolak saat sesi habis berarti perlu masuk lagi, bukan salah isi.
  if (code == '42501') return signedIn;
  // Server belum punya hubungan, fungsi, kolom, atau tabelnya. Tanpa ini satu
  // perubahan menahan semua yang mengantre di belakangnya.
  if (const {'PGRST200', 'PGRST202', 'PGRST204', 'PGRST205'}.contains(code)) {
    return true;
  }
  return RegExp(r'^(22|23|42|P0)[0-9A-Z]{3}$').hasMatch(code);
}

/// Yang tetap perlu dikirim saat barisnya ternyata sudah ada di server,
/// misalnya tagihan yang dibuat server waktu member menekan Ikut. Untuk
/// tagihan hanya kolom yang diisi pengurus, supaya bukti transfer dari member
/// tidak terhapus.
Map<String, Object?> valuesForExisting(SyncOp op) => {
  for (final v in op.values.entries)
    if (!op.key.containsKey(v.key) &&
        (op.table != 'dues' ||
            (v.key != 'amount' && v.value != null && v.value != false)))
      v.key: v.value,
};

bool _same(Object? a, Object? b) {
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_same(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !_same(a[k], b[k])) return false;
    }
    return true;
  }
  return a == b;
}

/// [a] dan [b] tanpa isi yang objeknya persis sama di keduanya.
(List<T>, List<T>) _withoutShared<T extends Object>(List<T> a, List<T> b) {
  if (identical(a, b)) return (<T>[], <T>[]);
  final shared = (Set<T>.identity()..addAll(a)).intersection(
    Set<T>.identity()..addAll(b),
  );
  return (
    [
      for (final x in a)
        if (!shared.contains(x)) x,
    ],
    [
      for (final x in b)
        if (!shared.contains(x)) x,
    ],
  );
}

/// Perubahan yang perlu dikirim supaya server sama dengan [after]. Update
/// hanya berisi kolom yang berubah, supaya kolom yang diisi member dari HP
/// lain (bukti transfer, pengajuan pengembalian) tidak tertimpa salinan
/// lama pengurus.
///
/// Dipanggil tiap pengurus mengubah sesuatu, sedangkan PB lama punya ratusan
/// sesi. Sesi dan member yang tidak disentuh masih objek yang sama, jadi
/// barisnya tidak perlu dihitung dan dibandingkan.
List<SyncOp> diffManage(ManageState before, ManageState after) {
  if (before.pb?.id == after.pb?.id) {
    final (oldEvents, newEvents) = _withoutShared(before.events, after.events);
    final (oldMembers, newMembers) = _withoutShared(
      before.members,
      after.members,
    );
    before = before.copyWith(events: oldEvents, members: oldMembers);
    after = after.copyWith(events: newEvents, members: newMembers);
  }
  final a = manageRows(before);
  final b = manageRows(after);
  final upserts = <SyncOp>[];
  final deletes = <SyncOp>[];
  for (final table in syncTables) {
    final keyCols = _keys[table]!;
    final old = a[table]!;
    final now = b[table]!;
    final later = _laterColumns[table] ?? const <String>{};
    // Menyusul sesudah semua barisnya, supaya kiriman yang sejenis berdampingan
    // dan bisa digabung.
    final methods = <SyncOp>[];
    final reminders = <SyncOp>[];
    final additions = <SyncOp>[];
    for (final entry in now.entries) {
      final prev = old[entry.key];
      final key = {for (final k in keyCols) k: entry.value[k]};
      final values = {
        for (final c in entry.value.entries)
          if (!_reminderColumns.contains(c.key) &&
              c.key != _methodColumn &&
              !later.contains(c.key))
            c.key: c.value,
      };
      if (prev == null) {
        if (values['received'] == 0) {
          values.removeWhere((c, _) => _partialColumns.contains(c));
        }
        upserts.add(SyncOp(table, SyncKind.insert, key, values));
      } else {
        final changed = {
          for (final c in values.entries)
            if (!keyCols.contains(c.key) && !_same(prev[c.key], c.value))
              c.key: c.value,
        };
        if (changed.isNotEmpty) {
          upserts.add(SyncOp(table, SyncKind.update, key, changed));
        }
      }
      final added = {
        for (final c in later)
          if (!_same(prev?[c], entry.value[c])) c: entry.value[c],
      };
      if (added.isNotEmpty) {
        additions.add(SyncOp(table, SyncKind.update, key, added));
      }
      // Sesudah status bayarnya: jadwal yang dipasang selagi masih lunas akan
      // langsung dikosongkan server.
      if (table == 'dues') {
        final transferred = entry.value[_methodColumn];
        if (transferred != (prev?[_methodColumn] ?? false)) {
          methods.add(
            SyncOp(table, SyncKind.update, key, {_methodColumn: transferred}),
          );
        }
        if (_reminderOp(key, prev, entry.value) case final op?) {
          reminders.add(op);
        }
      }
    }
    upserts
      ..addAll(additions)
      ..addAll(methods)
      ..addAll(reminders);
    for (final entry in old.entries) {
      if (now.containsKey(entry.key)) continue;
      // pb_private ikut terhapus bersama PB (cascade).
      if (table == 'pb_private') continue;
      deletes.add(
        SyncOp(table, SyncKind.delete, {
          for (final k in keyCols) k: entry.value[k],
        }),
      );
    }
  }
  final sessionsChanged =
      before.pb != null &&
      after.pb != null &&
      !_same(_sessionRows(before.pb!), _sessionRows(after.pb!));
  final newPb = before.pb?.id != after.pb?.id && after.pb != null;
  return [
    ...upserts,
    if (after.pb != null && (sessionsChanged || newPb))
      SyncOp(
        'pb_sessions',
        SyncKind.update,
        {'pb_id': after.pb!.id},
        {'rows': _sessionRows(after.pb!)},
      ),
    ...deletes.reversed,
  ];
}

List<Map<String, Object?>> _sessionRows(Pb pb) => [
  for (final s in pb.sessions)
    {
      'pb_id': pb.id,
      'weekday': s.weekday,
      'start_time': '${_two(s.startHour)}:${_two(s.startMinute)}',
      'end_time': '${_two(s.endHour)}:${_two(s.endMinute)}',
      'venue': s.venue,
    },
];

/// Paling banyak baris dalam satu kiriman.
const maxBatch = 50;

const _batchTables = {
  'members',
  'session_events',
  'attendance',
  'rsvps',
  'dues',
  'session_expenses',
};

/// Dikirim sendiri. Urutan daftar tunggu mengikuti waktu masuknya di server,
/// dan yang masuk dalam satu kiriman waktunya sama.
bool _alone(SyncOp op) =>
    !_batchTables.contains(op.table) ||
    (op.table == 'rsvps' && op.values['status'] == 'tunggu');

/// Perubahan di depan [queue] yang bisa jalan dalam satu kiriman, supaya
/// kehadiran 27 orang tidak menjadi puluhan kiriman di sinyal lemah.
///
/// Baris baru harus berkolom sama. Yang diubah harus berisi sama dan, seperti
/// yang dihapus, cukup dibedakan satu kolom kunci: satu sesi untuk banyak
/// orang, atau satu orang di banyak sesi.
List<SyncOp> nextBatch(List<SyncOp> queue) {
  final first = queue.first;
  final batch = [first];
  if (_alone(first)) return batch;
  String? varying;
  for (final op in queue.skip(1)) {
    if (batch.length == maxBatch ||
        op.table != first.table ||
        op.kind != first.kind ||
        _alone(op)) {
      break;
    }
    if (op.kind == SyncKind.insert) {
      if (op.values.length != first.values.length ||
          !op.values.keys.every(first.values.containsKey)) {
        break;
      }
    } else {
      final different = [
        for (final k in op.key.entries)
          if (k.value != first.key[k.key]) k.key,
      ];
      if (different.length != 1 ||
          different.single != (varying ??= different.single) ||
          !_same(op.values, first.values)) {
        break;
      }
    }
    batch.add(op);
  }
  return batch;
}

/// Mengirim perubahan ke Supabase berurutan, yang sejenis digabung (lihat
/// [nextBatch]). Melempar galat kalau satu kiriman gagal; pemanggil menyimpan
/// sisanya untuk dicoba lagi.
Future<void> pushOps(SupabaseClient client, List<SyncOp> ops) async {
  var rest = ops;
  while (rest.isNotEmpty) {
    final batch = nextBatch(rest);
    await (batch.length == 1
        ? _pushOne(client, batch.single)
        : _pushBatch(client, batch));
    rest = rest.sublist(batch.length);
  }
}

Future<void> _pushBatch(SupabaseClient client, List<SyncOp> batch) async {
  final first = batch.first;
  final table = client.from(first.table);
  if (first.kind == SyncKind.insert) {
    final keys = _keys[first.table]!;
    String keyOf(Map<String, Object?> row) =>
        [for (final k in keys) row[k]].join('|');
    final added = await table
        .upsert(
          [for (final op in batch) op.values],
          onConflict: keys.join(','),
          ignoreDuplicates: true,
        )
        .select(keys.join(','));
    // Yang tidak dikembalikan sudah ada di server.
    final fresh = {for (final row in added) keyOf(row)};
    return pushOps(client, [
      for (final op in batch)
        if (!fresh.contains(keyOf(op.key)))
          if (valuesForExisting(op) case final values when values.isNotEmpty)
            SyncOp(op.table, SyncKind.update, op.key, values),
    ]);
  }
  var query = first.kind == SyncKind.update
      ? table.update(first.values)
      : table.delete();
  for (final column in first.key.keys) {
    final values = {for (final op in batch) op.key[column]!};
    query = values.length == 1
        ? query.eq(column, values.single)
        : query.inFilter(column, [...values]);
  }
  await query;
}

Future<void> _pushOne(SupabaseClient client, SyncOp op) async {
  if (op.table == 'pb_sessions') {
    final pbId = op.key['pb_id']! as String;
    await client.from('pb_sessions').delete().eq('pb_id', pbId);
    final rows = op.values['rows']! as List;
    if (rows.isNotEmpty) await client.from('pb_sessions').insert(rows);
    return;
  }
  switch (op.kind) {
    case SyncKind.insert:
      if (op.table == 'pb_private') {
        // Baris pb_private dibuat otomatis saat PB dibuat.
        await _match(
          client.from('pb_private').update({
            'payment_info': op.values['payment_info'],
          }),
          op.key,
        );
      } else {
        try {
          await client.from(op.table).insert(op.values);
        } on PostgrestException catch (error) {
          if (error.code != '23505') rethrow;
          final values = valuesForExisting(op);
          if (values.isNotEmpty) {
            await _match(client.from(op.table).update(values), op.key);
          }
        }
      }
    case SyncKind.update:
      await _match(client.from(op.table).update(op.values), op.key);
    case SyncKind.delete:
      await _match(client.from(op.table).delete(), op.key);
  }
}

Future<void> _match(
  PostgrestFilterBuilder<dynamic> q,
  Map<String, Object?> key,
) {
  var query = q;
  for (final k in key.entries) {
    query = query.eq(k.key, k.value!);
  }
  return query;
}

/// Satu PB yang diurus akun ini, untuk pemilih PB.
class ManagedPb {
  const ManagedPb({
    required this.id,
    required this.name,
    required this.owner,
    this.newOwner = false,
    this.synced = false,
  });

  final String id;
  final String name;

  /// Pemilik PB, bukan pengurus undangan.
  final bool owner;

  /// Pemilik yang baru menerima PB ini dan belum mengisi nomor WhatsApp-nya.
  final bool newOwner;

  /// Pernah datang dari server. PB yang baru didaftarkan di HP ini dan belum
  /// tentu diterima server: false.
  final bool synced;

  String get roleLabel => owner ? 'Pemilik' : 'Pengurus';

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'owner': owner,
    'newOwner': newOwner,
    'synced': synced,
  };

  static ManagedPb fromJson(Object? json) {
    final m = json! as Map<String, Object?>;
    return ManagedPb(
      id: m['id']! as String,
      name: m['name']! as String,
      owner: m['owner']! as bool,
      newOwner: (m['newOwner'] as bool?) ?? false,
      synced: (m['synced'] as bool?) ?? false,
    );
  }
}

/// Semua PB yang diurus akun ini, urut nama.
Future<List<ManagedPb>> loadManagedPbs(SupabaseClient client) async {
  final uid = client.auth.currentUser?.id;
  if (uid == null) return const [];
  final rows = await client
      .from('pb_managers')
      .select('pb_id, role, pbs(name, manager_whatsapp)')
      .eq('user_id', uid)
      .eq('status', 'aktif');
  return [
    for (final r in rows)
      ManagedPb(
        id: r['pb_id'] as String,
        name: (r['pbs'] as Map?)?['name'] as String? ?? 'PB',
        owner: r['role'] == 'pemilik',
        newOwner:
            r['role'] == 'pemilik' &&
            (r['pbs'] as Map?)?['manager_whatsapp'] == '',
        synced: true,
      ),
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// Cara bayar dari baris `pb_private` yang ikut diambil bersama PB-nya.
String? paymentInfoFromRow(Object? private) => switch (private) {
  final Map<Object?, Object?> row => row['payment_info'] as String?,
  [final Map<Object?, Object?> row, ...] => row['payment_info'] as String?,
  _ => null,
};

/// Batas tunggu memuat data PB. Lebih longgar daripada [syncTimeout], karena
/// riwayat PB besar butuh waktu di sinyal lemah.
const loadTimeout = Duration(seconds: 90);

/// Paling banyak sesi yang diminta menurut id-nya. Kalau yang berubah lebih
/// dari ini, lebih ringan mengunduh semuanya sekali jalan, dan alamat yang
/// terlalu panjang bisa ditolak server.
const maxEventIds = 60;

/// Kolom sesi yang diminta, mulai dari yang memakai migrasi terbaru. Server
/// yang belum menjalankannya ditanya lagi tanpa kolom itu.
///
/// Pengeluaran hanya untuk pengurus ([manager]).
List<String> _eventSelects(String extra, {required bool manager}) {
  const base = '*, attendance(member_id), dues(*)';
  const rsvp = 'member_id, status, queued_at, promoted_at';
  const spent = 'session_expenses(id, kind, amount, note, created_at)';
  return [
    if (manager)
      '$base, rsvps($rsvp, added_at), $spent, $extra', // 20261230110000
    '$base, rsvps($rsvp, added_at), $extra', // 20261230100000
    '$base, rsvps($rsvp), $extra', // 20261226110000
    '$base, rsvps($rsvp)',
  ];
}

/// Baris sesi PB [pbId] beserta kehadiran, jawaban, dan iurannya; semuanya,
/// atau hanya [ids]. Dengan [memberId], hanya baris milik member itu yang
/// ikut: pengurus boleh membaca baris semua orang.
///
/// [extra] adalah kolom hitungan dari migrasi 20261226110000.
Future<PostgrestList> eventRows(
  SupabaseClient client,
  String pbId, {
  Set<String>? ids,
  String? memberId,
  String extra = 'revision',
}) async {
  Future<PostgrestList> ask(String columns) async {
    var query = client.from('session_events').select(columns).eq('pb_id', pbId);
    if (ids != null) query = query.inFilter('id', [...ids]);
    if (memberId != null) {
      for (final table in const ['attendance', 'rsvps', 'dues']) {
        query = query.eq('$table.member_id', memberId);
      }
    }
    return query.order('start_at');
  }

  final selects = _eventSelects(extra, manager: memberId == null);
  for (final columns in selects.take(selects.length - 1)) {
    try {
      return await ask(columns);
    } on PostgrestException catch (error) {
      // Kolom atau tabelnya belum ada.
      if (!const {'42703', 'PGRST200'}.contains(error.code)) rethrow;
    }
  }
  return ask(selects.last);
}

/// Penanda versi semua sesi PB [pbId], menurut id sesinya.
Future<Map<String, String>> eventRevisions(
  SupabaseClient client,
  String pbId,
) async {
  final rows = await client
      .from('session_events')
      .select('id, revision')
      .eq('pb_id', pbId);
  return {for (final r in rows) r['id'] as String: r['revision'] as String};
}

/// Sesi satu PB yang sudah sama dengan server, urut waktu.
///
/// [known] adalah sesi yang sudah ada di HP. Yang penanda versinya masih sama
/// dipakai lagi, supaya satu tanda lunas tidak mengunduh ulang riwayat
/// setahun. Dengan [only], hanya sesi itu yang ditanyakan ke server.
Future<List<SessionEvent>> refreshEvents({
  required List<SessionEvent> known,
  required Set<String>? only,
  required Future<Map<String, String>> Function() revisions,
  required Future<List<SessionEvent>> Function(Set<String>? ids) fetch,
}) async {
  if (only != null && only.length <= maxEventIds) {
    final fresh = await fetch(only);
    return _byStart([
      for (final e in known)
        if (!only.contains(e.id)) e,
      ...fresh,
    ]);
  }
  final have = {
    for (final e in known)
      if (e.revision != null) e.id: e,
  };
  if (have.isEmpty) return fetch(null);
  // Versinya ditanyakan sebelum sesinya. Kalau dibalik, perubahan di sela
  // keduanya tercatat sebagai sudah diunduh.
  final latest = await revisions();
  final changed = {
    for (final r in latest.entries)
      if (have[r.key]?.revision != r.value) r.key,
  };
  if (changed.length > maxEventIds) return fetch(null);
  final fresh = changed.isEmpty ? const <SessionEvent>[] : await fetch(changed);
  return _byStart([
    for (final id in latest.keys)
      if (!changed.contains(id)) have[id]!,
    ...fresh,
  ]);
}

List<SessionEvent> _byStart(List<SessionEvent> events) => events
  ..sort((a, b) {
    final order = a.start.compareTo(b.start);
    return order == 0 ? a.id.compareTo(b.id) : order;
  });

/// Sesi PB [pbId] untuk pengurusnya. Lihat [refreshEvents].
Future<List<SessionEvent>> loadEvents(
  SupabaseClient client,
  String pbId, {
  List<SessionEvent> known = const [],
  Set<String>? only,
}) => refreshEvents(
  known: known,
  only: only,
  revisions: () => eventRevisions(client, pbId),
  fetch: (ids) async => [
    for (final r in await eventRows(client, pbId, ids: ids)) eventFromRow(r),
  ],
);

PostgrestFilterBuilder<PostgrestList> _pbQuery(
  SupabaseClient client,
  String pbId,
) => client
    .from('pbs')
    .select('*, pb_sessions(*), pb_private(payment_info)')
    .eq('id', pbId);

Pb _managedPb(PostgrestMap row, int memberCount) {
  final pb = pbFromRow(row);
  return Pb(
    id: pb.id,
    name: pb.name,
    venue: pb.venue,
    district: pb.district,
    area: pb.area,
    memberCount: memberCount,
    quota: pb.quota,
    minLevel: pb.minLevel,
    maxLevel: pb.maxLevel,
    memberTypes: pb.memberTypes,
    feePerSession: pb.feePerSession,
    monthlyFee: pb.monthlyFee,
    sessions: pb.sessions,
    about: pb.about,
    rules: pb.rules,
    manager: pb.manager,
    openForNewMembers: pb.openForNewMembers,
    artSeed: pb.artSeed,
    latitude: pb.latitude,
    longitude: pb.longitude,
    foundedYear: pb.foundedYear,
    levelTest: pb.levelTest,
    logoPath: pb.logoPath,
    photoPaths: pb.photoPaths,
    paymentInfo: paymentInfoFromRow(row['pb_private']),
    courts: pb.courts,
    feeCovers: pb.feeCovers,
    coachFee: pb.coachFee,
    plusUntil: pb.plusUntil,
    suspendedAt: pb.suspendedAt,
    deleteAt: pb.deleteAt,
  );
}

/// [local] dengan sesi [events] dan profil PB yang terbaru. Null kalau PB-nya
/// sudah tidak ada.
///
/// Profilnya ikut dibaca karena server tidak mengabarkan perubahannya,
/// sedangkan tarif dan aturan iurannya dipakai saat membuat tagihan.
Future<ManageState?> refreshManage(
  SupabaseClient client,
  ManageState local,
  Set<String> events,
) async {
  final pbId = local.pb!.id;
  final loaded = await Future.wait<Object?>([
    _pbQuery(client, pbId).maybeSingle(),
    loadEvents(client, pbId, known: local.events, only: events),
  ]);
  final row = loaded[0] as PostgrestMap?;
  if (row == null) return null;
  return local.copyWith(
    pb: _managedPb(row, local.members.length),
    duesSystem: duesSystemFromRow(row['dues_system']),
    events: loaded[1]! as List<SessionEvent>,
  );
}

/// Data PB [pbId] dari Supabase. Sesi di [known] yang belum berubah tidak
/// diunduh lagi.
Future<ManageState> loadManage(
  SupabaseClient client,
  String pbId, {
  List<SessionEvent> known = const [],
}) async {
  // Diambil bersamaan: berjejer berarti menunggu empat kali perjalanan ke
  // server.
  final loaded = await Future.wait<Object>([
    _pbQuery(client, pbId).single(),
    client
        .from('members')
        .select()
        .eq('pb_id', pbId)
        .isFilter('archived_at', null)
        .order('created_at'),
    loadEvents(client, pbId, known: known),
    client
        .from('pb_managers')
        .select()
        .eq('pb_id', pbId)
        .eq('role', 'pengurus'),
  ]);
  final pbRow = loaded[0] as PostgrestMap;
  final members = loaded[1] as PostgrestList;
  final managers = loaded[3] as PostgrestList;
  return ManageState(
    pb: _managedPb(pbRow, members.length),
    duesSystem: duesSystemFromRow(pbRow['dues_system']),
    members: [for (final m in members) memberFromRow(m)],
    events: loaded[2] as List<SessionEvent>,
    coManagers: [
      for (final c in managers)
        CoManager(
          id: c['id'] as String,
          name: c['name'] as String,
          whatsapp: (c['whatsapp'] as String?) ?? '',
          status: CoManagerStatus.values.byName(c['status'] as String),
          account: c['user_id'] as String?,
          invitedAt: _time(c['created_at']),
          answeredAt: _time(c['answered_at']),
        ),
    ],
  );
}

/// `dues_system` di server bisa hanya berisi sebagian kunci; sisanya
/// memakai nilai bawaan.
DuesSystem duesSystemFromRow(Object? json) {
  final base = duesSystemToJson(const DuesSystem());
  if (json is! Map) return const DuesSystem();
  return duesSystemFromJson({...base, ...json.cast<String, Object?>()});
}

Member memberFromRow(Map<String, dynamic> r) => Member(
  id: r['id'] as String,
  name: r['name'] as String,
  type: MemberType.values.byName(r['type'] as String),
  level: r['level'] == null ? null : Level.values.byName(r['level'] as String),
  whatsapp: r['whatsapp'] as String?,
  photoPath: r['photo_url'] as String?,
  account: r['user_id'] as String?,
);

DateTime? _time(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

SessionEvent eventFromRow(Map<String, dynamic> r) {
  final rsvpRows = [
    for (final x in (r['rsvps'] as List? ?? const []))
      (x as Map).cast<String, dynamic>(),
  ];
  // Antrean diurutkan menurut waktu masuk daftar tunggu di server.
  final waiting = rsvpRows.where((x) => x['status'] == 'tunggu').toList()
    ..sort(
      (a, b) => ((a['queued_at'] as String?) ?? '').compareTo(
        (b['queued_at'] as String?) ?? '',
      ),
    );
  final usage = eventFromJson({
    'id': r['id'],
    'title': r['title'],
    'start': r['start_at'],
    'durationMinutes': r['duration_minutes'],
    'venue': r['venue'],
    'attendees': const <String>[],
    'dues': const <String, Object?>{},
    'attendanceSaved': r['attendance_saved'],
    'usage': r['usage'],
    'matches': r['matches'],
  });
  return SessionEvent(
    id: r['id'] as String,
    title: r['title'] as String,
    start: DateTime.parse(r['start_at'] as String).toLocal(),
    durationMinutes: r['duration_minutes'] as int,
    venue: r['venue'] as String,
    courts: (r['courts'] as int?) ?? defaultCourts,
    attendanceSaved: r['attendance_saved'] as bool,
    billsSent: (r['bills_sent'] as bool?) ?? false,
    usage: usage.usage,
    matches: usage.matches,
    attendees: {
      for (final a in (r['attendance'] as List? ?? const []))
        (a as Map)['member_id'] as String,
    },
    quota: r['quota'] as int?,
    rsvps: {
      for (final x in rsvpRows)
        x['member_id'] as String: Rsvp.values.byName(x['status'] as String),
    },
    waitlist: [for (final x in waiting) x['member_id'] as String],
    promoted: {
      for (final x in rsvpRows)
        if (x['status'] == 'ikut' && x['promoted_at'] != null)
          x['member_id'] as String,
    },
    enrolled: {
      for (final x in rsvpRows) x['member_id'] as String: ?_time(x['added_at']),
    },
    coachFee: r['coach_fee'] as int?,
    expenses: [
      for (final x in (r['session_expenses'] as List? ?? const []))
        _expenseFromRow((x as Map).cast<String, dynamic>()),
    ]..sort((a, b) => a.at.compareTo(b.at)),
    dues: {
      for (final d in (r['dues'] as List? ?? const []))
        (d as Map)['member_id'] as String: dueFromRow(
          d.cast<String, dynamic>(),
        ),
    },
    createdAt: _time(r['created_at']),
    changedAt: _time(r['schedule_changed_at']),
    revision: r['revision'] as String?,
  );
}

Expense _expenseFromRow(Map<String, dynamic> x) => Expense(
  id: x['id'] as String,
  kind: expenseKindFrom(x['kind']),
  amount: x['amount'] as int,
  note: x['note'] as String?,
  at: _time(x['created_at'])!,
);

Due dueFromRow(Map<String, dynamic> d) => Due(
  amount: d['amount'] as int,
  paid: d['paid'] as bool,
  transferred: (d['transferred'] as bool?) ?? false,
  received: (d['received'] as int?) ?? 0,
  receivedAt: _time(d['received_at']),
  partProofs: [
    for (final p in d['part_proofs'] as List? ?? const [])
      '$storagePrefix'
          'bukti-transfer/$p',
  ],
  paidAt: _time(d['paid_at']),
  cancelledAt: _time(d['cancelled_at']),
  remindedAt: _time(d['reminded_at']),
  remindNextAt: _time(d['remind_next_at']),
  remindEveryDays: d['remind_every_days'] as int?,
  // Diisi server sendiri, jadi tidak pernah dikirim dari sini.
  billedAt: _time(d['billed_at']),
  proof: d['proof_path'] == null
      ? null
      : PaymentProof(
          path:
              '$storagePrefix'
              'bukti-transfer/${d['proof_path']}',
          sentAt: _time(d['proof_sent_at']) ?? DateTime.now(),
          status: ProofStatus.values.byName(
            (d['proof_status'] as String?) ?? 'menunggu',
          ),
          reason: d['proof_reason'] as String?,
        ),
  refund: d['refund_status'] == null
      ? null
      : Refund(
          status: RefundStatus.values.byName(d['refund_status'] as String),
          cancelledAt: _time(d['refund_cancelled_at'])!,
          reason: d['refund_reason'] as String?,
          requested: (d['refund_requested'] as bool?) ?? false,
          rejected: (d['refund_rejected'] as bool?) ?? false,
          doneAt: _time(d['refund_done_at']),
        ),
);
