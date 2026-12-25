import 'package:supabase_flutter/supabase_flutter.dart';

import 'ask_server.dart';

/// Undangan jadi pengurus yang menunggu jawaban akun ini. [from] nama pemilik
/// PB-nya, kosong kalau pemilik baru belum mengisi kontaknya.
typedef ManagerInvite = ({
  String pbId,
  String pbName,
  String from,
  DateTime at,
});

/// Jawaban atas undangan dari PB milik akun ini.
typedef InviteAnswer = ({
  String pbId,
  String pbName,
  String name,
  bool accepted,
  DateTime at,
});

/// Kabar pengurus untuk akun ini.
class ManagerNews {
  const ManagerNews({this.invites = const [], this.answers = const []});

  final List<ManagerInvite> invites;
  final List<InviteAnswer> answers;
}

/// Jawaban yang lebih lama dari ini bukan kabar lagi.
const inviteAnswerAge = Duration(days: 7);

/// Mengundang dan menjadi pengurus PB, dengan atau tanpa server. Yang ditolak
/// melempar [RequestFailure].
abstract interface class ManagerInvites {
  Future<ManagerNews> fetch();

  /// Mengundang member [memberId] jadi pengurus PB [pbId]. Mengembalikan id
  /// undangannya, atau null kalau id-nya dibuat di HP ini.
  Future<String?> invite(String pbId, String memberId);

  /// Menjawab undangan PB [pbId]. Kalau diterima, mengembalikan id PB-nya di
  /// akun ini.
  Future<String?> answer(String pbId, {required bool accept});

  /// Berhenti jadi pengurus PB [pbId].
  Future<void> leave(String pbId);
}

/// Memakai fungsi server di `20261225100000_undangan_pengurus.sql`.
class SupabaseManagerInvites implements ManagerInvites {
  const SupabaseManagerInvites(this.client, this.now);

  final SupabaseClient client;
  final DateTime Function() now;

  @override
  Future<ManagerNews> fetch() async {
    final me = client.auth.currentUser?.id;
    if (me == null) return const ManagerNews();
    final table = client.from('pb_managers');
    final (invites, answers) = await (
      table
          .select(
            'pb_id, created_at, pbs(name, manager_name, manager_whatsapp)',
          )
          .eq('user_id', me)
          .eq('status', 'diundang')
          .isFilter('answered_at', null),
      table
          .select('pb_id, name, status, answered_at, pbs!inner(name, owner_id)')
          .eq('role', 'pengurus')
          .eq('pbs.owner_id', me)
          .gte(
            'answered_at',
            now().subtract(inviteAnswerAge).toUtc().toIso8601String(),
          ),
    ).wait;
    DateTime time(Object? v) => DateTime.parse(v! as String).toLocal();
    return ManagerNews(
      invites: [
        for (final r in invites)
          if (r['pbs'] case final Map<String, dynamic> pb)
            (
              pbId: r['pb_id'] as String,
              pbName: pb['name'] as String,
              from: pb['manager_whatsapp'] == ''
                  ? ''
                  : pb['manager_name'] as String,
              at: time(r['created_at']),
            ),
      ],
      answers: [
        for (final r in answers)
          (
            pbId: r['pb_id'] as String,
            pbName: (r['pbs'] as Map)['name'] as String,
            name: r['name'] as String,
            accepted: r['status'] == 'aktif',
            at: time(r['answered_at']),
          ),
      ],
    );
  }

  @override
  Future<String?> invite(String pbId, String memberId) => askServer(
    () => client.rpc<String>(
      'invite_manager',
      params: {'p_pb': pbId, 'p_member': memberId},
    ),
  );

  @override
  Future<String?> answer(String pbId, {required bool accept}) async {
    await askServer(
      () => client.rpc<void>(
        'answer_manager_invite',
        params: {'p_pb': pbId, 'p_accept': accept},
      ),
    );
    return accept ? pbId : null;
  }

  @override
  Future<void> leave(String pbId) => askServer(
    () => client
        .from('pb_managers')
        .delete()
        .eq('pb_id', pbId)
        .eq('user_id', client.auth.currentUser!.id),
  );
}
