import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/local_store.dart';
import '../../../core/data/supabase_config.dart';
import '../../admin/state/admin_providers.dart';
import '../../auth/state/auth_providers.dart';
import '../../competition/data/competition_repository.dart';
import '../../competition/state/competition_providers.dart';
import '../../manage/data/ask_server.dart';
import '../../manage/data/manage_models.dart';
import '../../manage/data/manage_sync.dart';
import '../../manage/state/local_pbs.dart';
import '../../manage/state/manage_providers.dart';
import '../../pb/data/join_request.dart';
import '../../pb/data/pb_models.dart';
import '../../pb/state/providers.dart';
import '../../moderation/state/moderation_providers.dart';
import '../data/account_deletion.dart';

final accountDeletionProvider = Provider<AccountDeletion>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null
      ? LocalAccountDeletion(ref)
      : SupabaseAccountDeletion(client, ref);
});

/// Yang terjadi kalau akun ini dihapus. Diambil baru tiap halamannya dibuka,
/// karena calon pemilik PB bisa sudah berubah.
final deletionPlanProvider = FutureProvider.autoDispose<DeletionPlan>(
  (ref) => ref.watch(accountDeletionProvider).plan(),
  retry: (_, _) => null,
);

/// Membersihkan berkas akun yang sudah dihapus tetapi tertinggal, misalnya
/// karena HP-nya kehilangan sinyal atau akunnya dihapus dari dashboard
/// Supabase. Server hanya menunjukkannya ke admin. Sekali tiap app dibuka.
final leftoverFilesProvider = FutureProvider<void>((ref) async {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return;
  try {
    await removeDeletedFiles(client);
  } on Object catch (error) {
    debugPrint('Sisa berkas belum dibersihkan: $error');
  }
}, retry: (_, _) => null);

/// Memakai fungsi server di `20261225090000_hapus_akun.sql`. Aturannya
/// diperiksa lagi di sana, jadi yang ditampilkan app boleh saja sudah lama.
class SupabaseAccountDeletion implements AccountDeletion {
  const SupabaseAccountDeletion(this.client, this.ref);

  final SupabaseClient client;
  final Ref ref;

  @override
  Future<DeletionPlan> plan() => askServer(
    () async => deletionPlanFromRow(
      await client.rpc<Map<String, dynamic>>('account_deletion_plan'),
    ),
  );

  @override
  Future<List<PbSuccessor>> successors(String pbId) => askServer(() async {
    final rows = await client.rpc<List<dynamic>>(
      'pb_successor_list',
      params: {'p_pb': pbId},
    );
    return [for (final r in rows) successorFromRow(r as Map<String, dynamic>)];
  });

  @override
  Future<void> transfer(String pbId, String to) async {
    final manage = ref.read(manageProvider.notifier);
    await manage.flush();
    await askServer(
      () => client.rpc<void>('transfer_pb', params: {'p_pb': pbId, 'p_to': to}),
    );
    manage.dropPb(pbId);
    unawaited(manage.reloadFromServer());
  }

  @override
  Future<void> delete({
    Map<String, String> successors = const {},
    Set<String> closing = const {},
  }) async {
    final email = ref.read(sessionProvider)?.email;
    await ref.read(manageProvider.notifier).flush();
    await askServer(
      () => client.rpc<void>(
        'delete_my_account',
        params: {'p_successors': successors, 'p_closing': closing.toList()},
      ),
    );
    // Akunnya sudah tidak ada, jadi yang gagal di bawah ini tidak lagi
    // menggagalkan apa pun.
    try {
      await removeDeletedFiles(client).timeout(syncTimeout);
    } on Object catch (error) {
      debugPrint('Berkas akun belum terhapus, dibersihkan admin: $error');
    }
    if (email != null) await _leaveDevice(ref, email);
  }
}

/// Tanpa server: semua akun dan PB ada di HP ini. Aturannya sama dengan server.
class LocalAccountDeletion implements AccountDeletion {
  const LocalAccountDeletion(this.ref);

  final Ref ref;

  String get _me => ref.read(sessionProvider)!.email.toLowerCase();
  LocalStore get _store => ref.read(localStoreProvider);
  ManageNotifier get _manage => ref.read(manageProvider.notifier);

  @override
  Future<DeletionPlan> plan() async {
    final now = ref.read(nowProvider)();
    final admins = ref.read(adminEmailsProvider);
    return DeletionPlan(
      lastAdmin: admins.length == 1 && admins.contains(_me),
      pbs: [
        for (final p in ref.read(myPbsProvider))
          if (_manage.localState(p.id) case final data? when p.owner)
            OwnedPbPlan(
              id: p.id,
              name: p.name,
              members: data.members.length,
              plusUntil: data.pb!.isPlus(now) ? data.pb!.plusUntil : null,
              successors: _successorsIn(data),
            ),
      ],
    );
  }

