import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/local_store.dart';
import '../../../core/notifications/phone_notifications.dart';
import '../../admin/state/admin_providers.dart';
import '../../club/state/club_providers.dart';
import '../../gear/state/gear_providers.dart';
import '../../manage/data/manage_models.dart' show monthNames;
import '../../manage/data/manager_notices.dart';
import '../../manage/state/manage_providers.dart'
    show manageProvider, nowProvider;
import '../../manage/state/manager_notices.dart';
import '../../competition/data/competition_models.dart' show shortDate;
import '../../pb_plus/pb_plus_providers.dart';
import '../../pb_plus/pb_plus_reports.dart' show eventsWithUnpaid;
import '../../pb/data/pb_models.dart' show dayNames;
import '../../pb/state/providers.dart';
import '../../shop/data/stats_models.dart';
import '../../shop/state/stats_providers.dart';
import '../data/activity_feed.dart';
import 'notices.dart';
import 'push_registration.dart';

/// Satu notifikasi HP. [key] mencegah notifikasi yang sama dikirim dua kali.
typedef PhoneAlert = ({String key, String title, String body});

/// Kunci tetap untuk satu notifikasi pemain.
String noticeAlertKey(PlayerNotice n) =>
    '${n.kind.name}|${n.pbId}|${n.title}|${n.time.toIso8601String()}';

/// Semua yang layak jadi notifikasi HP sekarang: isi halaman Notifikasi dan
/// kabar masuk dari daftar tunggu.
final phoneAlertsProvider = Provider<List<PhoneAlert>>((ref) {
  final now = ref.watch(nowProvider)();
  return [
    for (final p in ref.watch(promotionNoticesProvider))
      (
        key: 'promosi|${p.pbId}|${p.event.id}',
        title: 'Kamu masuk dari daftar tunggu',
        body:
            'Kamu telah tergabung dalam ${p.event.title} hari '
            '${dayNames[p.event.start.weekday]}, ${p.event.start.day} '
            '${monthNames[p.event.start.month - 1].substring(0, 3)}.',
      ),
    for (final n in ref.watch(playerNoticesProvider))
      // Tagihan sesi mendatang dibuat saat pemain sendiri menekan Ikut, jadi
      // cukup tampil di halaman Notifikasi. HP baru diberi tahu setelah
      // sesinya mulai dan iurannya masih belum dibayar.
      if (n.kind != NoticeKind.unpaid || !n.time.isAfter(now))
        (key: noticeAlertKey(n), title: n.title, body: n.message),
    ...ref.watch(planRequestAlertsProvider),
    ...ref.watch(shopReportAlertsProvider),
    ...ref.watch(pbPlusAlertsProvider),
    ...ref.watch(managerAlertsProvider),
  ];
});

/// Untuk pengurus PB Plus: pengingat iuran yang belum dibayar (paling sering
/// tiap 3 hari untuk satu sesi, selama 14 hari) dan Plus yang hampir
/// berakhir. Pengingatnya ke pengurus supaya dia menagih; app tidak
/// mengirim pesan WhatsApp otomatis ke member.
final pbPlusAlertsProvider = Provider<List<PhoneAlert>>((ref) {
  final status = ref.watch(pbPlusStatusProvider).value;
  final state = ref.watch(manageProvider);
  final pb = state.pb;
  if (pb == null || status == null || !status.plus) return const [];
  final now = ref.watch(nowProvider)();
  return [
    for (final e in eventsWithUnpaid(state.events, now))
      (
        key: 'iuran|${pb.id}|${e.id}|${now.difference(e.end).inDays ~/ 3}',
        title: 'Iuran belum dibayar',
        body:
            '${e.unpaidCount} member belum membayar iuran ${e.title}. '
            'Buka Iuran untuk mengingatkan.',
      ),
    if (status.endingSoon(now))
      (
        key: 'plus-berakhir|${pb.id}|${status.planUntil!.toIso8601String()}',
        title: 'PB Plus hampir berakhir',
        body:
            'PB Plus ${pb.name} berakhir ${shortDate(status.planUntil!)}. '
            'Perpanjang di Paket PB supaya fiturnya tetap tersedia.',
      ),
  ];
});

/// Untuk pengurus: yang minta gabung, bukti transfer, dan pembatalan.
final managerAlertsProvider = Provider<List<PhoneAlert>>((ref) {
  final pb = ref.watch(manageProvider.select((s) => s.pb));
  if (pb == null) return const [];
  return [
    for (final n in ref.watch(managerNoticesProvider))
      if (managerAlertText(n, pb.name) case final text?)
        (
          key: [
            n.kind.topic,
            pb.id,
            ?n.event?.id,
            n.memberId ?? n.request?.id ?? '${n.names.length}',
            '${n.at?.millisecondsSinceEpoch}',
          ].join('|'),
          title: text.title,
          body: text.body,
        ),
  ];
});

/// Isi laporan bulanan Statistik Pengunjung untuk pemilik toko.
String monthlyReportText(ShopStats stats) =>
    'Dalam 30 hari terakhir produkmu tayang ${stats.impressions} kali, '
    'dibuka ${stats.taps} kali, dan ${stats.contacts} orang menghubungi '
    'lewat WhatsApp.';

