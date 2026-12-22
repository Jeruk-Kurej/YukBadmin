import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/data/local_store.dart';
import '../features/pb/state/providers.dart'
    show accountCacheKey, sessionProvider;
import 'platform.dart';

/// Gaya app yang dipilih admin di Akun: ikuti HP, selalu iOS, atau selalu
/// Android. Dipakai untuk memeriksa dan mendemokan kedua gaya di satu HP.
///
/// Disimpan per akun di HP ini, jadi saat admin keluar app kembali mengikuti
/// HP. Pengguna lain tidak punya pilihannya.
class LookNotifier extends Notifier<YbLook> {
  @override
  YbLook build() {
    if (ref.watch(sessionProvider.select((s) => s == null))) {
      return YbLook.system;
    }
    return readCached(
      ref.watch(localStoreProvider),
      accountCacheKey(ref, CacheKeys.look),
      (json) => YbLook.values.byName(json! as String),
      YbLook.system,
    );
  }

  void set(YbLook look) {
    writeCached(
      ref.read(localStoreProvider),
      accountCacheKey(ref, CacheKeys.look),
      look.name,
    );
    state = look;
  }
}

final lookProvider = NotifierProvider<LookNotifier, YbLook>(LookNotifier.new);
