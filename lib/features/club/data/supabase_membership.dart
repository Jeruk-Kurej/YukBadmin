import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../manage/data/manage_models.dart';
import '../../manage/data/manage_sync.dart';
import '../../pb/data/pb_models.dart';
import 'club_models.dart';

/// PB-ku dari Supabase: catatan member yang tertaut ke akun ini (lewat
/// permintaan gabung), beserta jadwal, jawaban, kehadiran, dan iuran
/// miliknya sendiri. Nama member lain tidak pernah dibaca; jumlah yang ikut
/// dari `event_going_count`.
class SupabaseMembership {
  const SupabaseMembership(this.client);
  final SupabaseClient client;

  Future<List<Membership>> fetch() async {
    final uid = client.auth.currentUser?.id;
    if (uid == null) return const [];
    final mine = await client
        .from('members')
        .select('id, pb_id, type, pbs(fee_per_session, dues_system)')
        .eq('user_id', uid)
        .isFilter('archived_at', null);
    final result = <Membership>[];
    for (final m in mine) {
      final pbId = m['pb_id'] as String;
      final memberId = m['id'] as String;
      final pb = m['pbs'] as Map<String, dynamic>?;
      final events = await client
          .from('session_events')
          .select(
            '*, attendance(member_id), rsvps(member_id, status, queued_at, promoted_at), dues(*)',
          )
          .eq('pb_id', pbId)
          .order('start_at');
      final list = <SessionEvent>[];
      for (final row in events) {
        var e = eventFromRow(row);
        if (e.start.isAfter(DateTime.now())) {
          // Hanya jumlah yang ikut, tanpa nama.
          final going = await client.rpc(
            'event_going_count',
            params: {'p_event': e.id},
          );
          final mineIkut = e.rsvps[memberId] == Rsvp.ikut ? 1 : 0;
          final others = ((going as int?) ?? 0) - mineIkut;
          // Urutan di daftar tunggu, juga tanpa nama yang di depannya.
          var waitlist = const <String>[];
          if (e.rsvps[memberId] == Rsvp.tunggu) {
            final pos = await client.rpc(
              'event_wait_position',
              params: {'p_event': e.id},
            );
            final ahead = ((pos as int?) ?? 1) - 1;
            waitlist = [for (var i = 1; i <= ahead; i++) 'antre-$i', memberId];
          }
          e = e.copyWith(
            rsvps: {
              ...e.rsvps,
              for (var i = 1; i <= others; i++) 'lain-$i': Rsvp.ikut,
              for (final w in waitlist)
                if (w != memberId) w: Rsvp.tunggu,
            },
            waitlist: waitlist,
          );
        }
        list.add(e);
      }
      result.add(
        Membership(
          pbId: pbId,
          memberId: memberId,
          type: MemberType.values.byName(m['type'] as String),
          fee: (pb?['fee_per_session'] as int?) ?? 0,
          duesSystem: duesSystemFromRow(pb?['dues_system']),
          events: list,
        ),
      );
    }
    return result;
  }

  Future<void> setRsvp(String eventId, Rsvp rsvp) => client.rpc(
    'member_set_rsvp',
    params: {'p_event': eventId, 'p_status': rsvp.name},
  );

  Future<void> requestRefund(String eventId, String reason) => client.rpc(
    'member_request_refund',
    params: {'p_event': eventId, 'p_reason': reason},
  );

  /// Mengirim satu bukti transfer untuk satu atau beberapa iuran. Fotonya
  /// diunggah ke `bukti-transfer/<pb>/<sesi>/<akun>/` tiap sesi dengan nama
  /// berkas yang sama, supaya pengurus tahu itu satu transfer
  /// ([PaymentProof.fileName]). Semua foto diunggah dulu, jadi kalau koneksi
  /// putus di tengah jalan tidak ada iuran yang tercatat setengah.
  Future<void> submitProof(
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
    for (final eventId in eventIds) {
      await bucket.upload(pathOf(eventId), File(localPath));
    }
    for (final eventId in eventIds) {
      await client.rpc(
        'member_submit_proof',
        params: {'p_event': eventId, 'p_path': pathOf(eventId)},
      );
    }
  }
}
