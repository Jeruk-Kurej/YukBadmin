import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../competition/data/competition_models.dart';
import '../../competition/state/competition_providers.dart';
import '../../gear/data/gear_models.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../moderation/data/moderation.dart' show ModerationTarget;
import '../../moderation/state/moderation_providers.dart';
import 'admin_shops.dart';

/// Toko nonaktif yang pemiliknya minta ditinjau ulang dan belum dijawab.
final shopAppealsProvider = Provider.autoDispose<Set<String>>(
  (ref) => {
    for (final s in ref.watch(allShopsProvider).value ?? const <Shop>[])
      if (s.hidden &&
          (ref
                  .watch(moderationProvider((ModerationTarget.toko, s.id)))
                  .value
                  ?.waiting ??
              false))
        s.id,
  },
);

/// Angka merah di tab admin: PB yang dilaporkan atau minta ditinjau ulang,
/// lomba yang baru diajukan, dan toko yang mengajukan diri, minta ganti
/// paket, paketnya mau habis, atau minta ditinjau ulang. Yang belum termuat dihitung nol.
final adminWaitingProvider =
    Provider.autoDispose<({int pbs, int competitions, int shops})>((ref) {
      final now = ref.watch(nowProvider)();
      final pbs = ref.watch(adminPbsProvider).value ?? const [];
      final competitions = ref.watch(competitionsProvider).value ?? const [];
      final shops = ref.watch(allShopsProvider).value ?? const [];
      return (
        pbs: pbs.where((p) => p.needsReview).length,
        competitions: competitions
            .where(
              (c) =>
                  c.status == CompetitionStatus.menungguTinjauan &&
                  !c.isFinished(now),
            )
            .length,
        shops:
            ref.watch(shopAppealsProvider).length +
            shops
                .where(
                  (s) =>
                      !s.hidden &&
                          s.deleteAt == null &&
                          s.status == ShopStatus.menungguTinjauan ||
                      shopNeedsWork(s, now),
                )
                .length,
      );
    });
