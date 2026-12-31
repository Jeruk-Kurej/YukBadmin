import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/data/supabase_config.dart';
import '../features/club/state/club_providers.dart';
import '../features/competition/state/competition_providers.dart';
import '../features/content/state/content_providers.dart';
import '../features/gear/state/gear_providers.dart';
import '../features/manage/state/manage_providers.dart';
import '../features/manage/state/manager_invites.dart';
import '../features/moderation/state/moderation_providers.dart';
import '../features/payment/payment_log.dart';
import '../features/pb/data/join_request.dart' show JoinRequestStatus;
import '../features/pb/state/join_request_providers.dart';
import '../features/pb/state/providers.dart';

/// Tabel yang didengarkan. Sama dengan migrasi 20261204110000_realtime.sql.
const realtimeTables = [
  'join_requests',
  'members',
  'session_events',
  'rsvps',
  'attendance',
  'dues',
  'competitions',
  'shops',
  'payments',
  'articles',
];

/// Satu baris yang berubah di server.
class RealtimeChange {
  const RealtimeChange(this.table, this.row, {this.deleted = false});

  final String table;

  /// Isi barisnya. Untuk baris yang dihapus hanya kunci utamanya.
  final Map<String, Object?> row;
  final bool deleted;
}

/// Sumber kabar perubahan. Barisnya hanya dipakai untuk tahu apa yang perlu
/// dibaca ulang; datanya tetap dibaca lewat repository seperti biasa.
abstract interface class RealtimeSource {
  /// [onConnected] dipanggil tiap kali server siap mengirim kabar: pertama
  /// kali, dan sesudah sambungannya putus. Perubahan sebelum itu tidak
  /// dikirim ulang, jadi harus dibaca sendiri.
  Stream<RealtimeChange> changes({required void Function() onConnected});
}

class SupabaseRealtimeSource implements RealtimeSource {
  const SupabaseRealtimeSource(
    this.client, {
    this.retryAfter = const Duration(seconds: 2),
  });

  final SupabaseClient client;

  /// Jeda sebelum menyambung lagi. Berlipat dua tiap kali gagal.
  final Duration retryAfter;

  @override
  Stream<RealtimeChange> changes({required void Function() onConnected}) {
    final controller = StreamController<RealtimeChange>();
    RealtimeChannel? channel;
    Timer? retry;
    var failures = 0;

    void leave() {
      final old = channel;
      channel = null;
      if (old != null) unawaited(client.removeChannel(old));
    }

    late final void Function() join;

    // Pustaka Supabase hanya menyambung lagi kalau internetnya putus. Kalau
    // server yang menolak, misalnya karena app dibuka dengan izin masuk yang
    // sudah kedaluwarsa, sambungannya mati sampai app dibuka ulang. Karena
    // itu disambungkan lagi dari sini, dengan izin yang terbaru.
    void later() {
      if (retry?.isActive ?? false) return;
      retry = Timer(retryAfter * (1 << failures), () {
        // Tanpa internet, pustakanya yang menunggu sampai tersambung.
        if (!client.realtime.isConnected) return later();
        if (failures < _maxDoubling) failures++;
        leave();
        join();
      });
    }

    join = () {
      final current = channel = client.channel('yukbadmin-perubahan');
      bool replaced() => !identical(current, channel);
      for (final table in realtimeTables) {
        current.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: table,
          callback: (change) {
            if (replaced()) return;
            final deleted = change.eventType == PostgresChangeEvent.delete;
            controller.add(
              RealtimeChange(
                table,
                deleted ? change.oldRecord : change.newRecord,
                deleted: deleted,
              ),
            );
          },
        );
      }
      current
        // "subscribed" datang lebih dulu, sekitar dua detik sebelum server
        // benar-benar mengirim perubahan.
        ..onSystemEvents((message) {
          if (replaced() || message is! Map) return;
          if (message['extension'] != 'postgres_changes') return;
          if (message['status'] != 'ok') return;
          retry?.cancel();
          failures = 0;
          onConnected();
        })
        // Status langganan dicatat di mode debug supaya mudah dicek saat
        // `flutter run`: "subscribed" berarti tersambung ke server.
        ..subscribe((status, error) {
          if (kDebugMode) {
            debugPrint(
              'Realtime: ${status.name}${error == null ? '' : ' ($error)'}',
            );
          }
          if (replaced()) return;
          if (status == RealtimeSubscribeStatus.subscribed) {
            retry?.cancel();
          } else {
            later();
          }
        });
    };

    controller.onCancel = () {
      retry?.cancel();
      leave();
    };
    join();
    return controller.stream;
  }

  /// Jeda terlama antar percobaan: 2 detik berlipat dua empat kali.
  static const _maxDoubling = 4;
}

/// Null di mode lokal: tidak ada server untuk didengarkan.
final realtimeSourceProvider = Provider<RealtimeSource?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : SupabaseRealtimeSource(client);
});

