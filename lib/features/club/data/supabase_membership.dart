import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/in_parallel.dart';
import '../../manage/data/manage_models.dart';
import '../../manage/data/manage_sync.dart';
import '../../pb/data/pb_models.dart';
import 'club_models.dart';

/// PB-ku dari Supabase: catatan member yang tertaut ke akun ini (lewat
/// permintaan gabung), beserta jadwal, jawaban, kehadiran, dan iuran
/// miliknya sendiri. Nama member lain tidak pernah dibaca; yang ikut hanya
/// jumlahnya.
class SupabaseMembership {
  const SupabaseMembership(this.client);
  final SupabaseClient client;

  /// [known] adalah PB-ku yang sudah ada di HP, supaya hanya sesi yang berubah
  /// yang diunduh. Dengan [only], hanya sesi itu yang dibaca ulang dan daftar
  /// PB-nya dianggap tetap.
  Future<List<Membership>> fetch({
    List<Membership> known = const [],
    Set<String>? only,
  }) async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) return const [];
    if (only != null) {
      return inParallel(known, (m) async {
        // Sesi yang sudah jelas milik PB lain tidak ditanyakan ke PB ini.
        final ids = {
          for (final id in only)
            if (!known.any(
              (other) => !identical(other, m) && other.eventById(id) != null,
            ))
              id,
        };
        if (ids.isEmpty) return m;
        return m.copyWith(
          events: await _events(m.pbId, m.memberId, m.events, ids),
        );
      });
    }
    final mine = await client
        .from('members')
        .select(
          'id, pb_id, type, '
          'pbs(fee_per_session, dues_system, plan_until, '
          'pb_private(payment_info))',
        )
        .eq('user_id', uid)
        .isFilter('archived_at', null);
    return inParallel(mine, (m) async {
      final pbId = m['pb_id'] as String;
      final memberId = m['id'] as String;
      final before = known
          .where((k) => k.pbId == pbId && k.memberId == memberId)
          .firstOrNull;
      final pb = m['pbs'] as Map?;
      return Membership(
        pbId: pbId,
        memberId: memberId,
        type: MemberType.values.byName(m['type'] as String),
        fee: (pb?['fee_per_session'] as int?) ?? 0,
        duesSystem: duesSystemFromRow(pb?['dues_system']),
        paymentInfo: paymentInfoFromRow(pb?['pb_private']),
        plusUntil: switch (pb?['plan_until']) {
          final String at => DateTime.parse(at).toLocal(),
          _ => null,
        },
        events: await _events(pbId, memberId, before?.events ?? const []),
      );
    });
  }

  Future<List<SessionEvent>> _events(
    String pbId,
    String memberId,
    List<SessionEvent> known, [
    Set<String>? only,
  ]) => refreshEvents(
    known: known,
    only: only,
    revisions: () => eventRevisions(client, pbId),
    fetch: (ids) async {
      final rows = await eventRows(
        client,
        pbId,
        ids: ids,
        memberId: memberId,
        extra: 'revision, going_count, my_wait_position',
      );
      final now = DateTime.now();
      return inParallel(rows, (row) async {
        final e = eventFromRow(row);
        // Jumlah yang ikut hanya tampil di sesi yang belum lewat.
        if (!e.start.isAfter(now)) return e;
        final (going, position) = row.containsKey('going_count')
            ? (row['going_count'] as int?, row['my_wait_position'] as int?)
            : await _askCounts(e, memberId);
        return _withCounts(e, memberId, going ?? 0, position ?? 1);
      });
    },
  );

  /// Jumlah yang ikut dan urutan di daftar tunggu dari server yang belum
  /// mengirimnya bersama sesinya.
  Future<(int?, int?)> _askCounts(SessionEvent e, String memberId) async {
    Future<int?> ask(String function) async =>
        await client.rpc(function, params: {'p_event': e.id}) as int?;
    return (
      await ask('event_going_count'),
      e.rsvps[memberId] == Rsvp.tunggu
          ? await ask('event_wait_position')
          : null,
    );
  }

  /// [e] dengan [going] orang yang ikut dan urutan [position] di daftar
  /// tunggu, keduanya tanpa nama.
  SessionEvent _withCounts(
    SessionEvent e,
    String memberId,
    int going,
    int position,
  ) {
    final waitlist = [
      if (e.rsvps[memberId] == Rsvp.tunggu) ...[
        for (var i = 1; i < position; i++) 'antre-$i',
        memberId,
      ],
    ];
    return e.copyWith(
      rsvps: {
        ...e.rsvps,
        for (var i = e.goingCount + 1; i <= going; i++) 'lain-$i': Rsvp.ikut,
        for (final w in waitlist)
          if (w != memberId) w: Rsvp.tunggu,
      },
      waitlist: waitlist,
      revision: e.revision,
    );
  }

  Future<void> setRsvp(String eventId, Rsvp rsvp) => client.rpc(
    'member_set_rsvp',
    params: {'p_event': eventId, 'p_status': rsvp.name},
  );

  Future<void> requestRefund(String eventId, String reason) => client.rpc(
    'member_request_refund',
    params: {'p_event': eventId, 'p_reason': reason},
  );

  /// Ikut sambil mengirim bukti bayarnya. False kalau tempatnya sudah penuh;
  /// server memeriksanya dalam satu langkah, jadi tidak ada yang tercatat
  /// setengah.
  Future<bool> joinPaid(String pbId, String eventId, String localPath) async {
    final [path] = await _uploadProof(pbId, [eventId], localPath);
    final answer = await client.rpc<String>(
      'member_join_paid',
      params: {'p_event': eventId, 'p_path': path},
    );
    return answer != 'penuh';
  }

  /// Mengirim satu bukti transfer untuk satu atau beberapa iuran. Fotonya
  /// disimpan di `bukti-transfer/<pb>/<sesi>/<akun>/` tiap sesi dengan nama
  /// berkas yang sama, supaya pengurus tahu itu satu transfer
  /// ([PaymentProof.fileName]). Diunggah sekali, sisanya disalin di server.
  /// Semua foto lebih dulu, jadi kalau koneksi putus di tengah jalan tidak ada
  /// iuran yang tercatat setengah.
  Future<void> submitProof(
    String pbId,
    List<String> eventIds,
    String localPath,
  ) async {
    final paths = await _uploadProof(pbId, eventIds, localPath);
    await inParallel(
      eventIds.indexed.toList(),
      (item) => client.rpc<void>(
        'member_submit_proof',
        params: {'p_event': item.$2, 'p_path': paths[item.$1]},
      ),
    );
  }

  /// Mengunggah foto bukti untuk tiap sesi. Hasilnya path tiap sesi, urut
  /// seperti [eventIds].
  Future<List<String>> _uploadProof(
    String pbId,
    List<String> eventIds,
    String localPath,
  ) async {
    final uid = client.auth.currentUser!.id;
    final name =
        '${DateTime.now().millisecondsSinceEpoch}-'
        '${localPath.split(Platform.pathSeparator).last}';
    String pathOf(String eventId) => '$pbId/$eventId/$uid/$name';
    final bucket = client.storage.from('bukti-transfer');
    final first = pathOf(eventIds.first);
    await bucket.upload(first, File(localPath));
    await inParallel(eventIds.sublist(1), (eventId) async {
      try {
        await bucket.copy(first, pathOf(eventId));
      } on StorageException {
        await bucket.upload(pathOf(eventId), File(localPath));
      }
    });
    return [for (final eventId in eventIds) pathOf(eventId)];
  }
}
