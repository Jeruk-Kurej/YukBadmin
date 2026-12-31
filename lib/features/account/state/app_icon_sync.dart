import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/notifications/app_icon.dart';
import '../../club/data/club_models.dart';
import '../../club/state/club_providers.dart';
import '../../manage/data/manage_models.dart' show longestLate;
import '../../manage/state/manage_providers.dart' show nowProvider;
import '../../pb/state/providers.dart';

/// Batas bayar terlama yang sudah lewat, di semua PB yang memakai PB Plus:
/// tanggalnya, pukul 00.00. Hari penuh sejak itu sama dengan angka "Telat 3
/// hari" di app.
///
/// Ikon yang ikut mengingatkan adalah fitur PB Plus. Server menghitungnya
/// dengan aturan yang sama (`due_unpaid_since`), jadi ubah bersamaan.
DateTime? oldestMissedDeadline(List<Membership> memberships, DateTime now) {
  final late = longestLate([
    for (final m in memberships)
      if (m.isPlus(now)) ...m.deadlines(),
  ], now);
  return late == null ? null : DateTime(now.year, now.month, now.day - late);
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
    icon.setUnpaidSince(oldestMissedDeadline(next, now()));
  });
});
