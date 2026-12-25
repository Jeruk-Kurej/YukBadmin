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

/// Sumber kabar perubahan: nama tabel yang berubah. Isi baris tidak
/// dipakai; data dibaca ulang lewat repository seperti biasa.
abstract interface class RealtimeSource {
  Stream<String> changes();
}

class SupabaseRealtimeSource implements RealtimeSource {
  const SupabaseRealtimeSource(this.client);
  final SupabaseClient client;

  @override
  Stream<String> changes() {
    late final RealtimeChannel channel;
    final controller = StreamController<String>(
      onCancel: () => client.removeChannel(channel),
    );
    channel = client.channel('yukbadmin-perubahan');
    for (final table in realtimeTables) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) => controller.add(table),
      );
    }
    // Status langganan dicatat di mode debug supaya mudah dicek saat
    // `flutter run`: "subscribed" berarti tersambung ke server.
    channel.subscribe((status, error) {
      if (kDebugMode) {
        debugPrint(
          'Realtime: ${status.name}${error == null ? '' : ' ($error)'}',
        );
      }
    });
    return controller.stream;
  }
}

/// Null di mode lokal: tidak ada server untuk didengarkan.
final realtimeSourceProvider = Provider<RealtimeSource?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return client == null ? null : SupabaseRealtimeSource(client);
});

/// Mendengarkan perubahan di server selama ada akun yang masuk, lalu memuat
/// ulang data yang terkena. Perubahan beruntun digabung (jeda singkat)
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
  void club() {
    // Perubahan pengurus di HP ini ikut dikabarkan balik oleh server.
    // Ditunggu lebih lama, supaya menandai beberapa nama berturut-turut tidak
    // memuat ulang seluruh data PB tiap ketukan.
    final own = ref.read(manageProvider.notifier).changes != seen;
    later('club', () {
      final manage = ref.read(manageProvider.notifier);
      seen = manage.changes;
      manage.reloadFromServer();
      ref.read(membershipProvider.notifier).reload();
      // Undangan pengurus dikabarkan lewat baris member orangnya.
      ref.read(managerNewsProvider.notifier).refresh();
      ref.invalidate(moderationProvider);
    }, own ? realtimeOwnDebounce : realtimeDebounce);
  }

  void refresh(String table) {
    switch (table) {
      case 'join_requests':
        later('join', () => ref.read(joinRequestsProvider.notifier).refresh());
        // Permintaan yang diterima menambah member.
        club();
      case 'members' || 'session_events' || 'rsvps' || 'attendance' || 'dues':
        club();
        // PB yang baru dinonaktifkan, dihapus, atau aktif lagi dikabarkan lewat
        // baris membernya.
        if (table == 'members') {
          later('pb', () => ref.invalidate(pbDownloadProvider));
        }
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

  final sub = source.changes().listen(refresh);

  // Sesi masuk yang kedaluwarsa diperbarui sendiri begitu ada internet. Data
  // yang tadi gagal dimuat karenanya dicoba lagi.
  final auth = ref.watch(supabaseClientProvider)?.auth.onAuthStateChange.listen(
    (data) {
      if (data.event != AuthChangeEvent.tokenRefreshed) return;
      if (ref.read(membershipLoadProvider) == MembershipLoad.failed ||
          ref.read(manageLoadErrorProvider) != null) {
        club();
      }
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
      final brief =
          ref.read(nowProvider)().difference(left) < realtimeBriefAbsence;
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

/// App ditinggal kurang dari ini: hanya data PB yang dimuat ulang.
const realtimeBriefAbsence = Duration(minutes: 1);
