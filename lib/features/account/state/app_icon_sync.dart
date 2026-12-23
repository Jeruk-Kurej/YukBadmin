import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/notifications/app_icon.dart';
import '../../club/data/club_models.dart';
import '../../club/state/club_providers.dart';
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../pb/state/providers.dart';

/// Akhir sesi tertua yang iurannya masih perlu dibayar sendiri, di semua PB.
/// Sesi yang belum selesai belum dihitung menunggak, dan iuran yang buktinya
/// sedang dicek tinggal menunggu pengurus.
DateTime? oldestUnpaidEnd(List<Membership> memberships, DateTime now) {
  DateTime? oldest;
  for (final m in memberships) {
    for (final e in m.events) {
      final due = e.dues[m.memberId];
      if (due == null || !due.remindable || e.end.isAfter(now)) continue;
      if (oldest == null || e.end.isBefore(oldest)) oldest = e.end;
    }
  }
  return oldest;
}

/// Mengabarkan tagihan akun yang masuk ke HP, untuk ekspresi ikon app.
/// Diawasi oleh app.
///
/// Yang dikirim hanya data yang baru saja dibaca dari server. Isi awal (kosong
/// atau dari cache) dilewati: kalau dianggap "tidak ada tagihan", ekspresinya
/// hilang keliru, dan kabar yang lebih baru dari server bisa tertimpa.
///
/// Dikirim tiap kali data dibaca ulang walau hasilnya sama, karena HP mungkin
/// sudah menerima kabar lain dari server sejak kiriman terakhir.
final appIconSyncProvider = Provider<void>((ref) {
  final icon = ref.watch(appIconProvider);
  if (icon == null) return;
  final user = ref.watch(sessionProvider);
  icon.setAccount(user?.email);
  if (user == null) return;

  final now = ref.watch(nowProvider);
  final container = ref.container;
  // Isi awal untuk akun ini dibuat dulu, supaya yang didengar setelah ini
  // hanya hasil baca dari server.
  ref.read(membershipProvider);
  ref.listen(membershipProvider, (_, next) {
    // Akun baru saja berganti dan bagian ini belum dibangun ulang.
    if (!identical(container.read(sessionProvider), user)) return;
    icon.setUnpaidSince(oldestUnpaidEnd(next, now()));
  });
});
