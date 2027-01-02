import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

import '../../../core/data/load_state.dart';
import '../../../core/data/local_store.dart';
import '../../../core/data/supabase_config.dart';
import '../../location/state/location_providers.dart';
import '../data/pb_codec.dart';
import '../data/pb_models.dart';
import '../../manage/state/manage_providers.dart';
import '../../moderation/state/moderation_providers.dart';
import '../data/pb_repository.dart';
import '../data/supabase_pb_repository.dart';

/// PB dari Supabase kalau dikonfigurasi, kalau tidak dari data contoh.
final pbRepositoryProvider = Provider<PbRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null
      ? const SeedPbRepository()
      : SupabasePbRepository(client);
});

/// Gambar peta diunduh dari OpenStreetMap. Tes mematikannya karena tes
/// tidak boleh mengakses jaringan.
final mapTilesEnabledProvider = Provider<bool>((ref) => true);

/// Jeda sebelum daftar PB yang gagal diunduh dicoba lagi, selama daftar
/// terakhir masih bisa ditampilkan.
const pbListRetryDelay = Duration(seconds: 30);

/// Daftar PB dari server atau data contoh, sebelum digabung dengan PB sendiri.
///
/// Terpisah dari [pbListProvider] supaya mengubah PB sendiri, misalnya
/// menambah member, tidak mengunduh ulang semua PB. Daftar terakhir disimpan
/// di HP, jadi saat app dibuka lagi Jadwalmu dan Cari PB langsung terisi
/// selagi yang baru diunduh.
class PbDownloadNotifier extends AsyncNotifier<List<Pb>> {
  /// Bertambah tiap mulai mengunduh, supaya hasil yang datang terlambat tidak
  /// menimpa yang lebih baru.
  var _run = 0;

  @override
  FutureOr<List<Pb>> build() {
    // Membuka PB lain: salinan PB yang tadi dibuka sudah lama.
    ref.watch(manageProvider.select((s) => s.pb?.id));
    final repository = ref.watch(pbRepositoryProvider);
    if (ref.watch(supabaseClientProvider) == null) return repository.fetchAll();

    final store = ref.watch(localStoreProvider);
    final run = ++_run;
    Future<List<Pb>> download() async {
      final list = await repository.fetchAll();
      writeCached(store, CacheKeys.pbList, [
        for (final pb in list) pbToJson(pb),
      ]);
      return list;
    }

    final saved = readCached<List<Pb>?>(
      store,
      CacheKeys.pbList,
      (json) => [for (final pb in json! as List) pbFromJson(pb)],
      null,
    );
    if (saved == null) return download();

    Timer? retry;
    ref.onDispose(() => retry?.cancel());
    bool current() => ref.mounted && run == _run;
    download().then(
      (list) {
        if (current()) state = AsyncData(list);
      },
      onError: (_) {
        if (current()) retry = Timer(pbListRetryDelay, ref.invalidateSelf);
      },
    );
    return saved;
  }
}

final pbDownloadProvider = AsyncNotifierProvider<PbDownloadNotifier, List<Pb>>(
  PbDownloadNotifier.new,
);

/// Semua PB yang terdaftar, termasuk PB yang didaftarkan pengguna sendiri.
/// PB sendiri diambil dari data pengurus (paling baru di HP ini) dan
/// salinannya dari server tidak ikut, supaya tidak tampil dua kali.
final pbListProvider = FutureProvider<List<Pb>>((ref) async {
  final own = ref.watch(managedPbProvider);
  final local = ref.watch(supabaseClientProvider) == null
      ? ref.watch(localModerationsProvider)
      : null;
  // Galatnya diteruskan sekarang juga. `.future` menunggu sampai semua
  // percobaan ulang selesai, sekitar setengah menit tanpa kabar.
  final failure = ref.watch(
    pbDownloadProvider.select(
      (list) => loadFailed(list) ? (list.error!, list.stackTrace!) : null,
    ),
  );
  if (failure case (final error, final stack)) {
    Error.throwWithStackTrace(error, stack);
  }
  final list = await ref.watch(pbDownloadProvider.future);
  return [
    ?own,
    for (final pb in list)
      if (pb.id != own?.id) local?.apply(pb) ?? pb,
  ];
});

