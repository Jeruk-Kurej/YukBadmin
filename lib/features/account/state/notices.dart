import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../club/state/club_providers.dart';
import '../../manage/state/manage_providers.dart'
    show myPbsProvider, nowProvider;
import '../../manage/state/manager_invites.dart' show managerNewsProvider;
import '../../pb/data/pb_models.dart' show Pb;
import '../../pb/state/my_joins.dart';
import '../../pb/state/providers.dart';
import '../data/activity_feed.dart';

/// Notifikasi pemain saat ini, dipakai halaman Notifikasi, lonceng di
/// Beranda, dan notifikasi HP.
final playerNoticesProvider = Provider<List<PlayerNotice>>((ref) {
  final names = {
    for (final pb in ref.watch(pbListProvider).value ?? const <Pb>[])
      pb.id: pb.name,
  };
  return playerNotices(
    ref.watch(membershipProvider),
    ref.watch(nowProvider)(),
    names,
    // Hanya PB yang dihubungi lewat WhatsApp; permintaan di app dijawab
    // pengurus langsung di app.
    followUps: [
      for (final j in ref.watch(myJoinsProvider))
        if (j.followUp) (j.pb.id, j.at),
    ],
    inherited: [
      for (final p in ref.watch(myPbsProvider))
        if (p.newOwner) (id: p.id, name: p.name),
    ],
    managers: ref.watch(managerNewsProvider),
  );
});
