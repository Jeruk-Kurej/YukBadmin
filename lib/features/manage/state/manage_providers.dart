import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/local_store.dart';
import '../../../core/data/reload_queue.dart';
import '../../../core/data/supabase_config.dart';
import '../../../core/widgets/photo.dart'
    show photoDocumentsDir, resolvePhotoPath, storagePrefix;
import '../data/ask_server.dart' show RequestFailure;
import '../data/manage_sync.dart';
import '../data/manage_codec.dart';

import '../../pb/data/pb_models.dart';
import '../../pb/state/providers.dart' show accountCacheKey, sessionProvider;
import '../data/dues_note.dart';
import '../data/import_parser.dart';
import '../data/photo_note_reader.dart';
import '../data/manage_models.dart';
import '../data/repeat.dart';

final noteParserProvider = Provider<NoteParser>(
  (ref) => const RuleBasedNoteParser(),
);

/// Pembaca foto catatan lewat AI di server, atau null kalau app berjalan
/// tanpa Supabase (baca foto tidak tersedia).
final photoNoteReaderProvider = Provider<PhotoNoteReader?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : EdgePhotoNoteReader(client);
});

/// Apakah pengurus sudah membuka atau menutup panduan singkat. Masih di
/// memori, jadi kartu panduan muncul lagi setiap app dibuka ulang.
class ManagerGuideSeenNotifier extends Notifier<bool> {
  @override
  bool build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.guideSeen);
    listenSelf((_, next) => writeCached(store, key, next));
    return readCached(store, key, (j) => j! as bool, false);
  }

  void markSeen() => state = true;
}

final managerGuideSeenProvider =
    NotifierProvider<ManagerGuideSeenNotifier, bool>(
      ManagerGuideSeenNotifier.new,
    );

/// Status kirim perubahan pengurus ke server.
enum SyncStatus {
  tersimpan,
  mengirim,

  /// Belum terkirim karena koneksi; dicoba lagi sendiri.
  tertunda,

  /// Server menolak sebagian perubahan. Yang tampil sudah data server lagi.
  ditolak,
}

/// Jeda sebelum perubahan yang tertunda dicoba lagi.
const syncRetryDelay = Duration(seconds: 30);

/// Jeda sebelum data PB ditulis ke HP, dihitung dari perubahan terakhir.
const manageSaveDelay = Duration(seconds: 2);

class SyncStatusNotifier extends Notifier<SyncStatus> {
  @override
  SyncStatus build() => SyncStatus.tersimpan;

  void set(SyncStatus s) => state = s;
}

final syncStatusProvider = NotifierProvider<SyncStatusNotifier, SyncStatus>(
  SyncStatusNotifier.new,
);

/// Galat terakhir saat memuat data PB dari server, atau null kalau berhasil.
/// Ditampilkan di Beranda pengurus supaya HP tidak diam-diam memakai data
/// lama.
class ManageLoadErrorNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? error) => state = error;
}

final manageLoadErrorProvider =
    NotifierProvider<ManageLoadErrorNotifier, String?>(
      ManageLoadErrorNotifier.new,
    );

/// Foto yang masih berupa berkas di HP (belum terunggah).
bool isUnsentPhoto(String? p) =>
    p != null &&
    p.isNotEmpty &&
    !p.startsWith('http') &&
    !p.startsWith(storagePrefix);

/// [remote] dengan foto dari [local] yang belum ada di server, atau null
/// kalau tidak ada yang perlu dipasang lagi.
Pb? keepUnsentPhotos(Pb? local, Pb? remote) {
  if (local == null || remote == null || local.id != remote.id) return null;
  final logo = remote.logoPath == null && local.logoPath != null
      ? local.logoPath
      : null;
  final photos = remote.photoPaths.isEmpty && local.photoPaths.isNotEmpty
      ? local.photoPaths
      : null;
  if (logo == null && photos == null) return null;
  return copyPb(remote, logoPath: logo, photoPaths: photos);
}

/// Hasil "Ingatkan semua": siapa yang dikirimi notifikasi, siapa yang dilewati
/// karena baru diingatkan, dan siapa yang tidak punya akun.
class ReminderOutcome {
  const ReminderOutcome({
    required this.sent,
    required this.recent,
    required this.noAccount,
  });

  final List<Member> sent;
  final List<Member> recent;
  final List<Member> noAccount;
}

/// Jam saat ini. Dijadikan provider supaya bisa diganti di tes.
final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Daftar PB yang diurus akun ini, seperti yang terakhir diketahui.
class ManagedPbsNotifier extends Notifier<List<ManagedPb>> {
  @override
  List<ManagedPb> build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.managedPbs);
    listenSelf(
      (_, next) => writeCached(store, key, [for (final p in next) p.toJson()]),
    );
    return readCached(
      store,
      key,
      (j) => [for (final p in j! as List) ManagedPb.fromJson(p)],
      const <ManagedPb>[],
    );
  }

  void replace(List<ManagedPb> pbs) => state = pbs;

  void add(ManagedPb pb) => state = [...state.where((p) => p.id != pb.id), pb];
}

final managedPbsProvider =
    NotifierProvider<ManagedPbsNotifier, List<ManagedPb>>(
      ManagedPbsNotifier.new,
    );

/// PB untuk pemilih: daftar tersimpan, dengan PB yang sedang dibuka selalu
/// ikut dan namanya mengikuti data terbaru.
final myPbsProvider = Provider<List<ManagedPb>>((ref) {
  final saved = ref.watch(managedPbsProvider);
  final active = ref.watch(manageProvider.select((s) => s.pb));
  if (active == null) return saved;
  final known = saved.any((p) => p.id == active.id);
  ManagedPb latest({required bool owner, bool synced = false}) => ManagedPb(
    id: active.id,
    name: active.name,
    owner: owner,
    newOwner: owner && active.manager.whatsapp.isEmpty,
    synced: synced,
  );
  return [
    for (final p in saved)
      p.id == active.id ? latest(owner: p.owner, synced: p.synced) : p,
    if (!known) latest(owner: true),
  ];
});

/// Data PB yang sedang dibuka. PB lain milik akun yang sama disimpan terpisah
/// dan dipasang lewat [switchPb].
class ManageNotifier extends Notifier<ManageState> {
  var _seq = 0;
  static final _random = Random();

  /// True saat state diganti dari server, supaya tidak dikirim balik.
  var _applyingRemote = false;

  /// Perubahan yang belum sampai ke server, per akun. Disimpan di HP supaya
  /// tidak hilang saat app ditutup.
  var _pending = <SyncOp>[];
  void Function() _savePending = () {};
  Future<void>? _pushing;

  /// Bertambah tiap ada perubahan, untuk mengenali data server yang basi.
  int get changes => _changes;
  var _changes = 0;
  Timer? _retry;

  late ReloadQueue _reloads;

  /// PB yang sudah dimuat utuh dari server sejak akun ini dibuka. Null kalau
  /// belum pernah berhasil; id-nya null kalau akun ini tidak mengurus PB.
  ({String? pbId})? _loaded;

  /// Data yang belum ditulis ke HP, dan jeda sebelum menulisnya.
  void Function()? _unsaved;
  Timer? _saving;

  /// Dengan server, perubahan beruntun ditulis ke HP satu kali: seluruh
  /// riwayat PB ikut ditulis ulang, dan di HP lama itu terasa tiap ketukan.
  /// Tidak ada yang hilang kalau app mati sebelum sempat ditulis, karena
  /// perubahan yang belum terkirim lebih dulu masuk antrean yang tersimpan.
  void _saveSoon(void Function() save) {
    _unsaved = save;
    _saving?.cancel();
    _saving = Timer(manageSaveDelay, saveNow);
  }

