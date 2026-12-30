import '../../location/data/place_name.dart';
import '../../pb/data/pb_models.dart' show Pb;

/// Lama masa batal setelah PB atau toko dihapus pemiliknya. Sama dengan
/// `request_close_pb` dan `request_close_shop` di server.
const closingGrace = Duration(days: 7);

/// Yang bisa dinonaktifkan admin. Namanya sama dengan kolom `target` di server.
enum ModerationTarget { pb, toko }

/// Alasan melaporkan atau menonaktifkan. Admin tidak bisa memastikan sebuah PB
/// palsu, jadi [fiktif] ditulis sebagai laporan, bukan kepastian.
enum SuspendReason {
  nama('Nama atau foto tidak pantas'),
  penipuan('Dugaan penipuan'),
  fiktif('Dilaporkan tidak benar-benar ada'),
  spam('Spam atau dobel'),
  lain('Alasan lain');

  const SuspendReason(this.label);
  final String label;

  static SuspendReason parse(Object? name) =>
      values.where((r) => r.name == name).firstOrNull ?? lain;
}

/// Kenapa sebuah PB atau toko dinonaktifkan, dan satu putaran tinjau ulangnya.
class Moderation {
  const Moderation({
    required this.reason,
    required this.at,
    this.note,
    this.appeal,
    this.appealAt,
    this.answer,
  });

  final SuspendReason reason;
  final String? note;
  final DateTime at;

  /// Penjelasan dari pengurus atau pemilik toko.
  final String? appeal;
  final DateTime? appealAt;

  /// Jawaban admin kalau tetap nonaktif.
  final String? answer;

  /// Pengajuannya belum dijawab admin.
  bool get waiting => appeal != null && answer == null;

  Moderation appealed(String text, DateTime now) => Moderation(
    reason: reason,
    note: note,
    at: at,
    appeal: text,
    appealAt: now,
  );

  Moderation answered(String text) => Moderation(
    reason: reason,
    note: note,
    at: at,
    appeal: appeal,
    appealAt: appealAt,
    answer: text,
  );

  /// Baris `moderations`. Cache mode lokal memakai bentuk yang sama.
  Map<String, Object?> toJson() => {
    'reason': reason.name,
    'note': note,
    'created_at': at.toIso8601String(),
    'appeal': appeal,
    'appeal_at': appealAt?.toIso8601String(),
    'answer': answer,
  };

  static Moderation fromJson(Map<String, Object?> r) => Moderation(
    reason: SuspendReason.parse(r['reason']),
    note: r['note'] as String?,
    at: _time(r['created_at'])!,
    appeal: r['appeal'] as String?,
    appealAt: _time(r['appeal_at']),
    answer: r['answer'] as String?,
  );
}

/// Laporan pemain tentang sebuah PB. Pelapornya tidak disebut.
class PbReport {
  const PbReport({required this.reason, required this.at, this.note});

  final SuspendReason reason;
  final String? note;
  final DateTime at;

  Map<String, Object?> toJson() => {
    'reason': reason.name,
    'note': note,
    'created_at': at.toIso8601String(),
  };

  static PbReport fromJson(Map<String, Object?> r) => PbReport(
    reason: SuspendReason.parse(r['reason']),
    note: r['note'] as String?,
    at: _time(r['created_at'])!,
  );
}

/// Satu PB di mode Admin.
class AdminPb {
  const AdminPb({
    required this.id,
    required this.name,
    required this.venue,
    required this.district,
    required this.area,
    required this.managerName,
    required this.managerWhatsapp,
    required this.members,
    this.createdAt,
    this.logoPath,
    this.suspended = false,
    this.moderation,
    this.deleteAt,
    this.reports = const [],
  });

  final String id;
  final String name;
  final String venue;
  final String district;
  final String area;
  final String managerName;
  final String managerWhatsapp;
  final int members;
  final DateTime? createdAt;
  final String? logoPath;
  final bool suspended;
  final Moderation? moderation;

  /// Sedang dihapus pemiliknya, terhapus permanen pada waktu ini.
  final DateTime? deleteAt;

  /// Laporan yang belum diperiksa, dari yang terbaru.
  final List<PbReport> reports;

  /// Ada laporan atau pengajuan tinjau ulang yang menunggu admin.
  bool get needsReview => reports.isNotEmpty || (moderation?.waiting ?? false);

  static AdminPb fromRow(Map<String, Object?> r) => AdminPb(
    id: r['id']! as String,
    name: r['name']! as String,
    venue: r['venue']! as String,
    district: r['district']! as String,
    area: cityName(r['area']! as String),
    managerName: r['manager_name']! as String,
    managerWhatsapp: r['manager_whatsapp']! as String,
    members: r['member_count']! as int,
    createdAt: _time(r['created_at']),
    logoPath: r['logo_url'] as String?,
    suspended: r['suspended_at'] != null,
    moderation: switch (r['moderation']) {
      final Map<Object?, Object?> m => Moderation.fromJson(m.cast()),
      _ => null,
    },
    deleteAt: _time(r['delete_at']),
    reports: [
      for (final x in (r['reports'] as List? ?? const []))
        PbReport.fromJson((x as Map).cast()),
    ],
  );

  static AdminPb of(
    Pb pb, {
    Moderation? moderation,
    List<PbReport> reports = const [],
  }) => AdminPb(
    id: pb.id,
    name: pb.name,
    venue: pb.venue,
    district: pb.district,
    area: pb.area,
    managerName: pb.manager.name,
    managerWhatsapp: pb.manager.whatsapp,
    members: pb.memberCount,
    logoPath: pb.logoPath,
    suspended: moderation != null,
    moderation: moderation,
    deleteAt: pb.deleteAt,
    reports: reports,
  );
}

DateTime? _time(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();
