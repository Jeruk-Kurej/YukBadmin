import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/local_store.dart';
import '../../../core/data/supabase_config.dart';
import '../../auth/state/auth_providers.dart';
import '../../pb/state/providers.dart';
import '../data/ask_server.dart';
import '../data/manage_models.dart';
import '../data/manager_invite.dart';
import 'local_pbs.dart';
import 'manage_providers.dart';

final managerInvitesProvider = Provider<ManagerInvites>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null
      ? LocalManagerInvites(ref)
      : SupabaseManagerInvites(client, ref.watch(nowProvider));
});

/// Undangan jadi pengurus untuk akun ini, dan jawaban undangan di PB miliknya.
/// Dimuat ulang tiap ada kabar dari server (lihat `realtimeSyncProvider`).
class ManagerNewsNotifier extends Notifier<ManagerNews> {
  /// Bertambah tiap mulai memuat, supaya hasil yang datang terlambat tidak
  /// menimpa yang lebih baru.
  var _run = 0;

  @override
  ManagerNews build() {
    _run++;
    // Ganti akun: kabar akun sebelumnya tidak ikut.
    final signedIn = ref.watch(sessionProvider.select((s) => s?.email)) != null;
    if (signedIn) Future.microtask(refresh);
    return const ManagerNews();
  }

  ManagerInvites get _service => ref.read(managerInvitesProvider);
  ManageNotifier get _manage => ref.read(manageProvider.notifier);

  Future<void> refresh() async {
    if (!ref.mounted) return;
    final run = ++_run;
    try {
      final news = await _service.fetch();
      if (ref.mounted && run == _run) state = news;
    } on Object catch (error) {
      // Yang sudah tampil dibiarkan.
      debugPrint('Kabar pengurus gagal dimuat: $error');
    }
  }

  /// Mengundang [member] jadi pengurus PB yang sedang dibuka.
  Future<void> invite(Member member) async {
    final pbId = ref.read(manageProvider).pb!.id;
    final id = await _service.invite(pbId, member.id);
    if (!ref.mounted || ref.read(manageProvider).pb?.id != pbId) return;
    _manage.recordInvite(member, id: id);
  }

  /// Menjawab undangan PB [pbId]. Kalau diterima, PB-nya langsung bisa dibuka
  /// dengan id yang dikembalikan.
  Future<String?> answer(String pbId, {required bool accept}) async {
    final String? id;
    try {
      id = await _service.answer(pbId, accept: accept);
    } on RequestFailure {
      // Mungkin undangannya sudah dibatalkan.
      unawaited(refresh());
      rethrow;
    }
    if (!ref.mounted) return id;
    _run++;
    state = ManagerNews(
      invites: [
        for (final i in state.invites)
          if (i.pbId != pbId) i,
      ],
      answers: state.answers,
    );
    if (accept) await _manage.reloadFromServer();
    return id;
  }

  /// Berhenti jadi pengurus PB [pbId]. Tetap jadi member.
  Future<void> leave(String pbId) async {
    await _manage.flush();
    await _service.leave(pbId);
    _manage.dropPb(pbId);
    unawaited(_manage.reloadFromServer());
  }
}

final managerNewsProvider = NotifierProvider<ManagerNewsNotifier, ManagerNews>(
  ManagerNewsNotifier.new,
);

/// Tanpa server: undangannya ada di data PB akun lain di HP yang sama.
class LocalManagerInvites implements ManagerInvites {
  const LocalManagerInvites(this.ref);

  final Ref ref;

  String? get _me => ref.read(sessionProvider)?.email.toLowerCase();
  LocalPbs _pbsOf(String email) =>
      LocalPbs(ref.read(localStoreProvider), email);

  /// PB milik akun lain yang mencatat akun ini sebagai pengurus atau yang
  /// diundang.
  Iterable<(LocalPbs, ManageState, CoManager)> _mine() sync* {
    final me = _me;
    for (final email in ref.read(accountsProvider).keys) {
      if (me == null || email == me) continue;
      final pbs = _pbsOf(email);
      for (final data in pbs.owned) {
        for (final c in data.coManagers) {
          if (c.account == me) yield (pbs, data, c);
        }
      }
    }
  }

  @override
  Future<ManagerNews> fetch() async {
    final me = _me;
    if (me == null) return const ManagerNews();
    final now = ref.read(nowProvider)();
    return ManagerNews(
      invites: [
        for (final (_, data, c) in _mine())
          if (c.pending)
            (
              pbId: data.pb!.id,
              pbName: data.pb!.name,
              from: data.pb!.manager.whatsapp.isEmpty
                  ? ''
                  : data.pb!.manager.name,
              at: c.invitedAt ?? now,
            ),
      ],
      answers: [
        for (final data in _pbsOf(me).owned)
          for (final c in data.coManagers)
            if (c.answeredAt case final at?
                when now.difference(at) <= inviteAnswerAge)
              (
                pbId: data.pb!.id,
                pbName: data.pb!.name,
                name: c.name,
                accepted: c.active,
                at: at,
              ),
      ],
    );
  }

  /// Undangannya cukup dicatat di PB-nya (`ManageNotifier.recordInvite`).
  @override
  Future<String?> invite(String pbId, String memberId) async => null;

  @override
  Future<String?> answer(String pbId, {required bool accept}) async {
    final asked = _mine()
        .where((x) => x.$2.pb!.id == pbId && x.$3.pending)
        .firstOrNull;
    if (asked == null) {
      throw const RequestFailure('Undangan ini sudah tidak berlaku.');
    }
    final (owner, data, invite) = asked;
    final now = ref.read(nowProvider)();
    final answered = data.copyWith(
      coManagers: [
        for (final c in data.coManagers)
          c.id == invite.id ? c.answered(now, accept: accept) : c,
      ],
    );
    owner.save(answered);
    if (!accept) return null;
    final id = _pbsOf(_me!).add(answered, owner: false);
    ref
      ..invalidate(managedPbsProvider)
      ..invalidate(manageProvider);
    return id;
  }

  @override
  Future<void> leave(String pbId) async {
    for (final (owner, data, me) in _mine().toList()) {
      if (!me.active || !LocalPbs.isCopyOf(pbId, data.pb!.id)) continue;
      owner.save(
        data.copyWith(
          coManagers: [
            for (final c in data.coManagers)
              if (c.id != me.id) c,
          ],
        ),
      );
    }
  }
}
