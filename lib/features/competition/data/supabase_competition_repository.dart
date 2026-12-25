import 'package:supabase_flutter/supabase_flutter.dart';

import 'competition_models.dart';
import 'competition_repository.dart';

/// Info Lomba di tabel `competitions`. RLS mengirim lomba yang tayang ke
/// semua orang, lomba milik sendiri ke pembuatnya, dan semuanya ke admin.
class SupabaseCompetitionRepository implements CompetitionRepository {
  const SupabaseCompetitionRepository(this.client);
  final SupabaseClient client;

  @override
  Future<List<Competition>> fetchAll() async {
    final rows = await client.from('competitions').select().order('start_date');
    return [for (final r in rows) competitionFromRow(r)];
  }

  @override
  Future<Competition> save(Competition c) async {
    final row = competitionToRow(c);
    final saved = c.id.isEmpty
        ? await client.from('competitions').insert(row).select().single()
        : await client
              .from('competitions')
              .update(row)
              .eq('id', c.id)
              .select()
              .single();
    return competitionFromRow(saved);
  }

  @override
  Future<Competition?> confirmPaid(String id) async {
    final row = await client
        .from('competitions')
        .select()
        .eq('id', id)
        .maybeSingle();
    return row == null ? null : competitionFromRow(row);
  }

  @override
  Future<void> review(String id, {required bool approve, String? reason}) =>
      client.rpc(
        'admin_review_competition',
        params: {'p_id': id, 'p_approve': approve, 'p_reason': reason},
      );

  @override
  Future<void> cancel(String id) =>
      client.rpc('cancel_competition', params: {'p_id': id});

  @override
  Future<void> delete(String id) =>
      client.rpc('delete_competition', params: {'p_id': id});
}
