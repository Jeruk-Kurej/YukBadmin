import '../../manage/data/manage_models.dart' show monthNames;
import '../../pb/data/pb_models.dart' show Level;

/// Status lomba di YukBadmin. "Selesai" tidak disimpan; dihitung dari
/// tanggal selesai ([Competition.isFinished]).
enum CompetitionStatus {
  menungguTinjauan('Menunggu tinjauan', 'menunggu_tinjauan'),
  ditolak('Ditolak', 'ditolak'),
  menungguBayar('Disetujui, menunggu pembayaran', 'menunggu_bayar'),
  dibatalkan('Dibatalkan', 'dibatalkan'),
  tayang('Tayang', 'tayang'),
  diturunkan('Diturunkan', 'diturunkan');

  const CompetitionStatus(this.label, this.db);
  final String label;

  /// Nilai di kolom `competitions.status`.
  final String db;

  static CompetitionStatus fromDb(String value) =>
      values.firstWhere((s) => s.db == value);
}

/// Lomba badminton yang dipromosikan di Info Lomba.
class Competition {
  const Competition({
    required this.id,
    required this.title,
    required this.organizer,
    required this.city,
    required this.venue,
    required this.startDate,
    required this.endDate,
    required this.registrationDeadline,
    required this.categories,
    required this.entryFee,
    required this.contactWhatsapp,
    required this.status,
    required this.createdBy,
    required this.createdAt,
    this.registrationUrl,
    this.promoted = false,
    this.posterPath,
    this.reviewNote,
    this.approvedAt,
    this.updatedAt,
    this.latitude,
    this.longitude,
    this.mapsUrl,
  });

  /// Titik lokasi tempat lomba. Null untuk lomba lama yang hanya punya nama
  /// tempat dan kota.
  final double? latitude;
  final double? longitude;

  /// Link Google Maps yang ditempel penyelenggara, kalau ada.
  final String? mapsUrl;

