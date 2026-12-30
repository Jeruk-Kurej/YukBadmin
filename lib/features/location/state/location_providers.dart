import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/local_store.dart';
import '../../pb/state/providers.dart' show accountCacheKey;
import '../data/player_location.dart';

/// Lokasi pemain untuk mengurutkan PB dari yang terdekat. Null: belum diisi.
class PlayerLocationNotifier extends Notifier<PlayerLocation?> {
  @override
  PlayerLocation? build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.location);
    listenSelf((_, next) => writeCached(store, key, next?.toJson()));
    return readCached(store, key, PlayerLocation.fromJson, null);
  }

  void set(PlayerLocation? location) => state = location;
}

final playerLocationProvider =
    NotifierProvider<PlayerLocationNotifier, PlayerLocation?>(
      PlayerLocationNotifier.new,
    );

/// Lokasi yang terakhir dipakai, yang terbaru di atas.
class RecentLocationsNotifier extends Notifier<List<PlayerLocation>> {
  static const _max = 5;

  @override
  List<PlayerLocation> build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.recentLocations);
    listenSelf(
      (_, next) => writeCached(store, key, [for (final l in next) l.toJson()]),
    );
    return readCached(
      store,
      key,
      (json) => [for (final l in json! as List) PlayerLocation.fromJson(l)!],
      const [],
    );
  }

  void set(List<PlayerLocation> locations) => state = locations;

  void add(PlayerLocation location) => state = [
    location,
    ...state.where((l) => l.name != location.name || l.area != location.area),
  ].take(_max).toList();
}

final recentLocationsProvider =
    NotifierProvider<RecentLocationsNotifier, List<PlayerLocation>>(
      RecentLocationsNotifier.new,
    );
