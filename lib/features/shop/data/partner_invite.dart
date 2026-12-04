import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Toko partner tidak mendaftar sendiri: tim YukBadmin menghubungi toko,
/// lalu memberi kode undangan. Sampai ada server, kode yang berlaku ditulis
/// di sini (contoh untuk demo dan tes).
const partnerInviteCodes = {'MITRA-YB-2026'};

bool isValidPartnerCode(String code) =>
    partnerInviteCodes.contains(code.trim().toUpperCase());

/// Kode undangan yang baru dimasukkan, dipakai halaman Daftarkan toko.
/// Di mode Supabase kode diperiksa server (redeem_partner_invite).
class PendingPartnerCodeNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String code) => state = code.trim().toUpperCase();
}

final pendingPartnerCodeProvider =
    NotifierProvider<PendingPartnerCodeNotifier, String>(
      PendingPartnerCodeNotifier.new,
    );