  @override
  Future<List<PbSuccessor>> successors(String pbId) async =>
      switch (_manage.localState(pbId)) {
        final data? => _successorsIn(data),
        null => const [],
      };

  List<PbSuccessor> _successorsIn(ManageState data) {
    final accounts = ref.read(accountsProvider);
    // Undangan lama hanya berisi nomor WhatsApp.
    bool asked(Member m) => data.coManagers.any(
      (c) =>
          c.pending &&
          (c.account == m.account ||
              (c.account == null && c.whatsapp == m.whatsapp)),
    );
    final people = <String, PbSuccessor>{};
    void add(String? id, String name, SuccessorRole role, String? photo) {
      if (id == null || id == _me || !accounts.containsKey(id)) return;
      people.putIfAbsent(
        id,
        () => PbSuccessor(id: id, name: name, role: role, photoPath: photo),
      );
    }

    for (final c in data.coManagers) {
      if (!c.active) continue;
      final member = data.members
          .where((m) => m.account == c.account)
          .firstOrNull;
      add(c.account, c.name, SuccessorRole.pengurus, member?.photoPath);
    }
    for (final m in data.members) {
      final role = asked(m)
          ? SuccessorRole.pengurus
          : m.type == MemberType.tetap
          ? SuccessorRole.tetap
          : SuccessorRole.insidental;
      add(m.account, m.name, role, m.photoPath);
    }
    return [
      for (final role in SuccessorRole.values)
        ...people.values.where((p) => p.role == role),
    ];
  }

  @override
  Future<void> transfer(String pbId, String to) async {
    final data = _manage.localState(pbId);
    final heir = data?.members.where((m) => m.account == to).firstOrNull;
    if (data == null ||
        (heir == null &&
            !data.coManagers.any((c) => c.active && c.account == to))) {
      throw const RequestFailure(
        'Orang ini sudah tidak ada di PB ini. Pilih orang lain.',
      );
    }
    LocalPbs(_store, to)
      ..dropHelped(pbId)
      ..add(
        data.copyWith(
          pb: copyPb(
            data.pb!,
            manager: const PbManager(name: 'Pengurus baru', whatsapp: ''),
            clearPaymentInfo: true,
          ),
          coManagers: [
            for (final c in data.coManagers)
              if (c.account != to &&
                  (c.account != null || c.whatsapp != heir?.whatsapp))
                c,
          ],
        ),
        owner: true,
        newOwner: true,
      );
    _manage.dropPb(pbId);
  }

  @override
  Future<void> delete({
    Map<String, String> successors = const {},
    Set<String> closing = const {},
  }) async {
    final me = _me;
    for (final pb in (await plan()).pbs) {
      final to = successors[pb.id] ?? pb.successors.firstOrNull?.id;
      if (to != null) await transfer(pb.id, to);
    }
    LocalCompetitionRepository(_store, ref.read(nowProvider)).forget(me);
    LocalJoinRequestRepository(_store, me, ref.read(nowProvider)).forget();
    ref.read(localModerationsProvider.notifier).forget(me);
    ref.read(accountsProvider.notifier).remove(me);
    for (final email in ref.read(accountsProvider).keys) {
      LocalPbs(_store, email).forget(me);
    }
    await _leaveDevice(ref, me);
  }
}

/// Keluar, lalu membuang semua data akun [email] yang tersimpan di HP ini.
Future<void> _leaveDevice(Ref ref, String email) async {
  // Data PB ditulis dengan jeda. Dituntaskan dulu, supaya tidak tertulis lagi
  // setelah dibuang.
  ref.read(manageProvider.notifier).saveNow();
  try {
    await ref.read(authServiceProvider).signOut();
  } on Object catch (error) {
    debugPrint('Keluar setelah akun dihapus: $error');
  }
  // Server gagal dihubungi pun, akun yang sudah tidak ada tidak boleh tetap
  // masuk.
  if (ref.read(sessionProvider) != null) {
    ref.read(sessionProvider.notifier).signOut();
  }
  ref.read(manageProvider);
  forgetAccountCache(ref.read(localStoreProvider), email);
  // PB, lomba, dan tokonya bisa ikut hilang dari daftar umum.
  ref
    ..invalidate(pbDownloadProvider)
    ..invalidate(competitionsProvider);
}
