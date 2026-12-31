import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/local_store.dart';
import '../../../core/data/supabase_config.dart';
import '../../manage/state/manage_providers.dart';
import '../data/join_request.dart';
import '../data/pb_models.dart';
import 'providers.dart';

final joinRequestRepositoryProvider = Provider<JoinRequestRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client != null) return SupabaseJoinRequestRepository(client);
  return LocalJoinRequestRepository(
    ref.watch(localStoreProvider),
    ref.watch(sessionProvider.select((s) => s?.email)),
    ref.watch(nowProvider),
  );
});

/// Apakah PB bisa menerima permintaan gabung (punya pengurus aktif). Di mode
/// lokal semua PB bisa; di server PB contoh tanpa pengurus tidak bisa, dan
/// pemain diarahkan ke "Tanya pengurus".
final pbAcceptsJoinProvider = FutureProvider.family<bool, String>((
  ref,
  pbId,
) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return true;
  final result = await client.rpc(
    'pb_has_active_manager',
    params: {'p_pb': pbId},
  );
  return result == true;
});

/// Semua permintaan gabung yang terlihat oleh akun ini.
class JoinRequestsNotifier extends Notifier<List<JoinRequest>> {
  @override
  List<JoinRequest> build() {
    ref.watch(sessionProvider);
    Future.microtask(refresh);
    return const [];
  }

  JoinRequestRepository get _repo => ref.read(joinRequestRepositoryProvider);

  /// False kalau gagal dibaca. Data terakhir tetap dipakai.
  Future<bool> refresh() async {
    try {
      final all = await _repo.fetch();
      if (ref.mounted) state = all;
      return true;
    } on Exception {
      return false;
    }
  }

  /// Permintaan terbaru akun ini per PB, terbaru di atas.
  List<JoinRequest> mine() {
    final me = _repo.account;
    final latest = <String, JoinRequest>{};
    for (final r in state.where((r) => r.account == me)) {
      final prev = latest[r.pbId];
      if (prev == null || r.createdAt.isAfter(prev.createdAt)) {
        latest[r.pbId] = r;
      }
    }
    return latest.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// Permintaan terbaru akun ini ke PB tertentu.
  JoinRequest? mineFor(String pbId) {
    final me = _repo.account;
    final mine = state.where((r) => r.pbId == pbId && r.account == me).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return mine.firstOrNull;
  }

  Future<void> send({
    required Pb pb,
    required String name,
    required String whatsapp,
    Level? level,
  }) async {
    await _repo.create(
      pbId: pb.id,
      name: name,
      whatsapp: whatsapp,
      level: level,
    );
    await refresh();
  }

  Future<void> cancel(JoinRequest r) async {
    await _repo.cancel(r.id);
    await refresh();
  }

  Future<void> decline(JoinRequest r) async {
    await _repo.decline(r.id);
    await refresh();
  }

  /// Menerima permintaan: catatan member di PB yang diurus ikut diperbarui.
  Future<void> accept(
    JoinRequest r, {
    String? existingMemberId,
    required MemberType type,
  }) async {
    final manage = ref.read(manageProvider.notifier);
    final remote = ref.read(supabaseClientProvider) != null;
    if (remote) {
      // Server sudah membuat atau menautkan catatan member; muat ulang
      // supaya tidak dikirim dua kali dari HP ini.
      await _repo.accept(r.id, memberId: existingMemberId, type: type);
      await manage.reloadFromServer();
    } else {
      final id = manage.acceptJoin(
        account: r.account,
        name: r.name,
        whatsapp: r.whatsapp,
        level: r.level,
        type: type,
        existingId: existingMemberId,
      );
      await _repo.accept(r.id, memberId: id, type: type);
    }
    await refresh();
  }
}

final joinRequestsProvider =
    NotifierProvider<JoinRequestsNotifier, List<JoinRequest>>(
      JoinRequestsNotifier.new,
    );

/// Permintaan akun ini yang dijawab pengurus dalam seminggu terakhir.
final myAnsweredJoinsProvider = Provider<List<JoinRequest>>((ref) {
  ref.watch(joinRequestsProvider);
  final since = ref.watch(nowProvider)().subtract(const Duration(days: 7));
  return [
    for (final r in ref.read(joinRequestsProvider.notifier).mine())
      if ((r.status == JoinRequestStatus.diterima ||
              r.status == JoinRequestStatus.ditolak) &&
          (r.decidedAt?.isAfter(since) ?? false))
        r,
  ];
});

/// Permintaan menunggu untuk PB yang sedang diurus.
final pendingJoinRequestsProvider = Provider<List<JoinRequest>>((ref) {
  final pbId = ref.watch(manageProvider.select((s) => s.pb?.id));
  if (pbId == null) return const [];
  return [
    for (final r in ref.watch(joinRequestsProvider))
      if (r.pbId == pbId && r.status == JoinRequestStatus.menunggu) r,
  ];
});
