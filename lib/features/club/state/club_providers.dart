import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/local_store.dart';
import '../../../core/data/reload_queue.dart';
import '../../../core/data/supabase_config.dart';
import '../data/supabase_membership.dart';
import '../../manage/data/manage_models.dart';
import '../../manage/data/manage_sync.dart' show loadTimeout;
import '../../manage/state/manage_providers.dart';
import '../../pb/state/providers.dart';
import '../data/club_models.dart';
import '../data/club_repository.dart';

final membershipRepositoryProvider = Provider<MembershipRepository>(
  (ref) => const SeedMembershipRepository(),
);

/// Keadaan pengambilan PB-ku dari server. Layar memakainya supaya "masih
/// dimuat" dan "gagal dimuat" tidak tampil sebagai "belum punya PB".
enum MembershipLoad { ready, loading, failed }

class MembershipLoadNotifier extends Notifier<MembershipLoad> {
  @override
  MembershipLoad build() {
    // Ganti akun: keadaan akun sebelumnya tidak ikut.
    ref.watch(sessionProvider.select((s) => s?.email));
    return MembershipLoad.ready;
  }

  void set(MembershipLoad value) => state = value;
}

final membershipLoadProvider =
    NotifierProvider<MembershipLoadNotifier, MembershipLoad>(
      MembershipLoadNotifier.new,
    );

/// PB tempat pengguna tercatat sebagai member. Perubahan (konfirmasi ikut,
/// bukti transfer) disimpan di cache per akun.
class MembershipNotifier extends Notifier<List<Membership>> {
  /// Sudah pernah berhasil diambil dari server untuk akun ini.
  var _loaded = false;
  late ReloadQueue _reloads;

  @override
  List<Membership> build() {
    _loaded = false;
    _reloads = ReloadQueue(_load);
    final store = ref.watch(localStoreProvider);
    final user = ref.watch(sessionProvider);
    if (user == null) return const [];
    final key = accountCacheKey(ref, CacheKeys.membership);
    listenSelf(
      (_, next) => writeCachedText(
        store,
        key,
        '{"email":${jsonEncode(user.email)},"items":${membershipsToText(next)}}',
      ),
    );
    final cached = readCached<List<Membership>?>(store, key, (json) {
      final m = json! as Map<String, Object?>;
      // Cache milik akun lain tidak dipakai.
      if (m['email'] != user.email) return null;
      return [for (final x in m['items']! as List) membershipFromJson(x)];
    }, null);
    final client = ref.watch(supabaseClientProvider);
    if (client != null) {
      // Mode Supabase: PB-ku dari catatan member yang tertaut ke akun ini.
      Future.microtask(reload);
      return cached ?? const [];
    }
    return cached ??
        ref
            .read(membershipRepositoryProvider)
            .forUser(user.email, ref.read(nowProvider)());
  }

  SupabaseMembership? get _remote {
    final client = ref.read(supabaseClientProvider);
    return client == null ? null : SupabaseMembership(client);
  }

  /// Mengambil ulang PB-ku dari server (mode Supabase), atau hanya sesi
  /// [events] kalau yang berubah sudah jelas.
  Future<void> reload({Set<String>? events}) => _reloads.add(events);

  Future<void> _load(Set<String>? events) async {
    if (!ref.mounted) return;
    final remote = _remote;
    if (remote == null) return;
    // Akun bisa berganti selagi memuat. Jawaban untuk akun lama dibuang.
    final mine = _reloads;
    bool stale() => !ref.mounted || !identical(mine, _reloads);
    final load = ref.read(membershipLoadProvider.notifier);
    // Yang belum berhasil dimuat seluruhnya tidak bisa ditambal per sesi.
    final whole =
        !_loaded || ref.read(membershipLoadProvider) == MembershipLoad.failed;
    // Penyegaran di latar tidak mengubah layar yang sudah berisi.
    if (state.isEmpty && !_loaded) load.set(MembershipLoad.loading);
    final known = state;
    try {
      final list = await remote
          .fetch(known: known, only: whole ? null : events)
          .timeout(loadTimeout);
      if (stale()) return;
      // Baru keluar dari satu PB: yang datang masih memuat PB itu.
      if (!identical(known, state)) return unawaited(reload());
      _loaded = true;
      state = list;
      load.set(MembershipLoad.ready);
    } on Object {
      // Tetap memakai data terakhir.
      if (!stale()) load.set(MembershipLoad.failed);
    }
  }

  /// Sudah keluar dari PB [pbId].
  void forget(String pbId) => state = [
    for (final m in state)
      if (m.pbId != pbId) m,
  ];

  /// Di mode Supabase perubahan dikirim lewat fungsi server, lalu sesinya
  /// diambil ulang. Hasilnya false kalau gagal terkirim. Null di mode lokal:
  /// perubahan dikerjakan pemanggil.
  Future<bool>? _sendRemote(
    Iterable<String> eventIds,
    Future<void> Function(SupabaseMembership r) send,
  ) {
    final remote = _remote;
    if (remote == null) return null;
    return () async {
      var sent = true;
      try {
        await send(remote);
      } on Object {
        // Galat ditampilkan sebagai data lama; layar bisa dicoba lagi.
        sent = false;
      }
      // Yang ditolak bisa berarti sudah bukan member lagi, jadi semuanya
      // dibaca ulang.
      await reload(events: sent ? {...eventIds} : null);
      return sent;
    }();
  }