  /// Link Google Maps untuk tempat lomba: link yang ditempel, titiknya, atau
  /// pencarian nama tempat dan kota.
  String get mapsLink {
    if (mapsUrl != null && mapsUrl!.isNotEmpty) return mapsUrl!;
    final query = latitude != null && longitude != null
        ? '$latitude,$longitude'
        : '$venue, $city';
    return Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': query,
    }).toString();
  }

  /// Lama penyelenggara boleh membayar setelah disetujui.
  static const payWindow = Duration(days: 7);

  /// Poster lomba: alamat web, atau berkas di HP (mode lokal).
  final String? posterPath;

  /// Alasan admin menolak pengajuan.
  final String? reviewNote;

  /// Waktu admin menyetujui; batas bayar dihitung dari sini.
  final DateTime? approvedAt;

  /// Terakhir berubah; umur riwayat dihitung dari sini.
  final DateTime? updatedAt;

  /// Lama lomba yang sudah berhenti tersimpan di riwayat.
  static const historyWindow = Duration(days: 30);

  /// Sudah berhenti: selesai, ditolak, dibatalkan, diturunkan, atau tidak
  /// dibayar.
  bool isPast(DateTime now) =>
      isFinished(now) ||
      isExpired(now) ||
      const {
        CompetitionStatus.ditolak,
        CompetitionStatus.dibatalkan,
        CompetitionStatus.diturunkan,
      }.contains(status);

  /// Tanggal lomba ini terhapus dari riwayat, atau null kalau masih berjalan.
  /// Aturannya sama dengan `run_cleanup` di server.
  DateTime? removeAt(DateTime now) {
    if (!isPast(now)) return null;
    final dates = [
      if (isFinished(now))
        DateTime(endDate.year, endDate.month, endDate.day + 31),
      if (status == CompetitionStatus.menungguBayar && approvedAt != null)
        approvedAt!.add(payWindow + historyWindow),
      if (status != CompetitionStatus.menungguBayar &&
          status != CompetitionStatus.tayang &&
          status != CompetitionStatus.menungguTinjauan)
        (updatedAt ?? createdAt).add(historyWindow),
    ]..sort();
    return dates.firstOrNull;
  }

  /// Disetujui tetapi tidak dibayar dalam [payWindow], atau lombanya sudah
  /// selesai.
  bool isExpired(DateTime now) =>
      status == CompetitionStatus.menungguBayar &&
      approvedAt != null &&
      (now.difference(approvedAt!) > payWindow || isFinished(now));

  /// Masih boleh dibayar sekarang.
  bool isPayable(DateTime now) =>
      status == CompetitionStatus.menungguBayar && !isExpired(now);

  /// Batas akhir bayar, kalau sudah disetujui. Tidak lewat hari terakhir
  /// lombanya.
  DateTime? payDeadline() {
    final limit = approvedAt?.add(payWindow);
    return limit != null && limit.isAfter(_day(endDate))
        ? _day(endDate)
        : limit;
  }

  final String id;
  final String title;
  final String organizer;
  final String city;
  final String venue;

  /// Tanggal saja (jam diabaikan).
  final DateTime startDate;
  final DateTime endDate;
  final DateTime registrationDeadline;

  /// Kategori yang dipertandingkan, dipisah koma. Lihat
  /// [joinCompetitionCategories].
  final String categories;

  /// Biaya pendaftaran per peserta atau pasangan. 0 berarti gratis.
  final int entryFee;

  /// Nomor ternormalisasi (62...).
  final String contactWhatsapp;
  final String? registrationUrl;
  final CompetitionStatus status;

  /// Dibayar penyelenggara lewat Midtrans (diberi label "Promosi").
  final bool promoted;

  /// Pembuat: id pengguna Supabase, atau email di mode lokal.
  final String createdBy;
  final DateTime createdAt;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  bool isFinished(DateTime now) => _day(endDate).isBefore(_day(now));

  /// Tampil ke pemain: sudah tayang dan belum selesai.
  bool isPublic(DateTime now) =>
      status == CompetitionStatus.tayang && !isFinished(now);

  bool registrationOpen(DateTime now) =>
      !_day(registrationDeadline).isBefore(_day(now));

  Competition copyWith({
    CompetitionStatus? status,
    bool? promoted,
    String? posterPath,
    String? reviewNote,
    bool clearReviewNote = false,
    DateTime? approvedAt,
    bool clearApprovedAt = false,
    DateTime? updatedAt,
  }) => Competition(
    id: id,
    title: title,
    organizer: organizer,
    city: city,
    venue: venue,
    startDate: startDate,
    endDate: endDate,
    registrationDeadline: registrationDeadline,
    categories: categories,
    entryFee: entryFee,
    contactWhatsapp: contactWhatsapp,
    registrationUrl: registrationUrl,
    status: status ?? this.status,
    promoted: promoted ?? this.promoted,
    createdBy: createdBy,
    createdAt: createdAt,
    posterPath: posterPath ?? this.posterPath,
    reviewNote: clearReviewNote ? null : (reviewNote ?? this.reviewNote),
    approvedAt: clearApprovedAt ? null : (approvedAt ?? this.approvedAt),
    updatedAt: updatedAt ?? this.updatedAt,
    latitude: latitude,
    longitude: longitude,
    mapsUrl: mapsUrl,
  );
}

/// Kategori baku yang bisa dipilih. Kategori lain ditulis sendiri.
const competitionCategoryOptions = [
  'Tunggal putra',
  'Tunggal putri',
  'Ganda putra',
  'Ganda putri',
  'Ganda campuran',
  // Pasangannya boleh siapa saja.
  'Ganda bebas',
  'Beregu',
];

/// Panjang teks kategori yang diterima server.
const maxCategoriesLength = 1000;

/// Satu kategori yang dipertandingkan. Usia dan level boleh tidak dibatasi.
class CompetitionCategory {
  const CompetitionCategory(
    this.name, {
    this.minAge,
    this.maxAge,
    this.minLevel,
    this.maxLevel,
  });

