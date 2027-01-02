import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/local_store.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;

/// Kapan terakhir admin membuka sesuatu di HP ini. Dipakai titik biru: yang
/// berubah setelahnya dianggap baru.
///
/// Kuncinya jenis dan id, misalnya `pb|123`. Lihat [AdminSeen.pb] dan
/// teman-temannya.
abstract final class AdminSeen {
  static String pb(String id) => 'pb|$id';
  static String competition(String id) => 'lomba|$id';
  static const payments = 'bayar';

  /// Bukan "sudah dibuka", tapi "pemiliknya sudah dichat dari sini".
  static String chatted(String shopId) => 'chat|$shopId';
}

/// Lama sesuatu disebut baru.
const adminNewsWindow = Duration(days: 7);

class AdminSeenNotifier extends Notifier<Map<String, DateTime>> {
  /// Yang lebih lama dari ini tidak mungkin baru lagi, jadi dibuang.
  static const _keep = Duration(days: 60);

  @override
  Map<String, DateTime> build() => readCached(
    ref.watch(localStoreProvider),
    CacheKeys.adminSeen,
    (json) => {
      for (final e in (json! as Map).entries)
        e.key as String: DateTime.parse(e.value as String),
    },
    const {},
  );

  void mark(String key) {
    final now = ref.read(nowProvider)();
    state = {
      for (final e in state.entries)
        if (now.difference(e.value) < _keep) e.key: e.value,
      key: now,
    };
    writeCached(ref.read(localStoreProvider), CacheKeys.adminSeen, {
      for (final e in state.entries) e.key: e.value.toIso8601String(),
    });
  }
}

final adminSeenProvider =
    NotifierProvider<AdminSeenNotifier, Map<String, DateTime>>(
      AdminSeenNotifier.new,
    );

/// Terjadi pada [at], masih baru, dan belum dibuka sejak itu.
bool isAdminNews(
  Map<String, DateTime> seen,
  String key,
  DateTime? at,
  DateTime now,
) => at != null && isRecent(at, now) && (seen[key]?.isBefore(at) ?? true);

/// Terjadi dalam [adminNewsWindow] terakhir.
bool isRecent(DateTime at, DateTime now) =>
    !at.isAfter(now) && now.difference(at) < adminNewsWindow;
