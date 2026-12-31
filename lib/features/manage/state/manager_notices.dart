import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../account/data/activity_feed.dart' show NoticeKind;
import '../../account/state/notices.dart';
import '../../pb/state/join_request_providers.dart';
import '../../pb_plus/pb_plus_providers.dart';
import '../data/manager_notices.dart';
import 'manage_providers.dart';

/// Notifikasi pengurus untuk PB yang sedang dibuka, dipakai lonceng di
/// Beranda pengurus, halamannya, dan notifikasi HP.
final managerNoticesProvider = Provider<List<ManagerNotice>>((ref) {
  final state = ref.watch(manageProvider);
  final pb = state.pb;
  if (pb == null) return const [];
  final now = ref.watch(nowProvider)();
  final status = ref.watch(pbPlusStatusProvider).value;
  final plus = status?.plus ?? false;
  return managerNotices(
    state,
    now,
    joins: ref.watch(pendingJoinRequestsProvider),
    plus: plus,
    plusEnds: plus && status!.endingSoon(now) ? status.planUntil : null,
    news: [
      for (final n in ref.watch(playerNoticesProvider))
        if (n.pbId == pb.id &&
            const {
              NoticeKind.newOwner,
              NoticeKind.managerAnswer,
              NoticeKind.pbSuspended,
            }.contains(n.kind))
          n,
    ],
  );
});

/// Yang menunggu pengurus, untuk angka di lonceng.
final managerWaitingProvider = Provider<int>(
  (ref) =>
      ref.watch(managerNoticesProvider).fold(0, (sum, n) => sum + n.waiting),
);
