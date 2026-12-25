import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/local_store.dart';
import '../../../core/data/supabase_config.dart';
import '../../auth/state/auth_providers.dart' show accountsProvider;
import '../../club/state/club_providers.dart' show membershipProvider;
import '../../gear/state/gear_providers.dart';
import '../../manage/data/ask_server.dart';
import '../../manage/data/manage_models.dart';
import '../../manage/state/local_pbs.dart';
import '../../manage/state/manage_providers.dart';
import '../../pb/data/pb_models.dart' show Pb;
import '../../pb/state/providers.dart';
import '../data/moderation.dart';

/// Hapus PB dan toko dengan masa batal, keluar dari PB, laporan, dan nonaktif
/// oleh admin. Galatnya selalu [RequestFailure] dengan kalimat siap tampil.
abstract interface class ModerationDesk {
  /// Alasan nonaktif, atau null kalau tidak dinonaktifkan.
  Future<Moderation?> reasonFor(ModerationTarget target, String id);
  Future<void> appeal(ModerationTarget target, String id, String text);

  /// Memulai masa batal PB yang sedang dibuka. Mengembalikan kapan terhapus.
  Future<DateTime> closePb(String pbId);
  Future<void> cancelClosePb(String pbId);
  Future<DateTime> closeShop();
  Future<void> cancelCloseShop();

  Future<void> leavePb(String pbId);
  Future<void> reportPb(String pbId, SuspendReason reason, String? note);

  /// Khusus admin.
  Future<List<AdminPb>> pbs();
  Future<void> suspend(
    ModerationTarget target,
    String id,
    SuspendReason reason,
    String? note,
  );
  Future<void> restore(ModerationTarget target, String id);
  Future<void> declineAppeal(ModerationTarget target, String id, String answer);
  Future<void> dismissReports(String pbId);
}

final moderationDeskProvider = Provider<ModerationDesk>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null
      ? LocalModerationDesk(ref)
      : SupabaseModerationDesk(client, ref);
});

/// Alasan nonaktif satu PB atau toko. Dimuat ulang tiap ada kabar dari server
/// (lihat `realtimeSyncProvider`).
final moderationProvider = FutureProvider.autoDispose
    .family<Moderation?, (ModerationTarget, String)>((ref, key) {
      if (ref.watch(supabaseClientProvider) == null) {
        ref.watch(localModerationsProvider);
      }
      return ref.watch(moderationDeskProvider).reasonFor(key.$1, key.$2);
    }, retry: (_, _) => null);

/// Semua PB untuk mode Admin.
final adminPbsProvider = FutureProvider.autoDispose<List<AdminPb>>((ref) {
  if (ref.watch(supabaseClientProvider) == null) {
    ref.watch(localModerationsProvider);
    ref.watch(pbListProvider);
  }
  return ref.watch(moderationDeskProvider).pbs();
}, retry: (_, _) => null);

/// PB yang sedang dikelola, dengan status nonaktifnya.
final managedPbProvider = Provider<Pb?>((ref) {
  final pb = ref.watch(manageProvider.select((s) => s.pb));
  if (pb == null || ref.watch(supabaseClientProvider) != null) return pb;
  return ref.watch(localModerationsProvider).apply(pb);
});

/// Memakai fungsi server di `20261226090000_hapus_dan_nonaktif.sql`.
class SupabaseModerationDesk implements ModerationDesk {
  const SupabaseModerationDesk(this.client, this.ref);

  final SupabaseClient client;
  final Ref ref;

  Future<T> _rpc<T>(String name, [Map<String, Object?>? params]) =>
      askServer(() => client.rpc<T>(name, params: params));

  @override
  Future<Moderation?> reasonFor(ModerationTarget target, String id) =>
      askServer(() async {
        final row = await client
            .from('moderations')
            .select()
            .eq('target', target.name)
            .eq('ref_id', id)
            .maybeSingle();
        return row == null ? null : Moderation.fromJson(row);
      });

