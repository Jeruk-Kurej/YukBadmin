import '../../location/data/player_location.dart';

/// Tier level pemain, dari F (baru mulai) sampai S (paling mahir).
enum Level {
  f('F'),
  e('E'),
  d('D'),
  c('C'),
  b('B'),
  a('A'),
  s('S');

  const Level(this.label);
  final String label;
}

/// Beberapa level sebagai satu tulisan: "D sampai C" kalau bersambung, "F, D"
/// kalau tidak.
String levelsLabel(Set<Level> levels) {
  if (levels.isEmpty) return 'Semua level';
  final sorted = levels.toList()..sort((a, b) => a.index - b.index);
  final (first, last) = (sorted.first, sorted.last);
  if (sorted.length == 1) return 'Level ${first.label}';
  return last.index - first.index == sorted.length - 1
      ? '${first.label} sampai ${last.label}'
      : sorted.map((l) => l.label).join(', ');
}

/// Yang bisa sudah termasuk dalam iuran per sesi. Pelatih diatur sendiri lewat
/// [Pb.coachFee].
enum FeeItem {
  lapangan('Sewa lapangan'),
  shuttlecock('Shuttlecock');

  const FeeItem(this.label);
  final String label;
}

/// Jenis keanggotaan yang diterima sebuah PB.
enum MemberType {
  tetap('Member tetap'),
  insidental('Insidental');

  const MemberType(this.label);
  final String label;
}

enum DayPart {
  pagi('Pagi'),
  siang('Siang'),
  sore('Sore'),
  malam('Malam');

  const DayPart(this.label);
  final String label;
}

/// Hari dalam seminggu, 1 = Senin sampai 7 = Minggu (sama dengan DateTime).
const dayNames = {
  1: 'Senin',
  2: 'Selasa',
  3: 'Rabu',
  4: 'Kamis',
  5: 'Jumat',
  6: 'Sabtu',
  7: 'Minggu',
};

const dayShort = {
  1: 'Sen',
  2: 'Sel',
  3: 'Rab',
  4: 'Kam',
  5: 'Jum',
  6: 'Sab',
  7: 'Min',
};

/// "Rabu dan Sabtu". Empat hari atau lebih disingkat: "Sen, Sel, Rab, dan Kam".
String dayList(Iterable<int> days) {
  final sorted = days.toSet().toList()..sort();
  if (sorted.length == 7) return 'Setiap hari';
  final names = [
    for (final d in sorted) (sorted.length > 3 ? dayShort : dayNames)[d]!,
  ];
  return switch (names) {
    [] => '',
    [final one] => one,
    [final a, final b] => '$a dan $b',
    _ => '${names.take(names.length - 1).join(', ')}, dan ${names.last}',
  };
}

class PbSession {
  const PbSession({
    required this.weekday,
    required this.startHour,
    required this.startMinute,
    required this.endHour,
    required this.endMinute,
    required this.venue,
  });

  final int weekday;
  final int startHour;
  final int startMinute;
  final int endHour;
  final int endMinute;
  final String venue;

  String get dayName => dayNames[weekday]!;

  String get start => _hm(startHour, startMinute);
  String get end => _hm(endHour, endMinute);
  String get timeRange => '$start–$end';

  DayPart get dayPart => startHour < 11
      ? DayPart.pagi
      : startHour < 15
      ? DayPart.siang
      : startHour < 18
      ? DayPart.sore
      : DayPart.malam;

  bool get isWeekend => weekday >= 6;

  static String _hm(int h, int m) =>
      '${h.toString().padLeft(2, '0')}.${m.toString().padLeft(2, '0')}';
}

class PbManager {
  const PbManager({required this.name, required this.whatsapp, this.photoPath});

  final String name;

  /// Nomor WhatsApp format internasional tanpa tanda plus, misalnya 6281311112222.
  final String whatsapp;

  /// Foto profil pemilik PB (alamat web). Hanya server yang mengisinya, dari
  /// akun pemilik; app tidak mengirimnya. Null: inisial yang tampil.
  final String? photoPath;

  String get initials {
    final parts = name
        .replaceFirst(RegExp(r'^(Pak|Bu|Mas|Mbak|Kak)\s+'), '')
        .split(' ')
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length.clamp(0, 2))
          .toUpperCase();
    }
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }
}

class Pb {
  const Pb({
    required this.id,
    required this.name,
    required this.venue,
    required this.district,
    required this.area,
    required this.memberCount,
    required this.quota,
    required this.minLevel,
    required this.maxLevel,
    required this.memberTypes,
    required this.feePerSession,
    required this.sessions,
    required this.about,
    required this.rules,
    required this.manager,
    required this.openForNewMembers,
    required this.artSeed,
    this.monthlyFee,
    this.latitude,
    this.longitude,
    this.foundedYear,
    this.levelTest = false,
    this.logoPath,
    this.photoPaths = const [],
    this.paymentInfo,
    this.courts,
    this.feeCovers = const {},
    this.coachFee,
    this.plusUntil,
    this.suspendedAt,
    this.deleteAt,
  });