  void _updateEvent(
    String pbId,
    String eventId,
    SessionEvent Function(SessionEvent e, String memberId) change,
  ) {
    state = [
      for (final m in state)
        m.pbId != pbId
            ? m
            : m.copyWith(
                events: [
                  for (final e in m.events)
                    e.id == eventId ? change(e, m.memberId) : e,
                ],
              ),
    ];
  }

  /// Menjawab ikut atau batal, mengikuti aturan iuran PB-nya. Null
  /// menghapus jawaban. Hasilnya false kalau jawabannya gagal terkirim.
  Future<bool> setRsvp(String pbId, String eventId, Rsvp? rsvp) async {
    if (rsvp != null) {
      final sent = _sendRemote([eventId], (r) => r.setRsvp(eventId, rsvp));
      if (sent != null) return sent;
    }
    final m = state.where((x) => x.pbId == pbId).firstOrNull;
    if (m == null) return false;
    // Sama dengan server: PB ini meminta bayar dulu (lihat [joinPaid]).
    if (rsvp == Rsvp.ikut && m.payFirst(eventId) > 0) return false;
    final now = ref.read(nowProvider)();
    _updateEvent(
      pbId,
      eventId,
      (e, me) => switch (rsvp) {
        Rsvp.ikut || Rsvp.tunggu => e.confirm(me, m.duesSystem, m.fee),
        Rsvp.tidak => e.cancel(me, now, m.duesSystem, m.fee),
        null => e.clearRsvp(me, m.duesSystem, m.fee),
      },
    );
    return true;
  }

  /// Ikut sekaligus mengirim bukti bayarnya, untuk PB yang meminta bayar dulu.
  Future<JoinPaid> joinPaid(String pbId, String eventId, String path) async {
    var full = false;
    final sent = _sendRemote([eventId], (r) async {
      full = !await r.joinPaid(pbId, eventId, path);
    });
    if (sent != null) {
      return !await sent
          ? JoinPaid.failed
          : full
          ? JoinPaid.full
          : JoinPaid.joined;
    }
    final m = state.where((x) => x.pbId == pbId).firstOrNull;
    final event = m?.eventById(eventId);
    if (m == null || event == null) return JoinPaid.failed;
    if (event.isFull) return JoinPaid.full;
    final proof = PaymentProof(path: path, sentAt: ref.read(nowProvider)());
    _updateEvent(
      pbId,
      eventId,
      (e, me) => e.joinPaid(me, proof, m.duesSystem, m.fee),
    );
    return JoinPaid.joined;
  }

  /// Batal mendadak: mengajukan pengembalian ke pengurus dengan alasan.
  /// Hasilnya false kalau gagal terkirim.
  Future<bool> requestRefund(String pbId, String eventId, String reason) async {
    final sent = _sendRemote([
      eventId,
    ], (r) => r.requestRefund(eventId, reason));
    if (sent != null) return sent;
    _updateEvent(pbId, eventId, (e, me) => e.requestRefund(me, reason));
    return true;
  }

  /// Mengirim satu bukti transfer untuk satu atau beberapa iuran yang belum
  /// lunas. Hasilnya false kalau gagal terkirim.
  Future<bool> submitProof(
    String pbId,
    List<String> eventIds,
    String path,
  ) async {
    final sent = _sendRemote(
      eventIds,
      (r) => r.submitProof(pbId, eventIds, path),
    );
    if (sent != null) return sent;
    final now = ref.read(nowProvider)();
    for (final id in eventIds) {
      _updateEvent(pbId, id, (e, me) {
        final due = e.dues[me];
        if (due == null || due.paid) return e;
        return e.copyWith(
          dues: {
            ...e.dues,
            me: due.copyWith(
              proof: PaymentProof(path: path, sentAt: now),
            ),
          },
        );
      });
    }
    return true;
  }
}

final membershipProvider =
    NotifierProvider<MembershipNotifier, List<Membership>>(
      MembershipNotifier.new,
    );

/// Pemberitahuan "kamu masuk dari daftar tunggu" yang sudah ditutup, dengan
/// kunci `pbId|eventId`. Disimpan per akun.
class SeenPromotionsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.seenPromotions);
    listenSelf((_, next) => writeCached(store, key, next.toList()));
    return readCached<Set<String>>(
      store,
      key,
      (json) => {for (final k in json! as List) k as String},
      const {},
    );
  }

  void dismiss(String pbId, String eventId) =>
      state = {...state, '$pbId|$eventId'};
}

final seenPromotionsProvider =
    NotifierProvider<SeenPromotionsNotifier, Set<String>>(
      SeenPromotionsNotifier.new,
    );

/// Sesi mendatang tempat pengguna otomatis masuk dari daftar tunggu dan
/// pemberitahuannya belum ditutup.
final promotionNoticesProvider =
    Provider<List<({String pbId, SessionEvent event})>>((ref) {
      final now = ref.watch(nowProvider)();
      final seen = ref.watch(seenPromotionsProvider);
      return [
        for (final m in ref.watch(membershipProvider))
          for (final e in m.events)
            if (e.start.isAfter(now) &&
                e.rsvps[m.memberId] == Rsvp.ikut &&
                e.promoted.contains(m.memberId) &&
                !seen.contains('${m.pbId}|${e.id}'))
              (pbId: m.pbId, event: e),
      ];
    });
