import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../app/smash_splash.dart';
import '../../../core/data/local_store.dart';
import '../../../core/data/supabase_config.dart';
import '../../../core/notifications/phone_notifications.dart';
import '../../../core/notifications/push_notifications.dart';
import '../../club/state/club_providers.dart';
import '../../pb/state/providers.dart';

/// Mencatat alamat HP ini di server untuk akun yang sedang masuk.
typedef PushRegistrar = Future<void> Function(String address, String platform);

/// Null di mode lokal: tidak ada server yang mengirim.
final pushRegistrarProvider = Provider<PushRegistrar?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  if (client == null) return null;
  return (address, platform) => registerPushDevice(
    (params) => client.rpc('register_push_device', params: params),
    address,
    platform,
  );
});

/// Mendaftarkan HP sekaligus memberi tahu server bahwa app ini menampilkan
/// pengingat bergambar dan mengganti ikonnya sendiri. Hanya Android; HP
/// lain tetap menerima notifikasi biasa.
Future<void> registerPushDevice(
  Future<void> Function(Map<String, Object?> params) call,
  String address,
  String platform,
) async {
  final params = {'p_fid': address, 'p_platform': platform};
  try {
    await call({...params, 'p_mascot': platform == 'android'});
  } on PostgrestException catch (error) {
    // Server belum mengenal p_mascot: tetap terdaftar dengan cara lama.
    if (error.code != 'PGRST202') rethrow;
    await call(params);
  }
}

/// Menghubungkan HP ini dengan akun yang masuk, dan memutuskannya saat akun
/// keluar. True berarti pengingat iuran untuk akun ini dikirim server.
class PushRegistrationNotifier extends Notifier<bool> {
  /// Pendaftaran dan pemutusan dijalankan bergantian, supaya keluar lalu
  /// cepat-cepat masuk lagi tidak menghapus alamat yang baru didaftarkan.
  Future<void> _queue = Future.value();

  /// Batas tunggu Firebase, supaya satu yang macet tidak menahan antrean.
  static const _limit = Duration(seconds: 30);
  var _asked = false;

  /// Akun dan alamat yang sudah dicatat server sejak app dibuka.
  (String, String)? _recorded;

  @override
  bool build() {
    final push = ref.watch(pushServiceProvider);
    if (push == null || ref.watch(pushRegistrarProvider) == null) return false;

    final changes = push.addresses.listen(
      (address) => _onAddress(address, push.platform),
    );
    final open = push.whileOpen.listen(_show);
    // Gagal karena tanpa internet: dicoba lagi saat app dibuka kembali.
    final lifecycle = AppLifecycleListener(onResume: _retry);
    ref.onDispose(() {
      changes.cancel();
      open.cancel();
      lifecycle.dispose();
    });
    // Sengaja listen, bukan watch: kalau bagian ini dibangun ulang tiap ganti
    // akun, alamat yang datang tepat saat itu bisa terlewat.
    ref.listen(sessionProvider.select((s) => s?.email), (_, account) {
      state = account != null && _registered == account;
      _sync();
    });
    _askWhenMember(push);
    Future.microtask(_sync);
    final account = ref.read(sessionProvider)?.email;
    return account != null && _registered == account;
  }

  /// Akun yang alamat HP-nya terakhir dicatat server.
  String? get _registered => _cached(CacheKeys.pushAccount);

  String? _cached(String key) => readCached<String?>(
    ref.read(localStoreProvider),
    key,
    (json) => json as String?,
    null,
  );

  void _cache(String key, String? value) =>
      writeCached(ref.read(localStoreProvider), key, value);

  /// Yang dilihat [_recorded], bukan [_registered]: HP yang terdaftar lewat
  /// versi app lama harus mendaftar ulang sekali supaya mendapat pengingat
  /// bergambar, walau percobaan saat app dibuka gagal karena tanpa internet.
  void _retry() {
    final account = ref.read(sessionProvider)?.email;
    if (account == null ? _registered != null : _recorded?.$1 != account) {
      _sync();
    }
  }

  Future<void> _run(Future<void> Function() job) =>
      _queue = _queue.then((_) async {
        if (!ref.mounted) return;
        try {
          await job();
        } catch (error) {
          debugPrint('Alamat notifikasi HP belum tercatat: $error');
        }
      });

  Future<void> _sync() => _run(() async {
    final push = ref.read(pushServiceProvider);
    if (push == null || ref.read(pushRegistrarProvider) == null) return;
    if (ref.read(sessionProvider) != null) {
      await push.register().timeout(_limit);
      // Firebase belum tentu mengirim ulang alamat yang sudah pernah
      // diberikan, misalnya saat HP berganti akun.
      if (_cached(CacheKeys.pushAddress) case final address?) {
        await _record(address, push.platform);
      }
    } else if (_registered != null || _cached(CacheKeys.pushAddress) != null) {
      await push.forget().timeout(_limit);
      _cache(CacheKeys.pushAccount, null);
      _cache(CacheKeys.pushAddress, null);
      _recorded = null;
    }
  });

  void _onAddress(String address, String platform) => _run(() async {
    _cache(CacheKeys.pushAddress, address);
    await _record(address, platform);
  });

  Future<void> _record(String address, String platform) async {
    final account = ref.read(sessionProvider)?.email;
    final register = ref.read(pushRegistrarProvider);
    if (account == null || register == null) return;
    if (_recorded != (account, address)) {
      await register(address, platform);
      if (!ref.mounted) return;
      _recorded = (account, address);
      _cache(CacheKeys.pushAccount, account);
    }
    if (ref.read(sessionProvider)?.email == account) state = true;
  }

  /// Izin diminta begitu akun ini punya PB, karena notifikasi yang datang saat
  /// app tertutup tidak bisa meminta izin sendiri.
  void _askWhenMember(PushService push) {
    ref.listen(membershipProvider.select((m) => m.isNotEmpty), (_, member) {
      if (!member || _asked) return;
      _asked = true;
      // Jangan menutupi pembuka app.
      final wait = ref.read(splashEnabledProvider)
          ? splashDuration + const Duration(seconds: 1)
          : Duration.zero;
      Timer(wait, () async {
        try {
          await push.askPermission();
        } catch (error) {
          debugPrint('Izin notifikasi tidak bisa diminta: $error');
        }
      });
    }, fireImmediately: true);
  }

  void _show(PushMessage message) => ref
      .read(phoneNotifierProvider)
      ?.show(
        id: message.topic.hashCode & 0x7fffffff,
        title: message.title,
        body: message.body,
        topic: message.topic,
      );
}

final pushRegistrationProvider =
    NotifierProvider<PushRegistrationNotifier, bool>(
      PushRegistrationNotifier.new,
    );