  final String id;
  final String name;
  final String venue;
  final String district;
  final String area;
  final int memberCount;
  final int quota;
  final Level minLevel;
  final Level maxLevel;
  final Set<MemberType> memberTypes;

  /// Iuran per sesi dalam rupiah (untuk member insidental).
  final int feePerSession;

  /// Iuran bulanan member tetap dalam rupiah, kalau PB punya.
  final int? monthlyFee;
  final List<PbSession> sessions;
  final String about;
  final List<String> rules;
  final PbManager manager;
  final bool openForNewMembers;

  /// Menentukan variasi ilustrasi lapangan selama PB belum punya foto.
  final int artSeed;
  final double? latitude;
  final double? longitude;

  /// Tahun PB mulai berjalan, kalau diisi pengurus.
  final int? foundedYear;

  /// Calon member diminta ikut tes level sebelum bergabung.
  final bool levelTest;

  /// Path berkas logo di perangkat. Nanti diganti URL Supabase Storage.
  final String? logoPath;

  /// Path berkas foto PB di perangkat, untuk sampul dan galeri.
  final List<String> photoPaths;

  /// Cara bayar iuran yang ditulis pengurus, misalnya nomor rekening atau
  /// "tunai saat sesi". Hanya tampil untuk member.
  final String? paymentInfo;

  /// Lapangan yang biasa dipesan tiap sesi, jadi isian awal sesi baru. Null
  /// kalau belum diisi pengurus.
  final int? courts;

  /// Isi iuran per sesi. Kosong kalau belum diisi pengurus.
  final Set<FeeItem> feeCovers;

  /// Biaya pelatih per orang per sesi, jadi isian awal sesi baru. 0 berarti
  /// ada pelatih dan sudah termasuk iuran, null berarti tanpa pelatih.
  final int? coachFee;

  /// PB Plus berlaku sampai kapan. Null berarti PB Gratis. Hanya server yang
  /// mengisinya (lewat pembayaran).
  final DateTime? plusUntil;

  /// Dinonaktifkan admin sejak kapan. Hanya server yang mengisinya.
  final DateTime? suspendedAt;

  /// Dihapus pemiliknya: kapan terhapus permanen. Sebelum itu masih bisa
  /// dibatalkan. Hanya server yang mengisinya.
  final DateTime? deleteAt;

  /// Tampil ke pemain dan bisa menerima member.
  bool get isOpen => suspendedAt == null && deleteAt == null;

  /// Sedang memakai PB Plus pada [now].
  bool isPlus(DateTime now) => plusUntil != null && plusUntil!.isAfter(now);

  String get levelRange => minLevel == maxLevel
      ? minLevel.label
      : '${minLevel.label}–${maxLevel.label}';

  /// Jenis keanggotaan utama yang ditampilkan di kartu.
  MemberType get primaryType => memberTypes.contains(MemberType.tetap)
      ? MemberType.tetap
      : MemberType.insidental;

  PbSession get firstSession => sessions.first;

  /// Tidak ada tempat untuk member baru: slotnya habis atau pengurus sedang
  /// menutup pendaftaran.
  bool get isFull => !openForNewMembers || memberCount >= quota;

  bool acceptsLevel(Level level) =>
      level.index >= minLevel.index && level.index <= maxLevel.index;
}

/// Pilihan filter di layar Cari PB. Nilai kosong berarti tidak disaring.
class PbFilter {
  const PbFilter({
    this.query = '',
    this.levels = const {},
    this.memberType,
    this.minFee = feeFloor,
    this.maxFee = feeCeiling,
    this.dayParts = const {},
    this.weekdaysOnly = false,
    this.weekendOnly = false,
    this.weekday,
    this.maxKm,
  });

  static const feeFloor = 0;

  /// Ujung kanan saringan harga. Di sini berarti tanpa batas atas, supaya PB
  /// yang lebih mahal tetap muncul.
  static const feeCeiling = 300000;

  final String query;
  final Set<Level> levels;
  final MemberType? memberType;
  final int minFee;
  final int maxFee;
  final Set<DayPart> dayParts;
  final bool weekdaysOnly;
  final bool weekendOnly;

  /// Satu hari tertentu (1 = Senin), dipilih dari jadwal kosong di Beranda.
  final int? weekday;

  /// Jarak terjauh dari lokasi pemain. Null: semua jarak.
  final int? maxKm;