  /// Kebalikan [text]. Yang di dalam kurung tetap jadi bagian nama kalau
  /// bukan usia atau level, misalnya "Ganda 40+ (biaya per pasangan)".
  factory CompetitionCategory.parse(String text) {
    final trimmed = text.trim();
    final name = trimmed.isEmpty
        ? ''
        : trimmed[0].toUpperCase() + trimmed.substring(1);
    final match = _withLimits.firstMatch(name);
    if (match == null) return CompetitionCategory(name);
    int? from, to;
    Level? low, high;
    for (final part in match[2]!.split(_dot)) {
      final age = _age.firstMatch(part);
      final level = _level.firstMatch(part);
      if (age != null) {
        from = int.parse(age[1]!);
        to = int.parse(age[2] ?? age[1]!);
      } else if (_upTo.firstMatch(part) case final m?) {
        to = int.parse(m[1]!);
      } else if (_andUp.firstMatch(part) case final m?) {
        from = int.parse(m[1]!);
      } else if (level != null) {
        low = Level.values.byName(level[1]!.toLowerCase());
        high = Level.values.byName((level[2] ?? level[1]!).toLowerCase());
      } else {
        return CompetitionCategory(name);
      }
    }
    return CompetitionCategory(
      match[1]!,
      minAge: from,
      maxAge: to,
      minLevel: low,
      maxLevel: high,
    );
  }

  static const _dot = ' · ';
  static final _withLimits = RegExp(r'^(.*\S)\s*\(([^()]+)\)$');
  static final _age = RegExp(r'^(\d{1,2})(?:–(\d{1,2}))? tahun$');
  static final _upTo = RegExp(r'^sampai (\d{1,2}) tahun$');
  static final _andUp = RegExp(r'^(\d{1,2}) tahun ke atas$');
  static final _level = RegExp(r'^level ([FEDCBAS])(?:–([FEDCBAS]))?$');

  final String name;

  /// Usia dalam tahun, termasuk batasnya. Null berarti tidak dibatasi.
  final int? minAge;
  final int? maxAge;

  /// Diisi berdua. Null berarti semua level.
  final Level? minLevel;
  final Level? maxLevel;

  /// "17–35 tahun · level D–C". Kosong untuk semua usia dan level.
  String get limits => [
    if (minAge != null && maxAge != null)
      minAge == maxAge ? '$minAge tahun' : '$minAge–$maxAge tahun'
    else if (maxAge != null)
      'sampai $maxAge tahun'
    else if (minAge != null)
      '$minAge tahun ke atas',
    if (minLevel != null && maxLevel != null)
      minLevel == maxLevel
          ? 'level ${minLevel!.label}'
          : 'level ${minLevel!.label}–${maxLevel!.label}',
  ].join(_dot);

  /// Yang disimpan: "Ganda putra (17–35 tahun · level D–C)".
  String get text => limits.isEmpty ? name : '$name ($limits)';

  @override
  String toString() => text;

  @override
  bool operator ==(Object other) =>
      other is CompetitionCategory &&
      other.text.toLowerCase() == text.toLowerCase();

  @override
  int get hashCode => text.toLowerCase().hashCode;
}

/// Semua kategori jadi satu teks, dipisah koma.
String joinCompetitionCategories(Iterable<CompetitionCategory> categories) =>
    categories.map((c) => c.text).join(', ');

/// Kebalikan [joinCompetitionCategories]. Lomba lama yang kategorinya ditulis
/// bebas ikut terbaca: "ganda putra umum, tunggal putra U-17".
List<CompetitionCategory> splitCompetitionCategories(String text) => [
  for (final part in text.split(','))
    if (part.trim().isNotEmpty) CompetitionCategory.parse(part),
];

/// Kategori baku tanpa batas usia dan level, diringkas per jenisnya: nama,
/// siapa saja, dan jumlah pemain per sisi. Null kalau ada yang dibatasi atau
/// ditulis sendiri; kategorinya ditulis satu per satu.
List<(String, String, int)>? groupCompetitionCategories(
  List<CompetitionCategory> categories,
) {
  if (categories.isEmpty ||
      categories.any(
        (c) =>
            c.limits.isNotEmpty || !competitionCategoryOptions.contains(c.name),
      )) {
    return null;
  }
  final kinds = <String, List<String>>{};
  for (final c in categories) {
    final [kind, ...who] = c.name.split(' ');
    kinds.putIfAbsent(kind, () => []).addAll(who);
  }
  return [
    for (final MapEntry(key: kind, value: who) in kinds.entries)
      (
        kind,
        switch (who.length == 2 ? who.join(' dan ') : who.join(', ')) {
          '' => '',
          final text => text[0].toUpperCase() + text.substring(1),
        },
        playersPerSide(kind)!,
      ),
  ];
}

/// Jumlah pemain di tiap sisi lapangan, dibaca dari nama kategorinya. Null
/// kalau namanya tidak menyebutkannya (misalnya "Veteran 40+").
int? playersPerSide(String event) {
  final name = event.toLowerCase();
  if (name.contains('ganda')) return 2;
  if (name.contains('tunggal')) return 1;
  if (name.contains('beregu')) return 3;
  return null;
}