  /// Menulis yang masih tertunda, misalnya sebelum app diminimalkan.
  void saveNow() {
    _saving?.cancel();
    final save = _unsaved;
    _unsaved = null;
    save?.call();
  }

  @override
  ManageState build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.manage);
    final client = ref.watch(supabaseClientProvider);
    listenSelf((_, next) {
      void save() => writeCachedText(store, key, manageStateToText(next));
      client == null ? save() : _saveSoon(save);
    });
    ref.onDispose(saveNow);
    _reloads = ReloadQueue(_reload);
    _loaded = null;
    final signedIn = ref.watch(sessionProvider.select((s) => s != null));
    final restored = readCached(
      store,
      key,
      manageStateFromJson,
      const ManageState(),
    );
    _retry?.cancel();
    ref.onDispose(() => _retry?.cancel());
    _pending = [];
    if (client != null && signedIn) {
      final queueKey = accountCacheKey(ref, CacheKeys.manageQueue);
      final queue = _pending = readCached(
        store,
        queueKey,
        (j) => [for (final op in j! as List) SyncOp.fromJson(op)],
        <SyncOp>[],
      );
      _savePending = () =>
          writeCached(store, queueKey, [for (final op in queue) op.toJson()]);
      // Mode Supabase: setiap perubahan dikirim sebagai selisih baris.
      listenSelf((prev, next) {
        // Data yang baru dibuka dari HP saat akun masuk bukan perubahan.
        // Kalau dibandingkan dengan keadaan sebelum masuk, seluruh PB
        // terbaca sebagai baru dan server menolaknya.
        if (_applyingRemote || prev == null || identical(next, restored)) {
          return;
        }
        final ops = diffManage(prev, next);
        if (ops.isNotEmpty) {
          _changes++;
          _pending.addAll(ops);
          _savePending();
        }
        unawaited(pushPending().then((_) => _uploadPhotos()));
      });
      Future.microtask(() {
        if (!ref.mounted) return;
        if (queue.isEmpty) {
          ref.read(syncStatusProvider.notifier).set(SyncStatus.tersimpan);
        }
        unawaited(reloadFromServer());
      });
    }
    _seq = _maxSeq(restored);
    if (client == null) {
      // Dengan server, PB yang masa batalnya habis dihapus di sana.
      Future.microtask(() {
        if (!ref.mounted) return;
        final now = ref.read(nowProvider)();
        // Tidak membaca myPbsProvider: provider itu bergantung pada yang ini.
        final ids = {
          ?state.pb?.id,
          for (final p in ref.read(managedPbsProvider)) p.id,
        };
        for (final id in ids) {
          final at = localState(id)?.pb?.deleteAt;
          if (at != null && !at.isAfter(now)) dropPb(id);
        }
      });
    }
    return restored;
  }

  static int _maxSeq(ManageState s) => maxIdSeq([
    ...s.members.map((m) => m.id),
    ...s.events.map((e) => e.id),
    // Id member yang sudah dihapus masih tercatat di riwayat sesi. Ikut
    // dihitung supaya member baru tidak mewarisi riwayatnya.
    for (final e in s.events) ...[
      ...e.dues.keys,
      for (final m in e.matches) ...m.players,
    ],
    ...s.coManagers.map((c) => c.id),
  ]);

  /// Cache PB yang tidak sedang dibuka: id PB ke data pengurusnya.
  String get _stashKey => accountCacheKey(ref, CacheKeys.manageStash);

  Map<String, Object?> _readStash() => readCached(
    ref.read(localStoreProvider),
    _stashKey,
    (j) => j! as Map<String, Object?>,
    <String, Object?>{},
  );

  /// Mengganti daftar PB yang diurus akun ini. Simpanan PB yang keluar dari
  /// daftar ikut dibuang.
  void _setManaged(List<ManagedPb> pbs) {
    final ids = {for (final p in pbs) p.id};
    final lost = ref.read(managedPbsProvider).any((p) => !ids.contains(p.id));
    ref.read(managedPbsProvider.notifier).replace(pbs);
    if (!lost) return;
    final stash = _readStash()..removeWhere((id, _) => !ids.contains(id));
    writeCached(
      ref.read(localStoreProvider),
      _stashKey,
      stash.isEmpty ? null : stash,
    );
  }

  /// Data PB [pbId] di HP ini, sedang dibuka atau tidak.
  ManageState? localState(String pbId) {
    if (state.pb?.id == pbId) return state;
    final raw = _readStash()[pbId];
    if (raw == null) return null;
    try {
      return manageStateFromJson(raw);
    } on Object catch (error) {
      debugPrint('Cache PB tidak terbaca: $error');
      return null;
    }
  }

  /// Melepas PB yang bukan lagi milik akun ini, misalnya karena sudah
  /// diserahkan. Hanya di HP ini; tidak ada yang dikirim ke server.
  void dropPb(String pbId) {
    final left = [
      for (final p in ref.read(managedPbsProvider))
        if (p.id != pbId) p,
    ];
    if (state.pb?.id == pbId) {
      final next = left.map((p) => localState(p.id)).nonNulls.firstOrNull;
      _replaceWithoutSync(next ?? const ManageState());
    }
    _setManaged(left);
  }

  /// Menandai PB [pbId] sedang dihapus, atau batal dihapus kalau [at] null.
  /// Kolomnya tidak ikut dikirim: server sudah lebih dulu mengubahnya.
  void setClosing(String pbId, DateTime? at) {
    final data = localState(pbId);
    if (data?.pb == null) return;
    final next = data!.copyWith(
      pb: copyPb(data.pb!, deleteAt: at, clearDeleteAt: at == null),
    );
    state.pb?.id == pbId ? _replaceWithoutSync(next) : _stash(next);
  }

  void _stash(ManageState current) {
    final pb = current.pb;
    if (pb == null) return;
    writeCached(ref.read(localStoreProvider), _stashKey, {
      ..._readStash(),
      pb.id: manageStateToJson(current),
    });
  }

  /// Mengganti data tanpa mengirimnya ke server. Wajib untuk pindah PB:
  /// selisih antara dua PB akan terbaca sebagai penghapusan.
  void _replaceWithoutSync(ManageState next) {
    _applyingRemote = true;
    state = next;
    _applyingRemote = false;
  }

  /// Membuka PB lain milik akun ini. Mengembalikan null kalau berhasil, atau
  /// pesan yang menjelaskan cara memperbaiki.
  Future<String?> switchPb(String pbId) async {
    if (state.pb?.id == pbId) return null;
    final client = ref.read(supabaseClientProvider);
    final cached = localState(pbId);
    var next = cached;
    if (client != null) {
      await pushPending();
      await _uploadPhotos();
      final pb = state.pb;
      final unsent =
          pb != null &&
          (isUnsentPhoto(pb.logoPath) || pb.photoPaths.any(isUnsentPhoto));
      if (_pending.isNotEmpty || unsent) {
        return 'Masih ada perubahan yang belum terkirim. Sambungkan internet, '
            'lalu coba lagi.';
      }
      try {
        next = await loadManage(client, pbId).timeout(loadTimeout);
        _loaded = (pbId: pbId);
      } on Object catch (error) {
        debugPrint('Data PB gagal dimuat dari server: $error');
      }
      if (!ref.mounted) return null;
    }
    if (next == null) {
      return 'Data PB gagal dimuat. Periksa koneksi internetmu, lalu coba lagi.';
    }
    _stash(state);
    _seq = max(_seq, _maxSeq(next));
    ref.read(manageLoadErrorProvider.notifier).set(null);
    _replaceWithoutSync(next);
    final kept = keepUnsentPhotos(cached?.pb, next.pb);
    if (kept != null) state = state.copyWith(pb: kept);
    return null;
  }

  /// Id baru. Di server primary key berlaku untuk semua PB, jadi memakai
  /// bagian acak; di mode lokal cukup nomor urut.
  String _id(String prefix) => ref.read(supabaseClientProvider) == null
      ? '$prefix-${++_seq}'
      : '$prefix-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_random.nextInt(1 << 30).toRadixString(36)}';

  /// Mengambil ulang data PB dari server dan menggantikan cache, atau hanya
  /// sesi [events] kalau yang berubah sudah jelas.
  Future<void> reloadFromServer({Set<String>? events}) => _reloads.add(events);

  Future<void> _reload(Set<String>? events) async {
    if (!ref.mounted) return;
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;
    // Yang tertahan dikirim dulu, supaya tidak tertimpa data server.
    await pushPending();
    if (!ref.mounted) return;
    if (_pending.isNotEmpty) {
      // Yang diminta tadi tidak jadi dimuat, jadi berikutnya diperiksa semua.
      _loaded = null;
      return;
    }
    final local = state;
    final changes = _changes;
    // Selagi menunggu, akunnya bisa berganti dan pengurus bisa sudah pindah ke
    // PB lain.
    final mine = _reloads;
    bool stale() =>
        !ref.mounted ||
        !identical(mine, _reloads) ||
        state.pb?.id != local.pb?.id;
    // Yang belum berhasil dimuat seluruhnya tidak bisa ditambal per sesi.
    final whole =
        _loaded == null ||
        _loaded!.pbId != local.pb?.id ||
        ref.read(manageLoadErrorProvider) != null;
    try {
      ManageState? remote;
      if (events != null && !whole) {
        if (local.pb == null) return;
        remote = await refreshManage(
          client,
          local,
          events,
        ).timeout(loadTimeout);
      }
      List<ManagedPb>? pbs;
      if (remote == null) {
        pbs = await loadManagedPbs(client).timeout(loadTimeout);
        // PB yang terakhir dibuka, atau yang pertama kalau aksesnya sudah
        // dicabut.
        final id = pbs.any((p) => p.id == local.pb?.id)
            ? local.pb!.id
            : pbs.firstOrNull?.id;
        if (id != null) {
          remote = await loadManage(
            client,
            id,
            known: id == local.pb?.id ? local.events : const [],
          ).timeout(loadTimeout);
        }
      }
      if (stale()) return;
      // Ada perubahan baru selagi memuat: data yang datang sudah basi.
      if (_changes != changes) return unawaited(reloadFromServer());
      ref.read(manageLoadErrorProvider.notifier).set(null);
      _loaded = (pbId: remote?.pb?.id);
      if (remote == null) {
        // Akun ini tidak mengurus PB mana pun lagi, misalnya PB-nya diserahkan
        // dari HP lain. PB yang belum pernah diterima server dibiarkan, supaya
        // yang sudah diisi tidak hilang.
        for (final p in ref.read(managedPbsProvider)) {
          if (p.synced) dropPb(p.id);
        }
        return;
      }
      if (pbs != null) _setManaged(pbs);
      _replaceWithoutSync(remote);
      // Foto PB yang belum sampai ke server tidak boleh hilang saat data
      // server dimuat: dipasang lagi, lalu dikirim seperti perubahan biasa.
      final merged = keepUnsentPhotos(local.pb, remote.pb);
      if (merged != null) state = state.copyWith(pb: merged);
    } on Object catch (error, stack) {
      // Tetap memakai cache, tetapi pengurus diberi tahu.
      debugPrint('Data PB gagal dimuat dari server: $error\n$stack');
      if (ref.mounted) {
        final text = '$error';
        ref
            .read(manageLoadErrorProvider.notifier)
            .set(text.length > 160 ? '${text.substring(0, 160)}…' : text);
      }
    } finally {
      _applyingRemote = false;
    }
  }

  final _uploading = <String>{};

  /// Foto PB dan member yang masih berupa berkas di HP diunggah ke
  /// `pb-media/<pb_id>/`, lalu path-nya diganti alamat web supaya terlihat
  /// di HP lain.
  Future<void> _uploadPhotos() async {
    if (!ref.mounted) return;
    final client = ref.read(supabaseClientProvider);
    final pb = state.pb;
    if (client == null || pb == null) return;
    const isLocal = isUnsentPhoto;
    final todo = <String>{
      if (isLocal(pb.logoPath)) pb.logoPath!,
      ...pb.photoPaths.where(isLocal),
      for (final m in state.members)
        if (isLocal(m.photoPath)) m.photoPath!,
    }.difference(_uploading);
    for (final local in todo) {
      _uploading.add(local);
      try {
        final file = File(resolvePhotoPath(local, photoDocumentsDir));
        final name = local.split('/').last;
        final path = '${pb.id}/${DateTime.now().millisecondsSinceEpoch}-$name';
        await client.storage.from('pb-media').upload(path, file);
        final url = client.storage.from('pb-media').getPublicUrl(path);
        final cur = state.pb;
        if (!ref.mounted || cur == null) return;
        state = state.copyWith(
          pb: copyPb(
            cur,
            logoPath: cur.logoPath == local ? url : null,
            photoPaths: [for (final p in cur.photoPaths) p == local ? url : p],
          ),
          members: [
            for (final m in state.members)
              m.photoPath == local ? m.copyWith(photoPath: url) : m,
          ],
        );
      } on Object catch (error) {
        // Pengurus diberi tahu lewat "Perubahan belum terkirim" dan bisa
        // mencoba lagi dari sana.
        debugPrint('Foto PB gagal diunggah: $error');
        if (ref.mounted) {
          ref.read(syncStatusProvider.notifier).set(SyncStatus.tertunda);
        }
      } finally {
        _uploading.remove(local);
      }
    }
  }

  /// Mencoba lagi semua yang belum sampai ke server: perubahan tertunda,
  /// foto yang belum terunggah, lalu memuat ulang data dari server.
  Future<void> retrySync() async {
    await pushPending();
    await _uploadPhotos();
    await reloadFromServer();
    final pb = state.pb;
    final unsent =
        pb != null &&
        (isUnsentPhoto(pb.logoPath) || pb.photoPaths.any(isUnsentPhoto));
    if (ref.mounted && _pending.isEmpty && !unsent) {
      ref.read(syncStatusProvider.notifier).set(SyncStatus.tersimpan);
    }
  }

  /// Mengirim perubahan yang tertunda berurutan. Yang gagal karena koneksi
  /// disimpan dan dicoba lagi. Yang ditolak server dilewati supaya tidak
  /// menahan perubahan lain, lalu data di HP disamakan lagi dengan server.
  Future<void> pushPending() {
    if (ref.read(supabaseClientProvider) == null || _pending.isEmpty) {
      return Future.value();
    }
    return _pushing ??= _pushQueue();
  }

  /// Menunggu perubahan terakhir sampai ke server. False kalau masih tertahan
  /// di HP atau ditolak.
  Future<bool> saved() async {
    await pushPending();
    return ref.mounted &&
        _pending.isEmpty &&
        ref.read(syncStatusProvider) != SyncStatus.ditolak;
  }

  /// Mengirim semua yang tertahan sebelum PB-nya berpindah tangan atau dilepas:
  /// sesudahnya akun ini tidak boleh lagi mengubahnya. [RequestFailure] kalau
  /// masih ada yang belum sampai ke server.
  Future<void> flush() async {
    await pushPending();
    await _uploadPhotos().timeout(syncTimeout, onTimeout: () {});
    // Alamat foto yang baru terunggah juga harus sampai.
    await pushPending();
    if (ref.mounted && _pending.isEmpty) return;
    throw const RequestFailure(
      'Masih ada perubahan PB yang belum terkirim. Sambungkan internet, '
      'lalu coba lagi.',
    );
  }

  Future<void> _pushQueue() async {
    final client = ref.read(supabaseClientProvider)!;
    final status = ref.read(syncStatusProvider.notifier);
    var rejected = false;
    // Sisa perubahan dari kiriman gabungan yang ditolak.
    var alone = 0;
    // Setelah berganti akun, _pending adalah antrean akun yang lain.
    final queue = _pending;
    final save = _savePending;
    _retry?.cancel();
    status.set(SyncStatus.mengirim);
    try {
      while (queue.isNotEmpty) {
        final batch = alone > 0 ? [queue.first] : nextBatch(queue);
        try {
          await pushOps(client, batch).timeout(syncTimeout);
        } on Object catch (error) {
          debugPrint('Perubahan PB gagal dikirim: $error');
          if (!ref.mounted) return;
          if (!identical(queue, _pending)) return _pushOther();
          final session = client.auth.currentSession;
          if (!isRejected(
            error,
            signedIn: session != null && !session.isExpired,
          )) {
            status.set(SyncStatus.tertunda);
            _retry = Timer(syncRetryDelay, () {
              if (ref.mounted) unawaited(pushPending());
            });
            return;
          }
          if (batch.length > 1) {
            // Satu baris yang ditolak membatalkan gabungannya. Diulang satu per
            // satu, supaya yang lain tetap masuk.
            alone = batch.length;
            continue;
          }
          rejected = true;
        }
        if (alone > 0) alone--;
        batch.forEach(queue.remove);
        save();
        if (!ref.mounted) return;
        if (!identical(queue, _pending)) return _pushOther();
      }
      status.set(rejected ? SyncStatus.ditolak : SyncStatus.tersimpan);
      if (rejected) Future.microtask(reloadFromServer);
    } finally {
      // Dilepas di sini, bukan sesudah Future-nya selesai: perubahan yang
      // datang di sela itu akan menempel ke kiriman yang sudah usai dan tidak
      // pernah berangkat.
      _pushing = null;
    }
  }

  /// Akun berganti selagi mengirim: lanjut ke antrean akun yang sekarang.
  void _pushOther() => Timer.run(() {
    if (ref.mounted) unawaited(pushPending());
  });

  /// Mendaftarkan PB baru dan menyiapkan sesi untuk tiap jadwal rutinnya.
  void registerPb(Pb pb) {
    final now = ref.read(nowProvider)();
    final remote = ref.read(supabaseClientProvider) != null;
    if (remote) pb = copyPb(pb, id: _id('pb'));
    final previous = state.pb;
    if (previous != null) {
      // PB tambahan: yang lama disimpan dulu, lalu mulai dari data kosong
      // supaya tidak ada yang terbaca sebagai penghapusan.
      if (!remote) pb = copyPb(pb, id: '${pb.id}-${_id('pb')}');
      // PB yang didaftarkan sebelum ada pemilih belum tercatat di daftar.
      // Tidak membaca myPbsProvider: provider itu bergantung pada yang ini.
      if (!ref.read(managedPbsProvider).any((p) => p.id == previous.id)) {
        ref
            .read(managedPbsProvider.notifier)
            .add(ManagedPb(id: previous.id, name: previous.name, owner: true));
      }
      _stash(state);
      _replaceWithoutSync(const ManageState());
    }
    ref
        .read(managedPbsProvider.notifier)
        .add(ManagedPb(id: pb.id, name: pb.name, owner: true));
    state = ManageState(
      pb: pb,
      events: [
        for (final s in pb.sessions)
          _eventFor(pb, s, _nextDate(now, s), 'Latihan rutin'),
      ],
    );
  }

  void updatePb(Pb pb) => state = state.copyWith(pb: _withCount(pb));

  /// Jumlah member di profil PB mengikuti daftar member yang sebenarnya.
  Pb _withCount(Pb pb, [int? count]) =>
      copyPb(pb, memberCount: count ?? state.members.length);

  void _setMembers(List<Member> members) {
    final pb = state.pb;
    state = state.copyWith(
      members: members,
      pb: pb == null ? null : _withCount(pb, members.length),
    );
  }

  Member addMember({
    required String name,
    required MemberType type,
    Level? level,
    String? whatsapp,
    String? photoPath,
  }) {
    final member = Member(
      id: _id('m'),
      name: name.trim(),
      type: type,
      level: level,
      whatsapp: whatsapp,
      photoPath: photoPath,
    );
    _setMembers([...state.members, member]);
    return member;
  }

  /// Menerima permintaan gabung: menautkan akun ke catatan member yang
  /// sudah ada ([existingId]), atau menambah member baru dari data
  /// permintaan. [newId] dipakai sebagai id member baru (mode Supabase
  /// memakai id dari server). Mengembalikan id member.
  String acceptJoin({
    required String account,
    required String name,
    required String? whatsapp,
    required Level? level,
    required MemberType type,
    String? existingId,
    String? newId,
  }) {
    if (existingId != null) {
      _setMembers([
        for (final m in state.members)
          m.id == existingId
              ? Member(
                  id: m.id,
                  name: m.name,
                  type: m.type,
                  level: m.level ?? level,
                  whatsapp: m.whatsapp ?? whatsapp,
                  photoPath: m.photoPath,
                  account: account,
                )
              : m,
      ]);
      return existingId;
    }
    final member = Member(
      id: newId ?? _id('m'),
      name: name.trim(),
      type: type,
      level: level,
      whatsapp: whatsapp,
      account: account,
    );
    _setMembers([...state.members, member]);
    return member.id;
  }

  void updateMember(Member member) => _setMembers([
    for (final m in state.members) m.id == member.id ? member : m,
  ]);

  /// Menghapus member beserta kehadiran, konfirmasi, pemakaian, dan tagihannya.
  /// Iuran yang sudah dibayar atau sedang dikembalikan tetap disimpan supaya
  /// catatan uang tidak berubah. Daftar match lama dibiarkan agar pembagian
  /// shuttlecock pemain lain tetap sama. Undangan jadi pengurusnya ikut batal.
  void removeMember(String memberId) {
    final account = state.memberById(memberId)?.account;
    state = state.copyWith(
      coManagers: [
        for (final c in state.coManagers)
          if (c.active || account == null || c.account != account) c,
      ],
      events: [
        for (final e in state.events)
          e
              .copyWith(
                attendees: {...e.attendees}..remove(memberId),
                dues: {...e.dues}
                  ..removeWhere(
                    (id, d) =>
                        id == memberId &&
                        !d.paid &&
                        d.received == 0 &&
                        d.refund == null,
                  ),
                usage: {...e.usage}..remove(memberId),
                rsvps: {...e.rsvps}..remove(memberId),
                waitlist: [...e.waitlist]..remove(memberId),
                promoted: {...e.promoted}..remove(memberId),
                enrolled: {...e.enrolled}..remove(memberId),
              )
              .fillFromWaitlist(state.duesSystem, state.pb?.feePerSession ?? 0),
      ],
    );
    _setMembers(state.members.where((m) => m.id != memberId).toList());
  }

  SessionEvent addEvent({
    required String title,
    required DateTime start,
    required int durationMinutes,
    required String venue,
    int? courts,
    int? quota,
    int? Function()? coachFee,
  }) => addEvents(
    title: title,
    starts: [start],
    durationMinutes: durationMinutes,
    venue: venue,
    courts: courts,
    quota: quota,
    coachFee: coachFee,
  ).first;

  /// Satu sesi per tanggal di [starts]. Lebih dari satu berarti berulang dan
  /// id-nya membawa penanda seri yang sama (lihat [seriesOf]). Lapangan dan
  /// biaya pelatih yang tidak disebut memakai bawaan PB.
  List<SessionEvent> addEvents({
    required String title,
    required List<DateTime> starts,
    required int durationMinutes,
    required String venue,
    int? courts,
    int? quota,
    int? Function()? coachFee,
  }) {
    final series = starts.length > 1 ? _id('k').split('-').last : null;
    final now = ref.read(nowProvider)();
    final events = [
      for (final start in starts)
        SessionEvent(
          id: series == null ? _id('s') : 's-r$series-${_id('x')}',
          title: title.trim(),
          start: start,
          durationMinutes: durationMinutes,
          venue: venue.trim(),
          courts: courts ?? state.pb?.courts ?? defaultCourts,
          quota: quota,
          coachFee: coachFee == null ? state.pb?.coachFee : coachFee(),
          createdAt: now,
        ),
    ];
    state = state.copyWith(events: [...state.events, ...events]);
    return events;
  }

  /// Sesi berikutnya di seri yang sama yang belum punya catatan kehadiran
  /// atau iuran, jadi aman dihapus sekaligus.
  List<SessionEvent> laterInSeries(SessionEvent event) {
    final series = seriesOf(event.id);
    if (series == null) return const [];
    return [
      for (final e in state.events)
        if (seriesOf(e.id) == series &&
            e.start.isAfter(event.start) &&
            !e.attendanceSaved &&
            e.dues.isEmpty)
          e,
    ];
  }

  /// Sesi berikutnya di seri yang sama yang masih boleh ikut diubah: yang
  /// kehadirannya belum dicatat.
  List<SessionEvent> editableLater(SessionEvent event) {
    final series = seriesOf(event.id);
    if (series == null) return const [];
    return [
      for (final e in state.events)
        if (seriesOf(e.id) == series &&
            e.start.isAfter(event.start) &&
            !e.attendanceSaved)
          e,
    ];
  }

  /// Mengubah sesi tanpa menghapus jawaban ikut dan iurannya. Setelah
  /// kehadiran dicatat, tanggal dan jamnya tidak berubah lagi.
  ///
  /// [withLater] menerapkan bagian yang diubah saja ke sesi berikutnya di seri
  /// yang sama; tanggalnya bergeser sebanyak hari yang sama.
  void editEvent(
    String eventId, {
    required String title,
    required DateTime start,
    required int durationMinutes,
    required String venue,
    required int? quota,
    int? courts,
    int? Function()? coachFee,
    bool withLater = false,
  }) {
    final old = state.eventById(eventId);
    if (old == null) return;
    final name = title.trim();
    final place = venue.trim();
    final moved = !old.attendanceSaved && start != old.start;
    final resized =
        !old.attendanceSaved && durationMinutes != old.durationMinutes;
    // Dihitung per tanggal, bukan per jam, supaya tidak meleset saat ada
    // pergantian jam musim panas.
    final days = DateTime.utc(start.year, start.month, start.day)
        .difference(
          DateTime.utc(old.start.year, old.start.month, old.start.day),
        )
        .inDays;
    final fee = state.pb?.feePerSession ?? 0;
    final coach = coachFee == null ? old.coachFee : coachFee();
    final now = ref.read(nowProvider)();
    // Server menandainya sendiri dengan syarat yang sama.
    final news = moved || resized || place != old.venue;

    SessionEvent apply(SessionEvent e) {
      final priced = coach == old.coachFee
          ? e
          : e.withCoach(coach, state.duesSystem, fee);
      final next = priced.copyWith(
        changedAt: news && e.start.isAfter(now) ? now : null,
        title: name == old.title ? null : name,
        venue: place == old.venue ? null : place,
        courts: courts == old.courts ? null : courts,
        durationMinutes: resized ? durationMinutes : null,
        start: moved
            ? DateTime(
                e.start.year,
                e.start.month,
                e.start.day + days,
                start.hour,
                start.minute,
              )
            : null,
      );
      return quota == old.quota
          ? next
          : next.withQuota(quota, state.duesSystem, fee);
    }

    final ids = {
      eventId,
      if (withLater) ...editableLater(old).map((e) => e.id),
    };
    state = state.copyWith(
      events: [for (final e in state.events) ids.contains(e.id) ? apply(e) : e],
    );
  }

  /// Mengganti kuota pemain sesi. Kalau bertambah, antrean terdepan masuk.
  void setQuota(String eventId, int? quota) {
    final event = state.eventById(eventId);
    if (event == null) return;
    _replaceEvent(
      event.withQuota(quota, state.duesSystem, state.pb?.feePerSession ?? 0),
    );
  }

  void removeEvent(String eventId) => removeEvents({eventId});

  void removeEvents(Set<String> ids) => state = state.copyWith(
    events: state.events.where((e) => !ids.contains(e.id)).toList(),
  );

  /// Tagihan yang dibuat pengurus sekarang. Batas bayarnya dihitung sejak ini
  /// kalau sesinya sudah lewat.
  Due _newDue(int amount) =>
      Due(amount: amount, billedAt: ref.read(nowProvider)());

  /// Iuran satu orang di [event], dengan pelatihnya.
  int _feeFor(SessionEvent event) => event.feeFor(state.pb?.feePerSession ?? 0);

  void _replaceEvent(SessionEvent event) => state = state.copyWith(
    events: [for (final e in state.events) e.id == event.id ? event : e],
  );

  /// Menyimpan kehadiran. Yang hadir mendapat iuran sebesar biaya per sesi
  /// (bisa diubah per orang); yang batal hadir iurannya dihapus kecuali
  /// sudah lunas atau sudah mengirim bukti transfer.
  void saveAttendance(String eventId, Set<String> attendees) {
    final event = state.eventById(eventId);
    final pb = state.pb;
    if (event == null || pb == null) return;
    final fee = event.feeFor(pb.feePerSession);
    final perOrang = state.duesSystem.timing == DuesTiming.perOrang;
    // Iuran per orang ditagih lewat "Catat pemakaian", jadi tagihan yang ada
    // tidak disentuh saat kehadiran disimpan.
    final dues = perOrang ? {...event.dues} : <String, Due>{};
    if (!perOrang) {
      final sys = state.duesSystem;
      final autoBill = sys.timing == DuesTiming.sebelum || sys.autoBill;
      for (final id in attendees) {
        final old = event.dues[id];
        if (old == null || old.refund?.status == RefundStatus.selesai) {
          if (autoBill) dues[id] = _newDue(fee);
        } else {
          dues[id] = SessionEvent.rejoin(old, fee);
        }
      }
      for (final entry in event.dues.entries) {
        if (entry.value.paid ||
            entry.value.received > 0 ||
            entry.value.proof != null ||
            entry.value.refund != null) {
          dues.putIfAbsent(entry.key, () => entry.value);
        }
      }
    }
    _replaceEvent(
      event.copyWith(attendees: attendees, dues: dues, attendanceSaved: true),
    );
  }

  /// Menagih semua yang hadir dan belum punya tagihan, untuk PB yang mematikan
  /// tagihan otomatis.
  void billAttendees(String eventId) {
    final event = state.eventById(eventId);
    final pb = state.pb;
    if (event == null || pb == null) return;
    _replaceEvent(
      event.copyWith(
        dues: {
          ...event.dues,
          for (final id in event.unbilledAttendees)
            if (state.memberById(id) != null)
              id: _newDue(event.feeFor(pb.feePerSession)),
        },
      ),
    );
  }

  /// Mengganti aturan iuran PB (K22).
  void setDuesSystem(DuesSystem system) =>
      state = state.copyWith(duesSystem: system);

  /// Mencatat bahwa iuran [memberId] di sesi ini baru saja diingatkan. Pesan
  /// ke member yang punya akun sampai lewat lonceng di app-nya; untuk yang
  /// tanpa akun, dicatat setelah WhatsApp dibuka.
  void remind(String eventId, String memberId) {
    final due = state.eventById(eventId)?.dues[memberId];
    if (due == null) return;
    setDue(
      eventId,
      memberId,
      due.copyWith(remindedAt: ref.read(nowProvider)()),
    );
  }

  /// Mengingatkan semua yang belum bayar di sesi ini. Yang punya akun langsung
  /// dikirimi; yang baru diingatkan kurang dari sehari dilewati; yang tanpa
  /// akun dikembalikan supaya pengurus bisa menghubungi lewat WhatsApp.
  ReminderOutcome remindAll(String eventId) {
    final event = state.eventById(eventId);
    final now = ref.read(nowProvider)();
    final sent = <Member>[], recent = <Member>[], noAccount = <Member>[];
    if (event != null) {
      for (final entry in event.dues.entries) {
        final member = state.memberById(entry.key);
        if (member == null || !entry.value.remindable) continue;
        if (entry.value.remindedRecently(now)) {
          recent.add(member);
        } else if (member.account == null) {
          noAccount.add(member);
        } else {
          sent.add(member);
        }
      }
      // Sekali ubah, supaya jadi satu kiriman.
      _replaceEvent(
        event.copyWith(
          dues: {
            ...event.dues,
            for (final m in sent)
              m.id: event.dues[m.id]!.copyWith(remindedAt: now),
          },
        ),
      );
    }
    return ReminderOutcome(sent: sent, recent: recent, noAccount: noAccount);
  }

  /// Mengatur pengingat otomatis [memberIds] sekaligus, mulai [at] dan diulang
  /// tiap [everyDays] hari (null berarti sekali). [at] null mematikannya. Yang
  /// iurannya sudah beres dilewati.
  void setReminder(
    String eventId,
    Iterable<String> memberIds, {
    required DateTime? at,
    int? everyDays,
  }) {
    final event = state.eventById(eventId);
    if (event == null) return;
    _replaceEvent(
      event.copyWith(
        dues: {
          ...event.dues,
          for (final id in memberIds)
            if (event.dues[id] case final due?)
              id: due.withReminder(at, everyDays),
        },
      ),
    );
  }

  /// Mengubah nominal iuran satu member. Kolom lain dibaca dari data terbaru,
  /// bukan dari layar yang mungkin sudah lama terbuka.
  void setAmount(String eventId, String memberId, int amount) {
    final event = state.eventById(eventId);
    if (event == null) return;
    final due = event.dues[memberId] ?? _newDue(_feeFor(event));
    setDue(eventId, memberId, due.withAmount(amount, ref.read(nowProvider)()));
  }

  /// Menandai lunas atau membatalkannya, lengkap dengan waktunya.
  void setPaid(String eventId, String memberId, bool paid) {
    final due = state.eventById(eventId)?.dues[memberId];
    if (due == null) return;
    setDue(
      eventId,
      memberId,
      due.copyWith(
        paid: paid,
        paidAt: paid ? ref.read(nowProvider)() : null,
        clearPaidAt: !paid,
      ),
    );
  }

  /// Lunas dibayar tunai. Bukti lama (misalnya yang pernah ditolak) dibuang
  /// supaya tidak terbaca sebagai transfer.
  void markCash(String eventId, String memberId) =>
      _markPaid(eventId, memberId, null);

  /// Lunas lewat transfer dengan bukti yang dilampirkan pengurus.
  void markTransfer(String eventId, String memberId, String proofPath) =>
      _markPaid(eventId, memberId, proofPath);

  void _markPaid(String eventId, String memberId, String? proofPath) {
    final event = state.eventById(eventId);
    if (event == null) return;
    final due = event.dues[memberId] ?? _newDue(_feeFor(event));
    final now = ref.read(nowProvider)();
    setDue(
      eventId,
      memberId,
      due.copyWith(
        paid: true,
        transferred: false,
        paidAt: now,
        clearProof: proofPath == null,
        proof: proofPath == null
            ? null
            : PaymentProof(
                path: proofPath,
                sentAt: now,
                status: ProofStatus.disetujui,
              ),
      ),
    );
  }

  /// Pemakaian satu pemain (mode per orang).
  void setUsage(String eventId, String memberId, Usage usage) {
    final event = state.eventById(eventId);
    if (event == null) return;
    _replaceEvent(event.copyWith(usage: {...event.usage, memberId: usage}));
  }

  /// Daftar match (mode per match); pemakaian per pemain dihitung ulang.
  void setMatches(String eventId, List<MatchRecord> matches) {
    final event = state.eventById(eventId);
    if (event == null) return;
    _replaceEvent(
      event.copyWith(
        matches: matches,
        usage: SessionEvent.usageFromMatches(matches),
      ),
    );
  }

  /// Mengirim tagihan per orang dari pemakaian yang sudah dicatat (K23c).
  /// Yang sudah lunas tidak diubah. Tagihan belum lunas tanpa pemakaian
  /// dihapus, kecuali sudah ada bukti transfernya.
  void sendBills(String eventId) {
    final event = state.eventById(eventId);
    if (event == null) return;
    final sys = state.duesSystem;
    final dues = {...event.dues};
    final billed = <String>{};
    for (final u in event.chargeableUsage) {
      final amount = event.feeFor(sys.billFor(u.value));
      // Match lama bisa masih memuat member yang sudah dihapus.
      if (amount == 0 || state.memberById(u.key) == null) continue;
      var old = dues[u.key];
      if (old?.refund?.status == RefundStatus.selesai) old = null;
      if (old != null && (old.paid || old.refund != null)) continue;
      billed.add(u.key);
      dues[u.key] = (old ?? _newDue(amount))
          .copyWith(clearCancelledAt: true)
          .withAmount(amount, ref.read(nowProvider)());
    }
    dues.removeWhere(
      (id, d) =>
          !billed.contains(id) &&
          !d.paid &&
          d.received == 0 &&
          d.proof == null &&
          d.refund == null,
    );
    _replaceEvent(event.copyWith(dues: dues, billsSent: true));
  }

  /// Mencatat pengeluaran sesi, atau mengubah yang ber-[id] itu.
  void saveExpense(
    String eventId, {
    String? id,
    required ExpenseKind kind,
    required int amount,
    String? note,
  }) {
    final event = state.eventById(eventId);
    if (event == null) return;
    final text = note?.trim() ?? '';
    Expense entry(String id, DateTime at) => Expense(
      id: id,
      kind: kind,
      amount: amount,
      note: text.isEmpty ? null : text,
      at: at,
    );
    _replaceEvent(
      event.copyWith(
        expenses: [
          for (final x in event.expenses) x.id == id ? entry(x.id, x.at) : x,
          if (id == null) entry(_id('x'), ref.read(nowProvider)()),
        ],
      ),
    );
  }

  void removeExpense(String eventId, String id) {
    final event = state.eventById(eventId);
    if (event == null) return;
    _replaceEvent(
      event.copyWith(
        expenses: [
          for (final x in event.expenses)
            if (x.id != id) x,
        ],
      ),
    );
  }

  /// Mengembalikan pengeluaran yang baru dihapus (tombol "Batalkan" di
  /// snackbar) ke urutannya semula.
  void restoreExpense(String eventId, Expense expense) {
    final event = state.eventById(eventId);
    if (event == null) return;
    int order(Expense a, Expense b) {
      final byTime = a.at.compareTo(b.at);
      return byTime == 0 ? a.id.compareTo(b.id) : byTime;
    }

    _replaceEvent(
      event.copyWith(expenses: [...event.expenses, expense]..sort(order)),
    );
  }

  /// Keputusan pengurus atas pengajuan pengembalian.
  void decideRefund(String eventId, String memberId, {required bool approve}) {
    final event = state.eventById(eventId);
    if (event == null) return;
    _replaceEvent(event.decideRefund(memberId, approve: approve));
  }

  /// Uang sudah ditransfer balik ke member.
  void markRefunded(String eventId, String memberId) {
    final event = state.eventById(eventId);
    if (event == null) return;
    _replaceEvent(event.markRefunded(memberId, ref.read(nowProvider)()));
  }

  /// Mengembalikan status pengembalian (tombol "Batalkan" di snackbar).
  void setRefundStatus(String eventId, String memberId, RefundStatus status) {
    final event = state.eventById(eventId);
    if (event == null) return;
    _replaceEvent(event.setRefundStatus(memberId, status));
  }

  /// Member mengajukan pengembalian (dari pratinjau sebagai member).
  void requestRefund(String eventId, String memberId, String reason) {
    final event = state.eventById(eventId);
    if (event == null) return;
    _replaceEvent(event.requestRefund(memberId, reason));
  }

  void setDue(String eventId, String memberId, Due due) {
    final event = state.eventById(eventId);
    if (event == null) return;
    // Server juga mencatat pengingat yang dikirimnya sendiri. Waktu yang lebih
    // lama tidak boleh dikirim balik, misalnya lewat tombol "Batalkan".
    final last = event.dues[memberId]?.remindedAt;
    if (last != null && (due.remindedAt?.isBefore(last) ?? true)) {
      due = due.copyWith(remindedAt: last);
    }
    final settled = event.settleCancelled(due, state.duesSystem);
    _replaceEvent(event.copyWith(dues: {...event.dues, memberId: settled}));
  }

  /// Menghapus catatan iuran satu member di satu sesi (dipakai untuk
  /// membatalkan "bayar di muka").
  void removeDue(String eventId, String memberId) {
    final event = state.eventById(eventId);
    if (event == null) return;
    _replaceEvent(event.copyWith(dues: {...event.dues}..remove(memberId)));
  }

  /// Mengikutkan [add] dan membatalkan [remove] sebelum harinya, untuk member
  /// yang belum atau tidak bisa menjawab sendiri. Hasilnya berapa yang ikut
  /// dan berapa yang masuk daftar tunggu dari [add].
  ({int joined, int waiting}) setGoing(
    String eventId, {
    Iterable<String> add = const [],
    Iterable<String> remove = const [],
  }) {
    final event = state.eventById(eventId);
    final pb = state.pb;
    if (event == null || pb == null) return (joined: 0, waiting: 0);
    final next = event.enroll(
      add: add,
      remove: remove,
      now: ref.read(nowProvider)(),
      sys: state.duesSystem,
      fee: pb.feePerSession,
    );
    _replaceEvent(next);
    int count(Rsvp rsvp) => add.where((id) => next.rsvps[id] == rsvp).length;
    return (joined: count(Rsvp.ikut), waiting: count(Rsvp.tunggu));
  }

  /// Konfirmasi member ikut atau tidak. Ikut membuat tagihan kalau iuran
  /// dibayar sebelum main; batal mengikuti aturan pembatalan. Null menghapus
  /// jawabannya.
  void setRsvp(String eventId, String memberId, Rsvp? rsvp) {
    final event = state.eventById(eventId);
    final pb = state.pb;
    if (event == null || pb == null) return;
    final fee = pb.feePerSession;
    final next = switch (rsvp) {
      Rsvp.ikut ||
      Rsvp.tunggu => event.confirm(memberId, state.duesSystem, fee),
      Rsvp.tidak => event.cancel(
        memberId,
        ref.read(nowProvider)(),
        state.duesSystem,
        fee,
      ),
      null => event.clearRsvp(memberId, state.duesSystem, fee),
    };
    _replaceEvent(next);
  }

  /// Member ikut sambil mengirim bukti bayarnya, untuk PB yang meminta bayar
  /// dulu.
  JoinPaid joinPaid(String eventId, String memberId, String path) {
    final event = state.eventById(eventId);
    final pb = state.pb;
    if (event == null || pb == null) return JoinPaid.failed;
    if (event.isFull) return JoinPaid.full;
    final proof = PaymentProof(path: path, sentAt: ref.read(nowProvider)());
    _replaceEvent(
      event.joinPaid(memberId, proof, state.duesSystem, pb.feePerSession),
    );
    return JoinPaid.joined;
  }

  /// Member mengirim bukti transfer. Kalau iurannya belum tercatat (bayar
  /// sebelum kehadiran dicatat), iuran dibuat sebesar biaya per sesi.
  void submitProof(String eventId, String memberId, String path) {
    final event = state.eventById(eventId);
    final pb = state.pb;
    if (event == null || pb == null) return;
    final due = event.dues[memberId] ?? _newDue(event.feeFor(pb.feePerSession));
    if (due.paid) return;
    setDue(
      eventId,
      memberId,
      due.copyWith(
        proof: PaymentProof(path: path, sentAt: ref.read(nowProvider)()),
      ),
    );
  }

  /// Pengurus menyetujui bukti transfer: iuran jadi lunas.
  void approveProof(String eventId, String memberId) {
    final due = state.eventById(eventId)?.dues[memberId];
    final proof = due?.proof;
    if (due == null || proof == null) return;
    setDue(
      eventId,
      memberId,
      due.copyWith(
        paid: true,
        paidAt: ref.read(nowProvider)(),
        proof: proof.copyWith(status: ProofStatus.disetujui),
      ),
    );
  }

  /// Pengurus menolak bukti transfer dengan alasan; member bisa kirim ulang.
  void rejectProof(String eventId, String memberId, String reason) {
    final due = state.eventById(eventId)?.dues[memberId];
    final proof = due?.proof;
    if (due == null || proof == null) return;
    setDue(
      eventId,
      memberId,
      due.copyWith(
        proof: proof.copyWith(
          status: ProofStatus.ditolak,
          reason: reason.trim(),
        ),
      ),
    );
  }

  /// Bukti dicek dan uangnya kurang: yang masuk baru [money] rupiah. Uangnya
  /// dibagi ke semua sesi dalam transfer itu ([ManageState.sameTransfer]) dan
  /// member cukup menambah satu bukti untuk sisanya.
  void markShort(String eventId, String memberId, int money) {
    final transfer = state.sameTransfer(eventId, memberId);
    final parts = splitReceived([
      for (final (_, d) in transfer) d.remaining,
    ], money);
    final now = ref.read(nowProvider)();
    for (final (i, (e, due)) in transfer.indexed) {
      setDue(e.id, memberId, due.withPartial(parts[i], now));
    }
  }

  /// Mode lokal: memperpanjang PB Plus [months] bulan dari yang lebih akhir
  /// antara [now] dan tanggal berakhir sekarang (pembayaran demo). Di mode
  /// Supabase paket hanya diubah server lewat pembayaran.
  void extendPlusLocal(int months, DateTime now) {
    final pb = state.pb;
    if (pb == null) return;
    final from = pb.plusUntil != null && pb.plusUntil!.isAfter(now)
        ? pb.plusUntil!
        : now;
    final until = DateTime(
      from.year,
      from.month + months,
      from.day,
      from.hour,
      from.minute,
    );
    state = state.copyWith(pb: copyPb(pb, plusUntil: until));
  }

  /// Mencatat undangan pengurus yang sudah dikirim ke [member], dengan [id] dari
  /// server. Yang pernah menolak tidak lagi tercatat, seperti di server.
  void recordInvite(Member member, {String? id}) => _replaceWithoutSync(
    state.copyWith(
      coManagers: [
        for (final c in state.coManagers)
          if (c.active ||
              (c.pending &&
                  c.account != member.account &&
                  (c.account != null || c.whatsapp != member.whatsapp)))
            c,
        CoManager(
          id: id ?? _id('p'),
          name: member.name,
          whatsapp: member.whatsapp ?? '',
          account: member.account,
          invitedAt: ref.read(nowProvider)(),
        ),
      ],
    ),
  );

  void removeCoManager(String id) => state = state.copyWith(
    coManagers: state.coManagers.where((c) => c.id != id).toList(),
  );

  /// Menambahkan hasil impor sebagai member. Nama yang sudah ada dilewati.
  /// Mengembalikan jumlah member baru.
  int importRows(List<ImportRow> rows) {
    final existing = state.members.map((m) => m.name.toLowerCase()).toSet();
    final added = <Member>[];
    for (final row in rows) {
      final name = row.name.trim();
      if (name.isEmpty || !existing.add(name.toLowerCase())) continue;
      added.add(Member(id: _id('m'), name: name, type: row.type));
    }
    if (added.isNotEmpty) _setMembers([...state.members, ...added]);
    return added.length;
  }

  /// Menyimpan catatan iuran yang sudah diperiksa pengurus. Nama baru
  /// ditambahkan sebagai member. Iuran yang sudah lunas, sedang dicek, atau
  /// batal tidak disentuh. [method] dipakai kalau catatannya tidak menyebut
  /// cara bayar.
  ({int dues, int members}) recordDuesNote(
    String eventId,
    List<DuesNoteEntry> entries,
    PayMethod method,
  ) {
    final event = state.eventById(eventId);
    if (event == null) return (dues: 0, members: 0);
    final now = ref.read(nowProvider)();
    final added = <Member>[];
    final dues = {...event.dues};
    var count = 0;
    for (final e in entries) {
      if (!e.changes(event)) continue;
      var id = e.memberId;
      if (id == null) {
        id = _id('m');
        added.add(Member(id: id, name: e.name, type: e.type));
      } else if (state.memberById(id) == null) {
        // Membernya dihapus selagi hasilnya diperiksa.
        continue;
      }
      final due = (dues[id] ?? _newDue(e.amount)).withAmount(e.amount, now);
      dues[id] = e.paid && !due.paid && e.amount > 0
          ? due.copyWith(
              paid: true,
              paidAt: now,
              transferred: (e.method ?? method) == PayMethod.transfer,
              // Bukti lama yang pernah ditolak bukan bukti pembayaran ini.
              clearProof: true,
            )
          : due;
      count++;
    }
    if (count == 0) return (dues: 0, members: 0);
    if (added.isNotEmpty) _setMembers([...state.members, ...added]);
    _replaceEvent(event.copyWith(dues: dues));
    return (dues: count, members: added.length);
  }

  void clear() => state = const ManageState();

  SessionEvent _eventFor(Pb pb, PbSession s, DateTime date, String title) =>
      SessionEvent(
        id: _id('s'),
        title: title,
        start: DateTime(
          date.year,
          date.month,
          date.day,
          s.startHour,
          s.startMinute,
        ),
        durationMinutes:
            (s.endHour * 60 + s.endMinute) - (s.startHour * 60 + s.startMinute),
        venue: s.venue,
        courts: pb.courts ?? defaultCourts,
        quota: switch (pb.courts) {
          final courts? => idealPlayers(courts),
          null => null,
        },
        coachFee: pb.coachFee,
        createdAt: ref.read(nowProvider)(),
      );

  /// Tanggal terdekat (hari ini atau sesudahnya) untuk jadwal mingguan itu.
  static DateTime _nextDate(DateTime now, PbSession s) {
    var date = DateTime(now.year, now.month, now.day);
    while (date.weekday != s.weekday) {
      date = date.add(const Duration(days: 1));
    }
    final end = DateTime(
      date.year,
      date.month,
      date.day,
      s.endHour,
      s.endMinute,
    );
    return end.isAfter(now) ? date : date.add(const Duration(days: 7));
  }
}

