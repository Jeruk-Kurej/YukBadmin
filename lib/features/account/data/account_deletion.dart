import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/widgets/yb_widgets.dart' show formatRupiah;
import '../../club/data/club_models.dart';
import '../../manage/data/manage_models.dart';

/// Urutan orang yang berhak meneruskan sebuah PB, dari yang paling berhak.
enum SuccessorRole {
  pengurus('Pengurus'),
  tetap('Member tetap'),
  insidental('Member insidental');

  const SuccessorRole(this.label);
  final String label;
}

/// Orang yang bisa jadi pemilik baru sebuah PB: pengurus atau member yang
/// punya akun.
class PbSuccessor {
  const PbSuccessor({
    required this.id,
    required this.name,
    required this.role,
    this.since,
    this.photoPath,
  });

  /// Akunnya: id Supabase Auth di server, email di mode lokal.
  final String id;
  final String name;
  final SuccessorRole role;
  final DateTime? since;
  final String? photoPath;

  String get initials => initialsOf(name);
}

/// Yang terjadi pada satu PB milik akun ini kalau akunnya dihapus.
class OwnedPbPlan {
  const OwnedPbPlan({
    required this.id,
    required this.name,
    required this.members,
    this.plusUntil,
    this.successors = const [],
  });

  final String id;
  final String name;
  final int members;

  /// Akhir PB Plus, kalau sekarang masih aktif.
  final DateTime? plusUntil;

  /// Calon pemilik baru, dari yang paling berhak. Kosong: PB-nya ikut terhapus.
  final List<PbSuccessor> successors;

  bool get closes => successors.isEmpty;
}

class DeletionPlan {
  const DeletionPlan({this.pbs = const [], this.lastAdmin = false});

  final List<OwnedPbPlan> pbs;

  /// Satu-satunya admin YukBadmin. Akunnya tidak bisa dihapus.
  final bool lastAdmin;
}

/// Hapus akun dan serah terima PB, dengan atau tanpa server.
abstract interface class AccountDeletion {
  Future<DeletionPlan> plan();

  /// Menghapus akun yang sedang masuk beserta datanya, lalu keluar.
  /// [successors] berisi pemilik baru tiap PB, [closing] PB yang disetujui ikut
  /// terhapus.
  Future<void> delete({
    Map<String, String> successors = const {},
    Set<String> closing = const {},
  });

  /// Calon pemilik baru PB [pbId], dari yang paling berhak.
  Future<List<PbSuccessor>> successors(String pbId);

  /// Menyerahkan PB [pbId] tanpa menghapus akun.
  Future<void> transfer(String pbId, String to);
}

PbSuccessor successorFromRow(Map<String, dynamic> r) => PbSuccessor(
  id: r['id'] as String,
  name: r['name'] as String,
  role: SuccessorRole.values.byName(r['role'] as String),
  since: _time(r['since']),
  photoPath: r['photo_url'] as String?,
);

DeletionPlan deletionPlanFromRow(Map<String, dynamic> r) => DeletionPlan(
  lastAdmin: r['last_admin'] == true,
  pbs: [
    for (final p in (r['pbs'] as List).cast<Map<String, dynamic>>())
      OwnedPbPlan(
        id: p['id'] as String,
        name: p['name'] as String,
        members: p['members'] as int,
        plusUntil: _time(p['plan_until']),
        successors: [
          for (final s in p['successors'] as List)
            successorFromRow(s as Map<String, dynamic>),
        ],
      ),
  ],
);

DateTime? _time(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

/// Membuang berkas yang ditandai server: foto profil, bukti transfer, foto PB
/// yang terhapus, dan sejenisnya. Server hanya bisa menandai; Supabase hanya
/// mengizinkan berkas dihapus lewat API Storage.
Future<void> removeDeletedFiles(SupabaseClient client) async {
  // Jawaban server dibatasi 1000 baris, dan sekali hapus juga 1000 berkas.
  const page = 1000;
  for (var round = 0; round < 20; round++) {
    final rows = (await client.rpc<List<dynamic>>('deleted_files_left'))
        .cast<Map<String, dynamic>>();
    final names = <String, List<String>>{};
    for (final r in rows) {
      names
          .putIfAbsent(r['bucket_id'] as String, () => [])
          .add(r['name'] as String);
    }
    for (final MapEntry(key: bucket, value: files) in names.entries) {
      await client.storage.from(bucket).remove(files);
    }
    if (rows.length < page) return;
  }
}

/// Satu hal yang perlu diketahui sebelum keluar dari sebuah PB. [money]: soal
/// uang, jadi sebaiknya dibereskan dulu.
typedef LeavingNote = ({String text, bool money});

/// Yang perlu diketahui sebelum keluar dari satu PB, selain keluar dari
/// daftar membernya.
List<LeavingNote> leavingNotes(Membership m, DateTime now) {
  final me = m.memberId;
  final dues = memberDues(m.events, me);
  int money(Iterable<SessionDue> list, int Function(Due d) of) =>
      list.fold(0, (sum, d) => sum + of(d.$2));

  final checking = dues.open.where((d) => d.$2.awaitingCheck).toList();
  final refunds = dues.open.where((d) => d.$2.refund != null).toList();
  final joined = m
      .upcoming(now)
      .where((e) => e.start.isAfter(now) && e.rsvps[me] == Rsvp.ikut)
      .length;
  return [
    if (dues.unpaid.isNotEmpty)
      (
        text:
            'Iuran ${formatRupiah(money(dues.unpaid, (d) => d.remaining))} '
            'belum dibayar',
        money: true,
      ),
    if (checking.isNotEmpty)
      (
        text:
            'Bukti transfer ${formatRupiah(money(checking, (d) => d.amount))} '
            'belum dicek',
        money: true,
      ),
    if (refunds.isNotEmpty)
      (
        text:
            'Pengembalian ${formatRupiah(money(refunds, (d) => d.moneyIn))} '
            'belum selesai',
        money: true,
      ),
    if (joined > 0) (text: 'Batal ikut $joined sesi', money: false),
  ];
}