  @override
  Future<void> appeal(ModerationTarget target, String id, String text) async {
    await _rpc<void>('appeal_suspension', {
      'p_target': target.name,
      'p_id': id,
      'p_text': text,
    });
    ref.invalidate(moderationProvider((target, id)));
  }

  @override
  Future<DateTime> closePb(String pbId) async {
    final manage = ref.read(manageProvider.notifier);
    await manage.flush();
    final at = DateTime.parse(
      await _rpc<String>('request_close_pb', {'p_pb': pbId}),
    ).toLocal();
    manage.setClosing(pbId, at);
    ref.invalidate(pbDownloadProvider);
    return at;
  }

  @override
  Future<void> cancelClosePb(String pbId) async {
    await _rpc<void>('cancel_close_pb', {'p_pb': pbId});
    ref.read(manageProvider.notifier).setClosing(pbId, null);
    ref.invalidate(pbDownloadProvider);
  }

  @override
  Future<DateTime> closeShop() async {
    final at = DateTime.parse(await _rpc<String>('request_close_shop'));
    ref.read(ownShopProvider.notifier).setClosing(at.toLocal());
    ref.invalidate(allShopsProvider);
    return at.toLocal();
  }

  @override
  Future<void> cancelCloseShop() async {
    await _rpc<void>('cancel_close_shop');
    ref.read(ownShopProvider.notifier).setClosing(null);
    ref.invalidate(allShopsProvider);
  }

  @override
  Future<void> leavePb(String pbId) async {
    await _rpc<void>('leave_pb', {'p_pb': pbId});
    ref.read(membershipProvider.notifier).forget(pbId);
    unawaited(ref.read(membershipProvider.notifier).reload());
    ref.invalidate(pbDownloadProvider);
  }

  @override
  Future<void> reportPb(String pbId, SuspendReason reason, String? note) =>
      _rpc<void>('report_pb', {
        'p_pb': pbId,
        'p_reason': reason.name,
        'p_note': note,
      });

  @override
  Future<List<AdminPb>> pbs() async => [
    for (final r in await _rpc<List<dynamic>>('admin_pbs'))
      AdminPb.fromRow((r as Map).cast()),
  ];

  void _changed(ModerationTarget target) {
    if (target == ModerationTarget.toko) {
      ref.invalidate(allShopsProvider);
      return;
    }
    ref
      ..invalidate(adminPbsProvider)
      ..invalidate(pbDownloadProvider);
  }

  @override
  Future<void> suspend(
    ModerationTarget target,
    String id,
    SuspendReason reason,
    String? note,
  ) async {
    await _rpc<void>('admin_suspend', {
      'p_target': target.name,
      'p_id': id,
      'p_reason': reason.name,
      'p_note': note,
    });
    ref.invalidate(moderationProvider((target, id)));
    _changed(target);
  }

  @override
  Future<void> restore(ModerationTarget target, String id) async {
    await _rpc<void>('admin_restore', {'p_target': target.name, 'p_id': id});
    ref.invalidate(moderationProvider((target, id)));
    _changed(target);
  }

  @override
  Future<void> declineAppeal(
    ModerationTarget target,
    String id,
    String answer,
  ) async {
    await _rpc<void>('admin_decline_appeal', {
      'p_target': target.name,
      'p_id': id,
      'p_answer': answer,
    });
    ref.invalidate(moderationProvider((target, id)));
    _changed(target);
  }

  @override
  Future<void> dismissReports(String pbId) async {
    await _rpc<void>('admin_dismiss_reports', {'p_pb': pbId});
    ref.invalidate(adminPbsProvider);
  }
}

/// Alasan nonaktif dan laporan di mode tanpa server: semua akun ada di satu HP.
class LocalModerations {
  const LocalModerations({this.reasons = const {}, this.reports = const {}});

  /// Kuncinya `pb|id` atau `toko|id`.
  final Map<String, Moderation> reasons;