/// Mendengarkan perubahan di server selama ada akun yang masuk, lalu memuat
/// ulang yang terkena saja. Perubahan beruntun digabung (jeda singkat)
/// supaya satu tindakan tidak memicu banyak pemuatan.
final realtimeSyncProvider = Provider<void>((ref) {
  final source = ref.watch(realtimeSourceProvider);
  final signedIn = ref.watch(sessionProvider.select((s) => s != null));
  if (source == null || !signedIn) return;

  final timers = <String, Timer>{};
  void later(
    String key,
    void Function() action, [
    Duration wait = realtimeDebounce,
  ]) {
    timers[key]?.cancel();
    timers[key] = Timer(wait, () {
      if (ref.mounted) action();
    });
  }

  // Jumlah perubahan pengurus di HP ini saat data PB terakhir dimuat ulang.
  var seen = ref.read(manageProvider.notifier).changes;

  /// Memuat ulang data PB sesudah kabarnya reda.
  void reloadPb(String key, void Function(ManageNotifier manage) action) {
    // Perubahan pengurus di HP ini ikut dikabarkan balik oleh server.
    // Ditunggu lebih lama, supaya menandai beberapa nama berturut-turut tidak
    // memuat ulang tiap ketukan.
    final own = ref.read(manageProvider.notifier).changes != seen;
    later(key, () {
      final manage = ref.read(manageProvider.notifier);
      seen = manage.changes;
      action(manage);
    }, own ? realtimeOwnDebounce : realtimeDebounce);
  }

  // Sesi yang perlu dibaca ulang, untuk pengurus dan untuk PB-ku.
  final managed = <String>{};
  final joined = <String>{};
  // Tagihan sendiri berubah: cara bayar dan aturan iuran PB-nya ikut dibaca.
  var billed = false;

  /// PB, member, dan pengurusnya, serta sesi yang berubah.
  void club() => reloadPb('club', (manage) {
    // Sesi yang berubah sudah ikut di sini.
    timers.remove('sesi')?.cancel();
    managed.clear();
    joined.clear();
    billed = false;
    manage.reloadFromServer();
    ref.read(membershipProvider.notifier).reload();
    // Undangan pengurus dikabarkan lewat baris member orangnya.
    ref.read(managerNewsProvider.notifier).refresh();
    ref.invalidate(moderationProvider);
  });

  /// Satu sesi, atau jawaban, kehadiran, dan iuran di dalamnya, berubah.
  void session(RealtimeChange change) {
    final row = change.row;
    final id = row[change.table == 'session_events' ? 'id' : 'event_id'];
    if (id is! String) return club();
    final open = ref.read(manageProvider);
    final clubs = ref.read(membershipProvider);
    // PB pemilik sesinya. Null kalau sesinya belum dikenal di HP ini.
    final pbId =
        row['pb_id'] ??
        (open.eventById(id) != null
            ? open.pb?.id
            : clubs.where((m) => m.eventById(id) != null).firstOrNull?.pbId);
    // Aturan akses di server tidak berlaku untuk kabar hapus: yang dihapus di
    // PB orang lain juga sampai ke sini.
    if (change.deleted && pbId == null) return;
    // Iuran dan kehadiran orang lain tidak tampil di PB-ku.
    final mine = switch (change.table) {
      'dues' ||
      'attendance' => clubs.any((m) => m.memberId == row['member_id']),
      _ => true,
    };
    if (pbId == null || pbId == open.pb?.id) managed.add(id);
    if (mine && (pbId == null || clubs.any((m) => m.pbId == pbId))) {
      joined.add(id);
      if (change.table == 'dues') billed = true;
    }
    if (managed.isEmpty && joined.isEmpty) return;
    reloadPb('sesi', (manage) {
      if (managed.isNotEmpty) manage.reloadFromServer(events: {...managed});
      if (joined.isNotEmpty) {
        ref
            .read(membershipProvider.notifier)
            .reload(events: billed ? null : {...joined});
      }
      managed.clear();
      joined.clear();
      billed = false;
    });
  }

  /// Permintaan gabung. Pemain menunggu jawabannya di layar, jadi yang gagal
  /// dibaca dicoba beberapa kali lagi.
  Future<void> joins([int tries = 1]) async {
    final waiting = {
      for (final r in ref.read(joinRequestsProvider))
        if (r.status == JoinRequestStatus.menunggu) r.id,
    };
    final read = await ref.read(joinRequestsProvider.notifier).refresh();
    if (!ref.mounted) return;
    if (!read) {
      if (tries < _joinTries) {
        later('join', () => joins(tries + 1), realtimeRetry);
      }
      return;
    }
    // Baru diterima: PB-nya sekarang ada di PB-ku.
    final accepted = ref
        .read(joinRequestsProvider)
        .any(
          (r) =>
              r.status == JoinRequestStatus.diterima && waiting.contains(r.id),
        );
    if (accepted) club();
  }

  void refresh(String table) {
    switch (table) {
      case 'join_requests':
        later('join', joins);
        // Permintaan yang diterima menambah member.
        club();
      case 'members':
        club();
        // PB yang baru dinonaktifkan, dihapus, atau aktif lagi dikabarkan lewat
        // baris membernya.
        later('pb', () => ref.invalidate(pbDownloadProvider));
      case 'session_events' || 'rsvps' || 'attendance' || 'dues':
        club();
      case 'competitions':
        later('lomba', () => ref.read(competitionsProvider.notifier).reload());
      case 'shops':
        later('toko', () {
          ref.read(ownShopProvider.notifier).reloadFromServer();
          ref
            ..invalidate(allShopsProvider)
            ..invalidate(moderationProvider);
        });
      case 'payments':
        later('bayar', () => ref.invalidate(paymentLogProvider));
      case 'articles':
        later('artikel', () => ref.invalidate(articlesProvider));
    }
  }

  /// True kalau yang dihapus bukan urusan akun ini. Lihat [session].
  bool foreign(RealtimeChange change) {
    final id = change.row['id'];
    if (!change.deleted || id is! String) return false;
    return switch (change.table) {
      'members' =>
        ref.read(manageProvider).memberById(id) == null &&
            !ref.read(membershipProvider).any((m) => m.memberId == id),
      'join_requests' => !ref.read(joinRequestsProvider).any((r) => r.id == id),
      _ => false,
    };
  }

  /// Ada data PB yang tadi gagal dimuat, misalnya karena belum ada internet.
  void retryFailed() {
    if (ref.read(membershipLoadProvider) == MembershipLoad.failed ||
        ref.read(manageLoadErrorProvider) != null) {
      club();
    }
  }

  // Kapan seluruh data terakhir dimuat, dan apakah sejak itu sudah pernah
  // tersambung.
  var loadedAt = ref.read(nowProvider)();
  var connected = false;

  /// Server mulai mengirim kabar. Yang berubah sebelum itu tidak dikirim
  /// ulang, jadi dibaca sendiri.
  void onConnected() {
    final now = ref.read(nowProvider)();
    final fresh = now.difference(loadedAt) < realtimeBriefAbsence;
    if (!fresh) {
      realtimeTables.forEach(refresh);
    } else if (connected) {
      refresh('join_requests');
    } else {
      // App baru dibuka: datanya baru saja dimuat, jadi cukup yang ditunggu
      // pemain dan yang tadi gagal.
      later('join', joins);
      retryFailed();
    }
    loadedAt = now;
    connected = true;
  }

  final sub = source.changes(onConnected: onConnected).listen((change) {
    switch (change.table) {
      case 'session_events' || 'rsvps' || 'attendance' || 'dues':
        session(change);
      default:
        if (!foreign(change)) refresh(change.table);
    }
  });

  // Sesi masuk yang kedaluwarsa diperbarui sendiri begitu ada internet. Data
  // yang tadi gagal dimuat karenanya dicoba lagi.
  final auth = ref.watch(supabaseClientProvider)?.auth.onAuthStateChange.listen(
    (data) {
      if (data.event == AuthChangeEvent.tokenRefreshed) retryFailed();
    },
    // Gagal diperbarui berarti belum ada internet; Supabase mencobanya lagi.
    onError: (Object _) {},
  );

  // Sambungan putus begitu app diminimalkan, dan perubahan selama itu tidak
  // dikirim ulang. Saat app dibuka lagi semuanya dimuat ulang, supaya
  // misalnya pengingat iuran tetap muncul. Kalau hanya sebentar, misalnya
  // membalas WhatsApp, cukup data PB dan permintaan gabung.
  DateTime? leftAt;
  final lifecycle = AppLifecycleListener(
    onPause: () {
      leftAt = ref.read(nowProvider)();
      ref.read(manageProvider.notifier).saveNow();
    },
    onResume: () {
      final left = leftAt;
      if (left == null) return;
      leftAt = null;
      loadedAt = ref.read(nowProvider)();
      connected = false;
      final brief = loadedAt.difference(left) < realtimeBriefAbsence;
      (brief ? const ['join_requests'] : realtimeTables).forEach(refresh);
    },
  );
  ref.onDispose(() {
    lifecycle.dispose();
    auth?.cancel();
    sub.cancel();
    for (final t in timers.values) {
      t.cancel();
    }
  });
});

/// Jeda penggabungan perubahan beruntun.
const realtimeDebounce = Duration(milliseconds: 400);

/// Jeda yang sama setelah pengurus mengubah sesuatu di HP ini.
const realtimeOwnDebounce = Duration(milliseconds: 2500);

/// Jeda sebelum permintaan gabung yang gagal dibaca dicoba lagi, dan berapa
/// kali seluruhnya dicoba.
const realtimeRetry = Duration(seconds: 3);
const _joinTries = 4;

/// App ditinggal kurang dari ini: hanya data PB yang dimuat ulang.
const realtimeBriefAbsence = Duration(minutes: 1);