final manageProvider = NotifierProvider<ManageNotifier, ManageState>(
  ManageNotifier.new,
);

/// Salinan [Pb] dengan sebagian nilai diganti.
Pb copyPb(
  Pb pb, {
  String? id,
  String? name,
  String? venue,
  String? district,
  String? area,
  int? memberCount,
  int? quota,
  Level? minLevel,
  Level? maxLevel,
  Set<MemberType>? memberTypes,
  int? feePerSession,
  int? monthlyFee,
  List<PbSession>? sessions,
  String? about,
  List<String>? rules,
  PbManager? manager,
  bool? openForNewMembers,
  int? foundedYear,
  bool clearFoundedYear = false,
  bool? levelTest,
  String? logoPath,
  bool clearLogo = false,
  List<String>? photoPaths,
  String? paymentInfo,
  bool clearPaymentInfo = false,
  int? courts,
  Set<FeeItem>? feeCovers,
  int? coachFee,
  bool clearCoachFee = false,
  double? latitude,
  double? longitude,
  bool clearLocation = false,
  DateTime? plusUntil,
  DateTime? suspendedAt,
  DateTime? deleteAt,
  bool clearDeleteAt = false,
}) => Pb(
  id: id ?? pb.id,
  name: name ?? pb.name,
  venue: venue ?? pb.venue,
  district: district ?? pb.district,
  area: area ?? pb.area,
  memberCount: memberCount ?? pb.memberCount,
  quota: quota ?? pb.quota,
  minLevel: minLevel ?? pb.minLevel,
  maxLevel: maxLevel ?? pb.maxLevel,
  memberTypes: memberTypes ?? pb.memberTypes,
  feePerSession: feePerSession ?? pb.feePerSession,
  monthlyFee: monthlyFee ?? pb.monthlyFee,
  sessions: sessions ?? pb.sessions,
  about: about ?? pb.about,
  rules: rules ?? pb.rules,
  manager: manager ?? pb.manager,
  openForNewMembers: openForNewMembers ?? pb.openForNewMembers,
  artSeed: pb.artSeed,
  latitude: clearLocation ? null : (latitude ?? pb.latitude),
  longitude: clearLocation ? null : (longitude ?? pb.longitude),
  foundedYear: clearFoundedYear ? null : (foundedYear ?? pb.foundedYear),
  levelTest: levelTest ?? pb.levelTest,
  logoPath: clearLogo ? null : (logoPath ?? pb.logoPath),
  photoPaths: photoPaths ?? pb.photoPaths,
  paymentInfo: clearPaymentInfo ? null : (paymentInfo ?? pb.paymentInfo),
  courts: courts ?? pb.courts,
  feeCovers: feeCovers ?? pb.feeCovers,
  coachFee: clearCoachFee ? null : (coachFee ?? pb.coachFee),
  plusUntil: plusUntil ?? pb.plusUntil,
  suspendedAt: suspendedAt ?? pb.suspendedAt,
  deleteAt: clearDeleteAt ? null : (deleteAt ?? pb.deleteAt),
);
