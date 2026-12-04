import 'package:supabase_flutter/supabase_flutter.dart';

import 'content_models.dart';
import 'content_repository.dart';

/// Tips dan Edukasi di tabel `articles`. RLS hanya mengirim artikel yang
/// tidak diturunkan, kecuali untuk admin; menulis hanya admin.
class SupabaseContentRepository implements ContentRepository {
  const SupabaseContentRepository(this.client);
  final SupabaseClient client;

  @override
  Future<List<Article>> fetchAll() async {
    final rows = await client
        .from('articles')
        .select()
        .order('published_at', ascending: false);
    return [for (final r in rows) articleFromRow(r)];
  }

  @override
  Future<Article> save(Article article) async {
    final row = articleToRow(article);
    final saved = article.id.isEmpty
        ? await client.from('articles').insert(row).select().single()
        : await client
              .from('articles')
              .update(row)
              .eq('id', article.id)
              .select()
              .single();
    return articleFromRow(saved);
  }

  @override
  Future<void> remove(String id) =>
      client.from('articles').delete().eq('id', id);
}