/// Selisih hari kalender, bukan kelipatan 24 jam.
int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

String _daysLeft(int days) => switch (days) {
  0 => 'Hari ini',
  1 => 'Besok',
  _ => '$days hari lagi',
};

/// Kapan lombanya: "17 hari lagi", "Besok", "Sedang berlangsung".
String competitionCountdown(Competition c, DateTime now) {
  if (c.isFinished(now)) return 'Sudah selesai';
  final days = _daysBetween(now, c.startDate);
  return days < 0 ? 'Sedang berlangsung' : _daysLeft(days);
}

/// Sisa waktu mendaftar, misalnya "10 hari lagi". Hanya untuk pendaftaran
/// yang masih buka.
String registrationCountdown(Competition c, DateTime now) =>
    _daysLeft(_daysBetween(now, c.registrationDeadline));

/// Tahap mempromosikan lomba, urut. Lihat [promoStep].
const promoSteps = ['Diajukan', 'Ditinjau', 'Dibayar', 'Tayang'];

/// Tahap di [promoSteps] yang sedang dijalani lomba ini. Null kalau
/// pengajuannya berhenti: ditolak, dibatalkan, diturunkan, atau lewat batas
/// bayar.
int? promoStep(Competition c, DateTime now) => switch (c.status) {
  CompetitionStatus.menungguTinjauan => 1,
  CompetitionStatus.menungguBayar => c.isExpired(now) ? null : 2,
  CompetitionStatus.tayang => 3,
  CompetitionStatus.ditolak ||
  CompetitionStatus.dibatalkan ||
  CompetitionStatus.diturunkan => null,
};

/// Memeriksa urutan tanggal lomba. Null kalau masuk akal.
String? competitionDatesError(DateTime start, DateTime end, DateTime deadline) {
  if (end.isBefore(start)) {
    return 'Tanggal selesai tidak boleh sebelum tanggal mulai.';
  }
  if (deadline.isAfter(start)) {
    return 'Batas pendaftaran harus sebelum atau pada tanggal mulai.';
  }
  return null;
}

const _monthShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

/// "12 Des 2026", atau "12–14 Des 2026" untuk rentang.
String competitionDateRange(DateTime start, DateTime end) {
  String full(DateTime d) => '${d.day} ${_monthShort[d.month - 1]} ${d.year}';
  if (start.year == end.year && start.month == end.month) {
    return start.day == end.day ? full(start) : '${start.day}–${full(end)}';
  }
  return '${full(start)} – ${full(end)}';
}

/// Hari lombanya untuk tulisan besar: "18–19 Januari", atau "31 Okt–4 Nov"
/// kalau lintas bulan. [long]: nama bulannya selalu penuh.
String competitionDays(
  DateTime start,
  DateTime end, {
  bool year = false,
  bool long = false,
}) {
  final sameYear = start.year == end.year;
  final sameMonth = sameYear && start.month == end.month;
  String day(DateTime d, {required bool withYear}) {
    final names = sameMonth || long ? monthNames : _monthShort;
    return '${d.day} ${names[d.month - 1]}${withYear ? ' ${d.year}' : ''}';
  }

  final last = day(end, withYear: year || !sameYear);
  if (sameMonth) return start.day == end.day ? last : '${start.day}–$last';
  return '${day(start, withYear: !sameYear)}–$last';
}

/// "12 Des"
String shortDate(DateTime d) => '${d.day} ${_monthShort[d.month - 1]}';

/// "DES"
String monthAbbr(DateTime d) => _monthShort[d.month - 1].toUpperCase();