/// "Coba lagi" untuk daftar PB.
void reloadPbs(WidgetRef ref) => ref.invalidate(pbDownloadProvider);

final pbByIdProvider = Provider.family<AsyncValue<Pb?>, String>((ref, id) {
  return ref
      .watch(pbListProvider)
      .orFailed
      .whenData((list) => list.where((pb) => pb.id == id).firstOrNull);
});

/// Kunci cache [base] milik satu akun.
String accountKey(String base, String email) => '$base:${email.toLowerCase()}';

/// Membuang semua data akun [email] yang tersimpan di HP ini.
void forgetAccountCache(LocalStore store, String email) {
  for (final base in CacheKeys.perAccount) {
    store.remove(accountKey(base, email));
  }
}

/// Kunci cache untuk data milik akun yang sedang masuk, supaya tiap akun punya
/// datanya sendiri dan tidak hilang saat keluar. Data dari versi lama (satu
/// kunci untuk semua akun) dipindahkan ke akun pertama yang membukanya.
String accountCacheKey(Ref ref, String base) {
  final store = ref.watch(localStoreProvider);
  final email = ref.watch(sessionProvider.select((s) => s?.email));
  if (email == null) return base;
  final key = accountKey(base, email);
  final old = store.read(base);
  if (old != null && store.read(key) == null) {
    store.write(key, old);
    store.remove(base);
  }
  return key;
}

/// Pengguna yang sedang masuk. Null berarti belum masuk.
class SessionUser {
  const SessionUser({
    required this.name,
    required this.email,
    this.emailVerified = true,
  });
  final String name;
  final String email;

  /// Daftar dengan email belum diverifikasi. Tidak menahan pengguna;
  /// hanya pengingat di Akun (P14b).
  final bool emailVerified;

  /// Supabase mengabarkan sesi yang sama berkali-kali (saat app dibuka dan
  /// tiap tokennya diperbarui). Isinya sama berarti tidak ada yang perlu
  /// dimuat ulang.
  @override
  bool operator ==(Object other) =>
      other is SessionUser &&
      other.name == name &&
      other.email == email &&
      other.emailVerified == emailVerified;

  @override
  int get hashCode => Object.hash(name, email, emailVerified);

  String get firstName => name.split(' ').first;

  String get initials {
    final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }
}

class SessionNotifier extends Notifier<SessionUser?> {
  @override
  SessionUser? build() {
    // Dengan Supabase, sesi mengikuti Supabase Auth (tersimpan aman oleh
    // pustaka Supabase), bukan cache lokal.
    final client = ref.watch(supabaseClientProvider);
    if (client != null) {
      final sub = client.auth.onAuthStateChange.listen(
        (data) => state = _open(data.session?.user),
      );
      ref.onDispose(sub.cancel);
      return _open(client.auth.currentUser);
    }
    final store = ref.watch(localStoreProvider);
    listenSelf(
      (_, next) => writeCached(
        store,
        CacheKeys.session,
        next == null
            ? null
            : {
                'name': next.name,
                'email': next.email,
                'emailVerified': next.emailVerified,
              },
      ),
    );
    return readCached<SessionUser?>(store, CacheKeys.session, (json) {
      final m = json! as Map<String, Object?>;
      return SessionUser(
        name: m['name']! as String,
        email: m['email']! as String,
        emailVerified: (m['emailVerified'] as bool?) ?? true,
      );
    }, null);
  }

  /// Email yang akunnya sudah dihapus bisa didaftarkan lagi. Data akun lama
  /// yang masih tersimpan di HP ini dibuang dulu, supaya akun barunya mulai
  /// dari kosong.
  SessionUser? _open(User? user) {
    final session = sessionUserFromSupabase(user);
    if (user == null || session == null) return session;
    final store = ref.read(localStoreProvider);
    final key = accountKey(CacheKeys.accountId, session.email);
    final known = store.read(key);
    if (known == user.id) return session;
    if (known != null) forgetAccountCache(store, session.email);
    store.write(key, user.id);
    return session;
  }

