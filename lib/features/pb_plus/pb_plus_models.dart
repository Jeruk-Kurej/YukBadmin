import '../manage/data/manage_models.dart';

/// Harga dan batas PB Plus. Nilai sebenarnya ada di tabel `pb_plus_config`
/// di server dan bisa diubah tanpa merilis app; angka di [fallback] hanya
/// dipakai di mode lokal atau saat server belum terjangkau. Angka
/// sementara, ditentukan setelah wawancara.
class PbPlusConfig {
  const PbPlusConfig({
    this.priceMonth = 49000,
    this.priceYear = 490000,
    this.memberLimit = 35,
    this.graceDays = 30,
    this.managersFree = 1,
    this.managersPlus = 5,
    this.notesFree = 5,
    this.notesPlus = 100,
  });

  static const fallback = PbPlusConfig();

  final int priceMonth;
  final int priceYear;

  /// Batas member aktif PB Gratis.
  final int memberLimit;

  /// Hari tenggang sejak batas tercapai sebelum member baru ditahan.
  final int graceDays;
  final int managersFree;
  final int managersPlus;

  /// Foto catatan yang dibaca AI: percobaan sekali saja untuk PB Gratis, dan
  /// batas pengaman per bulan untuk PB Plus.
  final int notesFree;
  final int notesPlus;

  /// Berapa bulan gratis kalau membayar setahun dibanding bulanan.
  int get yearFreeMonths {
    if (priceMonth <= 0) return 0;
    return ((priceMonth * 12 - priceYear) / priceMonth).floor().clamp(0, 12);
  }

  /// Dari baris tabel `pb_plus_config` (`key`, `value`).
  factory PbPlusConfig.fromRows(Iterable<Map<String, dynamic>> rows) {
    final m = {for (final r in rows) r['key'] as String: r['value'] as int};
    const d = PbPlusConfig.fallback;
    return PbPlusConfig(
      priceMonth: m['price_month'] ?? d.priceMonth,
      priceYear: m['price_year'] ?? d.priceYear,
      memberLimit: m['member_limit'] ?? d.memberLimit,
      graceDays: m['grace_days'] ?? d.graceDays,
      managersFree: m['managers_free'] ?? d.managersFree,
      managersPlus: m['managers_plus'] ?? d.managersPlus,
      notesFree: m['notes_free'] ?? d.notesFree,
      notesPlus: m['notes_plus'] ?? d.notesPlus,
    );
  }
}

/// Status paket satu PB, dari server (`pb_plus_status`) atau dihitung di app
/// pada mode lokal.
class PbPlusStatus {
  const PbPlusStatus({
    required this.plus,
    required this.activeMembers,
    required this.config,
    this.planUntil,
    this.graceUntil,
    this.blocked = false,
    this.notesUsed = 0,
  });

  final bool plus;
  final DateTime? planUntil;

  /// Member yang hadir minimal sekali dalam 30 hari terakhir.
  final int activeMembers;
  final PbPlusConfig config;

  /// Akhir masa tenggang. Null kalau PB belum mencapai batas.
  final DateTime? graceUntil;

  /// Member baru sedang ditahan (batas tercapai dan masa tenggang habis).
  final bool blocked;

  /// Foto catatan yang sudah dibaca AI: sejak awal untuk PB Gratis, bulan ini
  /// untuk PB Plus.
  final int notesUsed;

  int get notesLeft {
    final left = (plus ? config.notesPlus : config.notesFree) - notesUsed;
    return left < 0 ? 0 : left;
  }

  int get memberLimit => config.memberLimit;

  /// PB Gratis sudah mencapai batas member aktif.
  bool get atLimit => !plus && activeMembers >= memberLimit;

  /// Sudah dekat batas: 5 member lagi (30 dari 35), belum mencapainya.
  bool get nearLimit =>
      !plus &&
      !atLimit &&
      activeMembers >= (memberLimit - 5).clamp(1, memberLimit);

  int get maxManagers => plus ? config.managersPlus : config.managersFree;

  /// Sisa hari Plus, atau null kalau bukan Plus. Hari penuh dibulatkan ke atas.
  int? daysLeft(DateTime now) {
    final until = planUntil;
    if (!plus || until == null) return null;
    final hours = until.difference(now).inHours;
    return (hours / 24).ceil().clamp(0, 100000);
  }

  /// Plus akan berakhir dalam [days] hari.
  bool endingSoon(DateTime now, {int days = 14}) {
    final left = daysLeft(now);
    return left != null && left <= days;
  }

  factory PbPlusStatus.fromJson(Map<String, dynamic> j) {
    DateTime? time(Object? v) =>
        v == null ? null : DateTime.parse(v as String).toLocal();
    return PbPlusStatus(
      plus: j['plus'] as bool,
      planUntil: time(j['plan_until']),
      activeMembers: j['active_members'] as int,
      graceUntil: time(j['grace_until']),
      blocked: j['blocked'] as bool,
      notesUsed: (j['notes_used'] as int?) ?? 0,
      config: PbPlusConfig(
        priceMonth: j['price_month'] as int,
        priceYear: j['price_year'] as int,
        memberLimit: j['member_limit'] as int,
        managersFree: j['managers_free'] as int,
        managersPlus: j['managers_plus'] as int,
        graceDays: PbPlusConfig.fallback.graceDays,
        notesFree: (j['notes_free'] as int?) ?? PbPlusConfig.fallback.notesFree,
        notesPlus: (j['notes_plus'] as int?) ?? PbPlusConfig.fallback.notesPlus,
      ),
    );
  }
}

/// Member aktif: tidak diarsipkan dan hadir minimal sekali di sesi yang
/// sudah mulai dalam [days] hari terakhir. Aturan yang sama dengan
/// `pb_active_members` di server.
int activeMembersOf({
  required List<Member> members,
  required List<SessionEvent> events,
  required DateTime now,
  int days = 30,
}) {
  final since = now.subtract(Duration(days: days));
  final present = <String>{
    for (final e in events)
      if (!e.start.isAfter(now) && !e.start.isBefore(since)) ...e.attendees,
  };
  return members.where((m) => present.contains(m.id)).length;
}

/// Status paket untuk mode lokal. [limitSince] adalah kapan PB mencapai
/// batas; null kalau belum. Hasilnya sama bentuknya dengan jawaban server.
PbPlusStatus computePlusStatus({
  required DateTime? plusUntil,
  required List<Member> members,
  required List<SessionEvent> events,
  required PbPlusConfig config,
  required DateTime now,
  DateTime? limitSince,
}) {
  final plus = plusUntil != null && plusUntil.isAfter(now);
  final active = activeMembersOf(members: members, events: events, now: now);
  final over = !plus && active >= config.memberLimit;
  final grace = over && limitSince != null
      ? limitSince.add(Duration(days: config.graceDays))
      : null;
  return PbPlusStatus(
    plus: plus,
    planUntil: plusUntil,
    activeMembers: active,
    config: config,
    graceUntil: grace,
    blocked: grace != null && !now.isBefore(grace),
  );
}