String _dateOnly(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

Map<String, Object?> competitionToJson(Competition c) => {
  'id': c.id,
  'title': c.title,
  'organizer': c.organizer,
  'city': c.city,
  'venue': c.venue,
  'startDate': _dateOnly(c.startDate),
  'endDate': _dateOnly(c.endDate),
  'registrationDeadline': _dateOnly(c.registrationDeadline),
  'categories': c.categories,
  'entryFee': c.entryFee,
  'contactWhatsapp': c.contactWhatsapp,
  'registrationUrl': c.registrationUrl,
  'status': c.status.db,
  'promoted': c.promoted,
  'createdBy': c.createdBy,
  'createdAt': c.createdAt.toIso8601String(),
  'posterPath': c.posterPath,
  'reviewNote': c.reviewNote,
  'approvedAt': c.approvedAt?.toIso8601String(),
  'updatedAt': c.updatedAt?.toIso8601String(),
  'latitude': c.latitude,
  'longitude': c.longitude,
  'mapsUrl': c.mapsUrl,
};

Competition competitionFromJson(Object? json) {
  final m = json! as Map<String, Object?>;
  return Competition(
    id: m['id']! as String,
    title: m['title']! as String,
    organizer: m['organizer']! as String,
    city: m['city']! as String,
    venue: m['venue']! as String,
    startDate: DateTime.parse(m['startDate']! as String),
    endDate: DateTime.parse(m['endDate']! as String),
    registrationDeadline: DateTime.parse(m['registrationDeadline']! as String),
    categories: m['categories']! as String,
    entryFee: m['entryFee']! as int,
    contactWhatsapp: m['contactWhatsapp']! as String,
    registrationUrl: m['registrationUrl'] as String?,
    status: CompetitionStatus.fromDb(m['status']! as String),
    promoted: (m['promoted'] as bool?) ?? false,
    createdBy: m['createdBy']! as String,
    createdAt: DateTime.parse(m['createdAt']! as String),
    posterPath: m['posterPath'] as String?,
    reviewNote: m['reviewNote'] as String?,
    approvedAt: m['approvedAt'] == null
        ? null
        : DateTime.parse(m['approvedAt']! as String),
    updatedAt: m['updatedAt'] == null
        ? null
        : DateTime.parse(m['updatedAt']! as String),
    latitude: (m['latitude'] as num?)?.toDouble(),
    longitude: (m['longitude'] as num?)?.toDouble(),
    mapsUrl: m['mapsUrl'] as String?,
  );
}

/// Baris tabel `competitions` di Supabase.
Competition competitionFromRow(Map<String, dynamic> r) => Competition(
  id: r['id'] as String,
  title: r['title'] as String,
  organizer: r['organizer'] as String,
  city: r['city'] as String,
  venue: r['venue'] as String,
  startDate: DateTime.parse(r['start_date'] as String),
  endDate: DateTime.parse(r['end_date'] as String),
  registrationDeadline: DateTime.parse(r['registration_deadline'] as String),
  categories: r['categories'] as String,
  entryFee: r['entry_fee'] as int,
  contactWhatsapp: r['contact_whatsapp'] as String,
  registrationUrl: r['registration_url'] as String?,
  status: CompetitionStatus.fromDb(r['status'] as String),
  promoted: (r['promoted'] as bool?) ?? false,
  createdBy: (r['created_by'] as String?) ?? '',
  createdAt: DateTime.parse(r['created_at'] as String),
  posterPath: r['poster_url'] as String?,
  reviewNote: r['review_note'] as String?,
  updatedAt: r['updated_at'] == null
      ? null
      : DateTime.parse(r['updated_at'] as String).toLocal(),
  approvedAt: r['approved_at'] == null
      ? null
      : DateTime.parse(r['approved_at'] as String).toLocal(),
  latitude: (r['latitude'] as num?)?.toDouble(),
  longitude: (r['longitude'] as num?)?.toDouble(),
  mapsUrl: r['maps_url'] as String?,
);

/// Kolom yang boleh dikirim app. `promoted`, `created_by`, dan `created_at`
/// diisi server.
Map<String, Object?> competitionToRow(Competition c) => {
  'title': c.title,
  'organizer': c.organizer,
  'city': c.city,
  'venue': c.venue,
  'start_date': _dateOnly(c.startDate),
  'end_date': _dateOnly(c.endDate),
  'registration_deadline': _dateOnly(c.registrationDeadline),
  'categories': c.categories,
  'entry_fee': c.entryFee,
  'contact_whatsapp': c.contactWhatsapp,
  'registration_url': c.registrationUrl,
  'status': c.status.db,
  'latitude': c.latitude,
  'longitude': c.longitude,
  'maps_url': c.mapsUrl,
  // Poster yang belum terunggah tidak dikirim.
  if (c.posterPath == null || c.posterPath!.startsWith('https://'))
    'poster_url': c.posterPath,
};