  /// Langsung masuk ke akun contoh, tanpa kata sandi. Hanya untuk tes;
  /// layar Masuk memakai [AccountsNotifier].
  void signInDemo() =>
      state = const SessionUser(name: 'Bryan Carlie', email: 'bryan@contoh.id');

  /// Membuka sesi untuk akun yang sudah dicek [AccountsNotifier].
  void signInEmail({
    required String name,
    required String email,
    bool newAccount = false,
  }) =>
      state = SessionUser(name: name, email: email, emailVerified: !newAccount);

  /// Nama baru untuk sesi yang sedang berjalan (lihat
  /// `AuthService.updateName`, yang juga menyimpannya ke akun).
  void rename(String name) {
    final user = state;
    if (user == null) return;
    state = SessionUser(
      name: name,
      email: user.email,
      emailVerified: user.emailVerified,
    );
  }

  void signOut() {
    state = null;

    ref.read(supabaseClientProvider)?.auth.signOut();
  }
}

/// Pengguna Supabase ke [SessionUser]. Nama dari metadata saat daftar.
SessionUser? sessionUserFromSupabase(User? user) {
  if (user == null) return null;
  final email = user.email ?? '';
  final meta = user.userMetadata?['name'];
  return SessionUser(
    name: meta is String && meta.trim().isNotEmpty
        ? meta.trim()
        : email.split('@').first,
    email: email,
    emailVerified: user.emailConfirmedAt != null,
  );
}

/// Pengaturan privasi: profil (nama, level, kecamatan) terlihat sesama member.
class ProfilePublicNotifier extends Notifier<bool> {
  @override
  bool build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.profilePublic);
    listenSelf((_, next) => writeCached(store, key, next));
    final client = ref.watch(supabaseClientProvider);
    if (client != null) {
      // Pilihan ini menentukan apakah profil tampil di Detail PB (P8c).
      listenSelf((_, next) async {
        final id = client.auth.currentUser?.id;
        if (id == null) return;
        try {
          await client
              .from('profiles')
              .update({'profile_public': next})
              .eq('id', id);
        } on Exception {
          // Dicoba lagi saat pengguna mengubahnya lagi.
        }
      });
    }
    return readCached<bool>(
      store,
      key,
      (json) => json! as bool,
      // Mati sejak awal: tampil di daftar member harus dipilih sendiri.
      false,
    );
  }

  void set(bool value) => state = value;
}

final profilePublicProvider = NotifierProvider<ProfilePublicNotifier, bool>(
  ProfilePublicNotifier.new,
);

/// Izin agar toko melihat nama pemain yang menekan produk tokonya (Statistik
/// Pengunjung). Mati sejak awal dan terpisah dari persetujuan lain.
class ShareInterestNotifier extends Notifier<bool> {
  @override
  bool build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.shareInterest);
    listenSelf((_, next) => writeCached(store, key, next));
    final client = ref.watch(supabaseClientProvider);
    if (client != null) {
      listenSelf((_, next) async {
        final id = client.auth.currentUser?.id;
        if (id == null) return;
        try {
          await client
              .from('profiles')
              .update({'share_interest': next})
              .eq('id', id);
        } on Exception {
          // Dicoba lagi saat pengguna mengubahnya lagi.
        }
      });
    }
    return readCached<bool>(store, key, (json) => json! as bool, false);
  }

  void set(bool value) => state = value;
}

final shareInterestProvider = NotifierProvider<ShareInterestNotifier, bool>(
  ShareInterestNotifier.new,
);

final sessionProvider = NotifierProvider<SessionNotifier, SessionUser?>(
  SessionNotifier.new,
);

class PreferencesNotifier extends Notifier<PlayerPreferences> {
  @override
  PlayerPreferences build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.preferences);
    listenSelf((_, next) => writeCached(store, key, preferencesToJson(next)));
    return readCached(
      store,
      key,
      preferencesFromJson,
      const PlayerPreferences(),
    );
  }

  void save(PlayerPreferences prefs) => state = prefs;
}

final preferencesProvider =
    NotifierProvider<PreferencesNotifier, PlayerPreferences>(
      PreferencesNotifier.new,
    );