  /// Id PB ke laporan tiap akun.
  final Map<String, Map<String, PbReport>> reports;

  static String key(ModerationTarget target, String id) => '${target.name}|$id';

  Pb apply(Pb pb) => switch (reasons[key(ModerationTarget.pb, pb.id)]) {
    final m? => copyPb(pb, suspendedAt: m.at),
    null => pb,
  };

  Map<String, Object?> toJson() => {
    'reasons': {for (final e in reasons.entries) e.key: e.value.toJson()},
    'reports': {
      for (final e in reports.entries)
        e.key: {for (final r in e.value.entries) r.key: r.value.toJson()},
    },
  };

  static LocalModerations fromJson(Object? json) {
    final m = json! as Map<String, Object?>;
    Map<String, Object?> map(Object? v) => (v! as Map).cast();
    return LocalModerations(
      reasons: {
        for (final e in map(m['reasons']).entries)
          e.key: Moderation.fromJson(map(e.value)),
      },
      reports: {
        for (final e in map(m['reports']).entries)
          e.key: {
            for (final r in map(e.value).entries)
              r.key: PbReport.fromJson(map(r.value)),
          },
      },
    );
  }
}

class LocalModerationsNotifier extends Notifier<LocalModerations> {
  @override
  LocalModerations build() {
    final store = ref.watch(localStoreProvider);
    listenSelf(
      (_, next) => writeCached(store, CacheKeys.moderations, next.toJson()),
    );
    return readCached(
      store,
      CacheKeys.moderations,
      LocalModerations.fromJson,
      const LocalModerations(),
    );
  }

  void setReason(ModerationTarget target, String id, Moderation? value) {
    final key = LocalModerations.key(target, id);
    state = LocalModerations(
      reasons: {
        for (final e in state.reasons.entries)
          if (e.key != key) e.key: e.value,
        key: ?value,
      },
      reports: state.reports,
    );
  }

  void setReports(String pbId, Map<String, PbReport> reports) =>
      state = LocalModerations(
        reasons: state.reasons,
        reports: {...state.reports, pbId: reports},
      );

  /// Akun [email] dihapus: laporannya ikut hilang.
  void forget(String email) => state = LocalModerations(
    reasons: state.reasons,
    reports: {
      for (final e in state.reports.entries) e.key: {...e.value}..remove(email),
    },
  );
}

final localModerationsProvider =
    NotifierProvider<LocalModerationsNotifier, LocalModerations>(
      LocalModerationsNotifier.new,
    );

/// Tanpa server. Aturannya sama dengan fungsi server.
class LocalModerationDesk implements ModerationDesk {
  const LocalModerationDesk(this.ref);

  final Ref ref;

  DateTime get _now => ref.read(nowProvider)();
  LocalModerationsNotifier get _book =>
      ref.read(localModerationsProvider.notifier);
  String get _me => ref.read(sessionProvider)!.email.toLowerCase();

  @override
  Future<Moderation?> reasonFor(ModerationTarget target, String id) async => ref
      .read(localModerationsProvider)
      .reasons[LocalModerations.key(target, id)];

  Future<Moderation> _reason(ModerationTarget target, String id) async =>
      await reasonFor(target, id) ??
      (throw const RequestFailure('Sudah aktif lagi. Muat ulang dulu.'));

  @override
  Future<void> appeal(ModerationTarget target, String id, String text) async {
    final m = await _reason(target, id);
    if (m.waiting) {
      throw const RequestFailure('Pengajuan sebelumnya masih ditinjau admin.');
    }
    _book.setReason(target, id, m.appealed(text, _now));
  }

  @override
  Future<DateTime> closePb(String pbId) async {
    final manage = ref.read(manageProvider.notifier);
    final data = manage.localState(pbId);
    if (data != null && owesRefunds(data.events)) {
      throw const RequestFailure(
        'Masih ada uang member yang harus dikembalikan. Selesaikan dulu di '
        'Iuran.',
      );
    }
    final at = _now.add(closingGrace);
    manage.setClosing(pbId, at);
    return at;
  }

