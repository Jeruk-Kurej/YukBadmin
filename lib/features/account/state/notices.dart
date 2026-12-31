import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../club/state/club_providers.dart';
import '../../manage/state/manage_providers.dart'
    show myPbsProvider, nowProvider;
import '../../manage/state/manager_invites.dart' show managerNewsProvider;
import '../../pb/data/join_request.dart' show JoinRequestStatus;
import '../../pb/data/pb_models.dart' show Pb;
import '../../pb/state/join_request_providers.dart';
import '../../pb/state/my_joins.dart';
import '../../pb/state/providers.dart';
import '../data/activity_feed.dart';

/// Notifikasi pemain saat ini, dipakai halaman Notifikasi, lonceng di
/// Beranda, dan notifikasi HP.
final playerNoticesProvider = Provider<List<PlayerNotice>>((ref) {
  final pbs = ref.watch(pbListProvider).value ?? const <Pb>[];
  final names = {for (final pb in pbs) pb.id: pb.name};
  final memberships = ref.watch(membershipProvider);
  final joined = {for (final m in memberships) m.pbId};
  final owned = ref.watch(myPbsProvider);
  final managed = {for (final p in owned) p.id};
  return playerNotices(
    memberships,
    ref.watch(nowProvider)(),
    names,
    // Hanya PB yang dihubungi lewat WhatsApp; permintaan di app dijawab
    // pengurus langsung di app.
    followUps: [
      for (final j in ref.watch(myJoinsProvider))
        if (j.followUp) (j.pb.id, j.at),
    ],
    inherited: [
      for (final p in owned)
        if (p.newOwner) (id: p.id, name: p.name),
    ],
    managers: ref.watch(managerNewsProvider),
    joins: [
      for (final r in ref.watch(myAnsweredJoinsProvider))
        (
          pbId: r.pbId,
          accepted: r.status == JoinRequestStatus.diterima,
          at: r.decidedAt!,
        ),
    ],
    // Pengurusnya melihat kartunya di Beranda Mode Pengurus.
    closing: [
      for (final pb in pbs)
        if (pb.deleteAt case final at?
            when joined.contains(pb.id) && !managed.contains(pb.id))
          (id: pb.id, name: pb.name, deleteAt: at),
    ],
    suspended: [
      for (final pb in pbs)
        if (pb.suspendedAt case final at? when managed.contains(pb.id))
          (id: pb.id, name: pb.name, at: at),
    ],
  );
});