class FilterNotifier extends Notifier<PbFilter> {
  @override
  PbFilter build() {
    // Akun berganti: saringan akun sebelumnya tidak ikut terbawa.
    ref.watch(sessionProvider.select((s) => s?.email));
    // "Dalam 5 km" dari tempat lama belum tentu ada isinya di tempat baru.
    ref.listen(
      playerLocationProvider,
      (_, _) => state = state.copyWith(clearMaxKm: true),
    );
    return const PbFilter();
  }

  void set(PbFilter filter) => state = filter;
  void setQuery(String query) => state = state.copyWith(query: query);
  void reset() => state = PbFilter(query: state.query);
}

final filterProvider = NotifierProvider<FilterNotifier, PbFilter>(
  FilterNotifier.new,
);

/// PB yang lolos filter aktif, dari yang terdekat dengan lokasi pemain. Yang
/// sama jauhnya, atau semuanya kalau lokasinya belum diisi: yang paling cocok
/// dengan preferensi pemain lebih dulu, lalu urutan semula. PB tanpa titik di
/// peta ada di akhir.
final filteredPbProvider = Provider<AsyncValue<List<Pb>>>((ref) {
  final filter = ref.watch(filterProvider);
  final prefs = ref.watch(preferencesProvider);
  final from = ref.watch(playerLocationProvider);
  return ref.watch(pbListProvider).orFailed.whenData((list) {
    final found = [
      for (final (i, pb) in list.indexed)
        if (filter.matches(pb, from))
          (
            pb: pb,
            km: from?.kmToPb(pb) ?? double.infinity,
            score: prefs.scoreFor(pb),
            index: i,
          ),
    ];
    found.sort((a, b) {
      if (a.km != b.km) return a.km.compareTo(b.km);
      if (a.score != b.score) return b.score.compareTo(a.score);
      return a.index.compareTo(b.index);
    });
    return [for (final f in found) f.pb];
  });
});

class SavedNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.saved);
    listenSelf((_, next) => writeCached(store, key, next.toList()));
    return readCached<Set<String>>(
      store,
      key,
      (json) => {for (final id in json! as List) id as String},
      const {},
    );
  }

  void add(String pbId) => state = {...state, pbId};

  /// Mengembalikan true kalau PB sekarang tersimpan.
  bool toggle(String pbId) {
    final next = {...state};
    final nowSaved = next.add(pbId);
    if (!nowSaved) next.remove(pbId);
    state = next;
    return nowSaved;
  }
}

final savedProvider = NotifierProvider<SavedNotifier, Set<String>>(
  SavedNotifier.new,
);

final savedPbProvider = Provider<AsyncValue<List<Pb>>>((ref) {
  final saved = ref.watch(savedProvider);
  return ref
      .watch(pbListProvider)
      .orFailed
      .whenData((list) => list.where((pb) => saved.contains(pb.id)).toList());
});

/// PB yang sudah dihubungi pemain lewat WhatsApp, dengan waktunya.
/// Balasan pengurus tidak tercatat karena percakapan terjadi di WhatsApp.
class ContactedNotifier extends Notifier<Map<String, DateTime>> {
  @override
  Map<String, DateTime> build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.contacted);
    listenSelf(
      (_, next) => writeCached(store, key, {
        for (final e in next.entries) e.key: e.value.toIso8601String(),
      }),
    );
    return readCached<Map<String, DateTime>>(
      store,
      key,
      (json) => {
        for (final e in (json! as Map).entries)
          e.key as String: DateTime.parse(e.value as String),
      },
      const {},
    );
  }

  void mark(String pbId, DateTime at) => state = {...state, pbId: at};
}

final contactedProvider =
    NotifierProvider<ContactedNotifier, Map<String, DateTime>>(
      ContactedNotifier.new,
    );

/// PB yang sudah dihubungi, terbaru di atas.
final contactedPbProvider = Provider<List<(Pb, DateTime)>>((ref) {
  final contacted = ref.watch(contactedProvider);
  final list = ref.watch(pbListProvider).value ?? const <Pb>[];
  return [
    for (final pb in list)
      if (contacted[pb.id] case final at?) (pb, at),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
});