  @override
  Future<void> cancelClosePb(String pbId) async =>
      ref.read(manageProvider.notifier).setClosing(pbId, null);

  @override
  Future<DateTime> closeShop() async {
    final at = _now.add(closingGrace);
    ref.read(ownShopProvider.notifier).setClosing(at);
    return at;
  }

  @override
  Future<void> cancelCloseShop() async =>
      ref.read(ownShopProvider.notifier).setClosing(null);

  @override
  Future<void> leavePb(String pbId) async {
    final m = ref
        .read(membershipProvider)
        .where((m) => m.pbId == pbId)
        .firstOrNull;
    if (m == null) return;
    if (leaveBlocker(m.events, m.memberId, _now) case final reason?) {
      throw RequestFailure(reason);
    }
    ref.read(membershipProvider.notifier).forget(pbId);
    for (final email in ref.read(accountsProvider).keys) {
      LocalPbs(ref.read(localStoreProvider), email).leave(pbId, _me);
    }
  }

  @override
  Future<void> reportPb(String pbId, SuspendReason reason, String? note) async {
    final reports = ref.read(localModerationsProvider).reports[pbId];
    _book.setReports(pbId, {
      ...?reports,
      _me: PbReport(reason: reason, note: note, at: _now),
    });
  }

  @override
  Future<List<AdminPb>> pbs() async {
    final book = ref.read(localModerationsProvider);
    return [
      for (final pb in await ref.read(pbListProvider.future))
        AdminPb.of(
          pb,
          moderation:
              book.reasons[LocalModerations.key(ModerationTarget.pb, pb.id)],
          reports: [...?book.reports[pb.id]?.values]
            ..sort((a, b) => b.at.compareTo(a.at)),
        ),
    ];
  }

  @override
  Future<void> suspend(
    ModerationTarget target,
    String id,
    SuspendReason reason,
    String? note,
  ) async {
    _book.setReason(
      target,
      id,
      Moderation(reason: reason, note: note, at: _now),
    );
    if (target == ModerationTarget.toko) {
      await ref.read(hiddenShopsProvider.notifier).setHidden(id, true);
    } else {
      _book.setReports(id, const {});
    }
  }

  @override
  Future<void> restore(ModerationTarget target, String id) async {
    _book.setReason(target, id, null);
    if (target == ModerationTarget.toko) {
      await ref.read(hiddenShopsProvider.notifier).setHidden(id, false);
    }
  }

  @override
  Future<void> declineAppeal(
    ModerationTarget target,
    String id,
    String answer,
  ) async =>
      _book.setReason(target, id, (await _reason(target, id)).answered(answer));

  @override
  Future<void> dismissReports(String pbId) async =>
      _book.setReports(pbId, const {});
}

/// Masih ada uang member yang harus dikembalikan pengurus.
bool owesRefunds(Iterable<SessionEvent> events) =>
    events.any((e) => e.dues.values.any((d) => d.refund?.pending ?? false));

/// Kenapa member belum bisa keluar dari PB-nya, atau null kalau boleh. Sama
/// dengan `leave_pb` di server.
String? leaveBlocker(
  Iterable<SessionEvent> events,
  String memberId,
  DateTime now,
) {
  final mine = [
    for (final e in events)
      if (e.dues[memberId] case final due?) (e, due),
  ];
  if (mine.any(
    (x) => x.$2.billable && !x.$2.paid && x.$1.start.isBefore(now),
  )) {
    return 'Masih ada iuran yang belum lunas. Bayar dulu, lalu keluar.';
  }
  if (mine.any((x) => x.$2.refund?.pending ?? false)) {
    return 'Uangmu masih akan dikembalikan pengurus. Tunggu sampai selesai, '
        'lalu keluar.';
  }
  return null;
}