/// Laporan bulanan: satu notifikasi per toko per bulan, atau null kalau toko
/// belum punya kunjungan sama sekali.
PhoneAlert? shopReportAlert(String shopId, ShopStats stats, DateTime now) {
  if (stats.isEmpty) return null;
  final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
  return (
    key: 'laporan-bulanan|$shopId|$month',
    title: 'Laporan statistik pengunjung',
    body: monthlyReportText(stats),
  );
}

/// Untuk pemilik toko: laporan bulanan dari statistik 30 hari terakhir.
/// Dihitung di app karena notifikasi HP di sini lokal; tanpa server tidak
/// ada laporan.
final shopReportAlertsProvider = Provider<List<PhoneAlert>>((ref) {
  final shop = ref.watch(ownShopProvider.select((s) => s.shop));
  if (shop == null || ref.watch(statsRepositoryProvider) == null) {
    return const [];
  }
  final stats = ref.watch(shopStatsProvider(shop.id)).value;
  if (stats == null) return const [];
  final alert = shopReportAlert(shop.id, stats, ref.watch(nowProvider)());
  return [?alert];
});

/// Untuk admin: satu notifikasi per permintaan ganti paket dari toko.
/// Permintaan baru (waktu berbeda) dari toko yang sama dikirim lagi.
final planRequestAlertsProvider = Provider<List<PhoneAlert>>((ref) {
  if (ref.watch(isAdminProvider).value != true) return const [];
  return [
    for (final s in ref.watch(allShopsProvider).value ?? const [])
      if ((s.planRequest, s.planRequestedAt) case (final plan?, final at?))
        (
          key: 'ganti-paket|${s.id}|${at.toIso8601String()}',
          title: 'Toko minta ganti paket',
          body: '${s.name} ingin ganti ke ${plan.label}.',
        ),
  ];
});

/// Kunci notifikasi HP yang sudah dikirim, per akun. Null berarti akun ini
/// belum pernah dicek, sehingga yang sudah ada tidak dikirim ulang sekaligus.
class ShownAlertsNotifier extends Notifier<Set<String>?> {
  /// Batas kunci yang disimpan supaya cache tidak terus membesar.
  static const maxKeys = 200;

  @override
  Set<String>? build() {
    final store = ref.watch(localStoreProvider);
    final key = accountCacheKey(ref, CacheKeys.shownAlerts);
    listenSelf((_, next) {
      if (next != null) writeCached(store, key, next.toList());
    });
    return readCached<Set<String>?>(
      store,
      key,
      (json) => {for (final k in json! as List) k as String},
      null,
    );
  }

  void markShown(Iterable<String> keys) {
    final all = [...?state, ...keys];
    state = all.skip(all.length > maxKeys ? all.length - maxKeys : 0).toSet();
  }
}

final shownAlertsProvider = NotifierProvider<ShownAlertsNotifier, Set<String>?>(
  ShownAlertsNotifier.new,
);

/// Notifikasi yang belum pernah dikirim. Pertama kali dicek ([shown] null),
/// semuanya dianggap sudah terlihat di app sehingga tidak ada yang dikirim.
List<PhoneAlert> newPhoneAlerts(Set<String>? shown, List<PhoneAlert> current) {
  if (shown == null) return const [];
  return [
    for (final a in current)
      if (!shown.contains(a.key)) a,
  ];
}

/// Mengirim notifikasi baru ke HP setiap daftar notifikasi berubah, lalu
/// mencatatnya. Diawasi oleh app; hanya bekerja saat ada akun yang masuk.
final phoneAlertDeliveryProvider = Provider<void>((ref) {
  ref.listen(phoneAlertsProvider, (_, current) {
    // Dijalankan setelah pembangunan selesai karena mengubah provider lain.
    Future.microtask(() => _deliver(ref, current));
  }, fireImmediately: true);
});

/// Awal kunci kabar yang sudah dikirim server.
final _fromServer = {
  for (final k in const [
    NoticeKind.reminder,
    NoticeKind.short,
    NoticeKind.newOwner,
    NoticeKind.managerInvite,
    NoticeKind.managerAnswer,
    NoticeKind.enrolled,
    NoticeKind.reschedule,
    NoticeKind.pbClosing,
    NoticeKind.pbSuspended,
    NoticeKind.joinAccepted,
    NoticeKind.joinDeclined,
  ])
    k.name,
  for (final k in const [
    ManagerNoticeKind.join,
    ManagerNoticeKind.proof,
    ManagerNoticeKind.refund,
  ])
    k.topic,
};

Future<void> _deliver(Ref ref, List<PhoneAlert> current) async {
  if (ref.read(sessionProvider) == null) return;
  final shown = ref.read(shownAlertsProvider);
  // Data akun belum termuat: jangan jadikan daftar kosong sebagai patokan,
  // supaya notifikasi lama tidak terkirim sekaligus setelah data tiba.
  if (shown == null && current.isEmpty) return;
  final fresh = newPhoneAlerts(shown, current);
  ref.read(shownAlertsProvider.notifier).markShown([
    for (final a in current) a.key,
  ]);
  final notifier = ref.read(phoneNotifierProvider);
  if (notifier == null) return;
  final byServer = ref.read(pushRegistrationProvider);
  for (final a in fresh) {
    // Kabar yang sudah dikirim server jangan muncul dua kali.
    if (byServer && _fromServer.contains(a.key.split('|').first)) continue;
    await notifier.show(
      id: a.key.hashCode & 0x7fffffff,
      title: a.title,
      body: a.body,
      topic: a.key,
    );
  }
}
