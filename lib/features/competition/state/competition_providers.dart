import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/load_state.dart';
import '../../../core/data/local_store.dart';
import '../../../core/data/supabase_config.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../pb/state/providers.dart';
import '../data/competition_models.dart';
import '../data/competition_repository.dart';
import '../data/supabase_competition_repository.dart';

final competitionRepositoryProvider = Provider<CompetitionRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null
      ? LocalCompetitionRepository(
          ref.watch(localStoreProvider),
          ref.watch(nowProvider),
        )
      : SupabaseCompetitionRepository(client);
});

/// Penanda pembuat lomba untuk pengguna yang masuk: id Supabase, atau email
/// di mode lokal. Null kalau belum masuk.
final myUserKeyProvider = Provider<String?>((ref) {
  final email = ref.watch(sessionProvider.select((s) => s?.email));
  if (email == null) return null;
  final client = ref.watch(supabaseClientProvider);
  return client == null ? email.toLowerCase() : client.auth.currentUser?.id;
});

/// Semua lomba yang boleh dilihat pengguna ini (lihat RLS di Supabase).
class CompetitionsNotifier extends AsyncNotifier<List<Competition>> {
  CompetitionRepository get _repo => ref.read(competitionRepositoryProvider);

  @override
  Future<List<Competition>> build() {
    // Daftar yang terlihat bergantung pada akun yang masuk.
    ref.watch(myUserKeyProvider);
    return ref.watch(competitionRepositoryProvider).fetchAll();
  }

  List<Competition> get _list => state.value ?? const [];

  void _put(Competition c) {
    final exists = _list.any((x) => x.id == c.id);
    state = AsyncData(
      exists ? [for (final x in _list) x.id == c.id ? c : x] : [c, ..._list],
    );
  }

  Future<Competition> save(Competition competition) async {
    final saved = await _repo.save(competition);
    _put(saved);
    return saved;
  }

  /// Admin: turunkan atau tayangkan lagi.
  Future<void> setStatus(String id, CompetitionStatus status) async {
    final c = _list.where((x) => x.id == id).firstOrNull;
    if (c == null) return;
    await save(c.copyWith(status: status));
  }

  /// Admin: setujui (lanjut bayar) atau tolak dengan alasan.
  Future<void> review(
    String id, {
    required bool approve,
    String? reason,
  }) async {
    await _repo.review(id, approve: approve, reason: reason);
    await reload();
  }

  /// Penyelenggara membatalkan pengajuan.
  Future<void> cancel(String id) async {
    await _repo.cancel(id);
    await reload();
  }

  /// Menghapus lomba untuk selamanya (pembuatnya atau admin).
  Future<void> delete(String id) async {
    await _repo.delete(id);
    state = AsyncData([
      for (final c in _list)
        if (c.id != id) c,
    ]);
  }

  /// Membaca ulang dari sumber data, misalnya untuk "Cek status" setelah
  /// membayar di halaman Midtrans.
  Future<void> reload() async {
    state = AsyncData(await _repo.fetchAll());
  }

  /// Setelah pembayaran: mode demo menayangkan lomba, Supabase membaca ulang
  /// status dari server. Mengembalikan lomba terbaru.
  Future<Competition?> confirmPaid(String id) async {
    final c = await _repo.confirmPaid(id);
    if (c != null) _put(c);
    return c;
  }
}

final competitionsProvider =
    AsyncNotifierProvider<CompetitionsNotifier, List<Competition>>(
      CompetitionsNotifier.new,
    );

/// Lomba yang tampil ke pemain: tayang, belum selesai, terdekat dulu.
final publicCompetitionsProvider = Provider<AsyncValue<List<Competition>>>((
  ref,
) {
  final now = ref.watch(nowProvider)();
  return ref
      .watch(competitionsProvider)
      .orFailed
      .whenData(
        (list) =>
            list.where((c) => c.isPublic(now)).toList()
              ..sort((a, b) => a.startDate.compareTo(b.startDate)),
      );
});

/// Lomba yang sudah selesai, terbaru dulu. Terhapus sendiri setelah 30 hari,
/// jadi daftarnya selalu pendek.
final finishedCompetitionsProvider = Provider<List<Competition>>((ref) {
  final now = ref.watch(nowProvider)();
  final list = ref.watch(competitionsProvider).value ?? const [];
  return [
    for (final c in list)
      if (c.status == CompetitionStatus.tayang && c.isFinished(now)) c,
  ]..sort((a, b) => b.endDate.compareTo(a.endDate));
});

/// Lomba yang diajukan pengguna ini, terbaru dulu.
final myCompetitionsProvider = Provider<AsyncValue<List<Competition>>>((ref) {
  final me = ref.watch(myUserKeyProvider);
  return ref
      .watch(competitionsProvider)
      .orFailed
      .whenData(
        (list) =>
            list.where((c) => me != null && c.createdBy == me).toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      );
});

final competitionByIdProvider =
    Provider.family<AsyncValue<Competition?>, String>(
      (ref, id) => ref
          .watch(competitionsProvider)
          .orFailed
          .whenData((list) => list.where((c) => c.id == id).firstOrNull),
    );
