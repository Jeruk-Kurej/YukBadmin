import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/load_state.dart';
import '../../../core/data/local_store.dart';
import '../../../core/data/supabase_config.dart';
import '../data/content_models.dart';
import '../data/content_repository.dart';
import '../data/supabase_content_repository.dart';

/// Artikel dari Supabase kalau dikonfigurasi, kalau tidak dari perangkat.
final contentRepositoryProvider = Provider<ContentRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null
      ? LocalContentRepository(ref.watch(localStoreProvider))
      : SupabaseContentRepository(client);
});

/// Semua artikel, termasuk yang diturunkan. Layar pemain memakai
/// [visibleArticlesProvider].
class ArticlesNotifier extends AsyncNotifier<List<Article>> {
  ContentRepository get _repo => ref.read(contentRepositoryProvider);

  @override
  Future<List<Article>> build() =>
      ref.watch(contentRepositoryProvider).fetchAll();

  List<Article> get _list => state.value ?? const [];

  /// Menyimpan artikel baru (id kosong) atau perubahan.
  Future<Article> save(Article article) async {
    final saved = await _repo.save(article);
    final exists = _list.any((a) => a.id == saved.id);
    state = AsyncData(
      exists
          ? [for (final a in _list) a.id == saved.id ? saved : a]
          : [saved, ..._list],
    );
    return saved;
  }

  Future<void> setHidden(String id, bool hidden) async {
    final article = _list.where((a) => a.id == id).firstOrNull;
    if (article == null) return;
    await save(article.copyWith(hidden: hidden));
  }

  Future<void> remove(String id) async {
    await _repo.remove(id);
    state = AsyncData(_list.where((a) => a.id != id).toList());
  }
}

final articlesProvider = AsyncNotifierProvider<ArticlesNotifier, List<Article>>(
  ArticlesNotifier.new,
);

/// Artikel satu jenis yang tampil ke pemain, terbaru dulu.
final visibleArticlesProvider =
    Provider.family<AsyncValue<List<Article>>, ArticleKind>(
      (ref, kind) => ref
          .watch(articlesProvider)
          .orFailed
          .whenData(
            (list) =>
                list.where((a) => a.kind == kind && !a.hidden).toList()
                  ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt)),
          ),
    );

final articleByIdProvider = Provider.family<AsyncValue<Article?>, String>(
  (ref, id) => ref
      .watch(articlesProvider)
      .orFailed
      .whenData((list) => list.where((a) => a.id == id).firstOrNull),
);