  /// Jumlah kelompok filter yang aktif, tidak termasuk kata kunci pencarian.
  int get activeCount =>
      (levels.isNotEmpty ? 1 : 0) +
      (memberType != null ? 1 : 0) +
      (minFee > feeFloor || maxFee < feeCeiling ? 1 : 0) +
      (dayParts.isNotEmpty ? 1 : 0) +
      (weekdaysOnly || weekendOnly || weekday != null ? 1 : 0) +
      (maxKm != null ? 1 : 0);

  /// [from] lokasi pemain. Tanpa lokasi, jarak tidak ikut menyaring.
  bool matches(Pb pb, [PlayerLocation? from]) {
    if (!pb.isOpen) return false;
    if (maxKm != null && from != null) {
      final km = from.kmToPb(pb);
      if (km == null || km > maxKm!) return false;
    }
    final q = query.trim().toLowerCase();
    if (q.isNotEmpty) {
      final haystack = '${pb.name} ${pb.venue} ${pb.district} ${pb.area}'
          .toLowerCase();
      if (!haystack.contains(q)) return false;
    }
    if (levels.isNotEmpty && !levels.any(pb.acceptsLevel)) return false;
    if (memberType != null && !pb.memberTypes.contains(memberType)) {
      return false;
    }
    if (pb.feePerSession < minFee) return false;
    if (maxFee < feeCeiling && pb.feePerSession > maxFee) return false;
    if (dayParts.isNotEmpty &&
        !pb.sessions.any((s) => dayParts.contains(s.dayPart))) {
      return false;
    }
    if (weekdaysOnly != weekendOnly) {
      final wantWeekend = weekendOnly;
      if (!pb.sessions.any((s) => s.isWeekend == wantWeekend)) return false;
    }
    if (weekday != null && !pb.sessions.any((s) => s.weekday == weekday)) {
      return false;
    }
    return true;
  }

  PbFilter copyWith({
    String? query,
    Set<Level>? levels,
    MemberType? memberType,
    bool clearMemberType = false,
    int? minFee,
    int? maxFee,
    Set<DayPart>? dayParts,
    bool? weekdaysOnly,
    bool? weekendOnly,
    int? weekday,
    bool clearWeekday = false,
    int? maxKm,
    bool clearMaxKm = false,
  }) => PbFilter(
    query: query ?? this.query,
    levels: levels ?? this.levels,
    memberType: clearMemberType ? null : (memberType ?? this.memberType),
    minFee: minFee ?? this.minFee,
    maxFee: maxFee ?? this.maxFee,
    dayParts: dayParts ?? this.dayParts,
    weekdaysOnly: weekdaysOnly ?? this.weekdaysOnly,
    weekendOnly: weekendOnly ?? this.weekendOnly,
    weekday: clearWeekday ? null : (weekday ?? this.weekday),
    maxKm: clearMaxKm ? null : (maxKm ?? this.maxKm),
  );
}

/// Preferensi main yang diisi pemain setelah masuk.
class PlayerPreferences {
  const PlayerPreferences({this.level, this.area, this.weekdays = const {}});

  /// Null berarti pemain belum mengisi level (melewati preferensi). Untuk
  /// mencocokkan PB dianggap F, lihat [playLevel].
  final Level? level;

  /// Kecamatan dan kotanya, misalnya "Mulyorejo, Surabaya". Terlihat di
  /// profil member. Null: belum diisi.
  final String? area;
  final Set<int> weekdays;

  /// Level yang dipakai: yang belum tahu atau benar-benar baru dianggap F.
  Level get playLevel => level ?? Level.f;

  PlayerPreferences copyWith({
    Level? level,
    bool clearLevel = false,
    String? area,
    bool clearArea = false,
    Set<int>? weekdays,
  }) => PlayerPreferences(
    level: clearLevel ? null : (level ?? this.level),
    area: clearArea ? null : (area ?? this.area),
    weekdays: weekdays ?? this.weekdays,
  );

  /// Skor kecocokan sederhana: level masuk rentang PB dan ada sesi di hari
  /// pilihan. Jaraknya tidak dihitung di sini, lihat `filteredPbProvider`.
  int scoreFor(Pb pb) {
    var score = 0;
    if (pb.acceptsLevel(playLevel)) score += 2;
    if (pb.sessions.any((s) => weekdays.contains(s.weekday))) score += 2;
    return score;
  }

  /// Yang cocok antara pemain dan PB ini, atau null. Level yang belum diisi
  /// tidak dianggap cocok.
  String? matchLabel(Pb pb) {
    final byLevel = level != null && pb.acceptsLevel(level!);
    final byDay = pb.sessions.any((s) => weekdays.contains(s.weekday));
    return switch ((byLevel, byDay)) {
      (true, true) => 'Level dan harimu cocok',
      (true, false) => 'Levelmu cocok',
      (false, true) => 'Harimu cocok',
      _ => null,
    };
  }
}
