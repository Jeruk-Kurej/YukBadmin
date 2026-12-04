import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/local_store.dart';
import '../../../core/data/photo_upload.dart';
import '../../../core/data/supabase_config.dart';
import '../../pb/state/providers.dart' show accountCacheKey, sessionProvider;

/// Foto profil di server: kolom `profiles.avatar_url`, berkas di bucket
/// publik `profil-media/<id akun>/`.
abstract interface class AvatarBackend {
  /// Id akun yang masuk, dipakai sebagai folder di bucket.
  String? get userId;
  Future<String?> load();
  Future<void> save(String? url);
}

class SupabaseAvatarBackend implements AvatarBackend {
  const SupabaseAvatarBackend(this.client);
  final SupabaseClient client;

  @override
  String? get userId => client.auth.currentUser?.id;

  @override
  Future<String?> load() async {
    final id = userId;
    if (id == null) return null;
    final row = await client
        .from('profiles')
        .select('avatar_url')
        .eq('id', id)
        .maybeSingle();
    return row?['avatar_url'] as String?;
  }

  @override
  Future<void> save(String? url) async {
    final id = userId;
    if (id == null) return;
    await client.from('profiles').update({'avatar_url': url}).eq('id', id);
  }
}

/// Null di mode lokal: foto profil hanya di perangkat.
final avatarBackendProvider = Provider<AvatarBackend?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : SupabaseAvatarBackend(client);
});

/// Foto profil pengguna yang masuk: alamat web, berkas di perangkat, atau
/// null (inisial yang tampil).
class AvatarNotifier extends Notifier<String?> {
  @override
  String? build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.avatar);
    listenSelf((_, next) => writeCached(store, key, next));
    final backend = ref.watch(avatarBackendProvider);
    final signedIn = ref.watch(sessionProvider.select((s) => s != null));
    if (backend != null && signedIn) {
      Future.microtask(() async {
        try {
          final url = await backend.load();
          if (ref.mounted && url != null) state = url;
        } on Exception {
          // Tetap memakai cache.
        }
      });
    }
    return readCached<String?>(store, key, (json) => json as String?, null);
  }

  /// Mengganti foto ([localPath] dari kamera atau galeri) atau menghapusnya
  /// (null). Dengan Supabase, foto diunggah dulu supaya terlihat di HP lain.
  /// Melempar galat kalau gagal terkirim; foto tetap tampil di HP ini.
  Future<void> change(String? localPath) async {
    final previous = state;
    state = localPath;
    final backend = ref.read(avatarBackendProvider);
    final uploader = ref.read(photoUploaderProvider);
    final uid = backend?.userId;
    if (backend == null || uploader == null || uid == null) return;
    try {
      final url = localPath == null
          ? null
          : await uploader.upload(
              bucket: 'profil-media',
              folder: uid,
              localPath: localPath,
            );
      await backend.save(url);
      if (ref.mounted && state == localPath) state = url;
    } on Object {
      if (ref.mounted && localPath == null) state = previous;
      rethrow;
    }
  }
}

final avatarProvider = NotifierProvider<AvatarNotifier, String?>(
  AvatarNotifier.new,
);
