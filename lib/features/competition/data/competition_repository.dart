import '../../../core/data/local_store.dart';
import 'competition_models.dart';

/// Sumber Info Lomba. Mode lokal menyimpan di perangkat; dengan Supabase
/// memakai tabel `competitions` (RLS menentukan baris yang terlihat).
abstract interface class CompetitionRepository {
  Future<List<Competition>> fetchAll();

  /// Menyimpan lomba baru (id kosong) atau perubahan.
  Future<Competition> save(Competition competition);

  /// Dipanggil setelah pembayaran berhasil. Mode lokal (demo) menayangkan
  /// lomba sendiri; Supabase hanya membaca ulang karena server yang
  /// menayangkannya setelah notifikasi Midtrans.
  Future<Competition?> confirmPaid(String id);

  /// Admin menyetujui (lanjut bayar) atau menolak dengan alasan.
  Future<void> review(String id, {required bool approve, String? reason});

  /// Penyelenggara membatalkan pengajuannya.
  Future<void> cancel(String id);

  /// Pembuatnya atau admin menghapus lomba ini untuk selamanya.
  Future<void> delete(String id);
}

class LocalCompetitionRepository implements CompetitionRepository {
  LocalCompetitionRepository(this.store, this.now);

  final LocalStore store;
  final DateTime Function() now;

  List<Competition> _read() {
    final raw = store.read(CacheKeys.competitions);
    if (raw == null) {
      final seed = seedCompetitions(now());
      _write(seed);
      return seed;
    }
    return readCached<List<Competition>>(
      store,
      CacheKeys.competitions,
      (json) => [for (final c in json! as List) competitionFromJson(c)],
      seedCompetitions(now()),
    );
  }

  void _write(List<Competition> list) => writeCached(
    store,
    CacheKeys.competitions,
    [for (final c in list) competitionToJson(c)],
  );

  /// Membuang lomba milik [account] saat akunnya dihapus.
  void forget(String account) => _write([
    for (final c in _read())
      if (c.createdBy != account) c,
  ]);

  @override
  Future<List<Competition>> fetchAll() async {
    // Riwayat yang sudah lewat 30 hari dibuang, seperti di server.
    final at = now();
    final all = _read();
    final kept = [
      for (final c in all)
        if (c.removeAt(at)?.isAfter(at) ?? true) c,
    ];
    if (kept.length != all.length) _write(kept);
    return kept;
  }

  @override
  Future<void> delete(String id) async => _write([
    for (final c in _read())
      if (c.id != id) c,
  ]);

  @override
  Future<Competition> save(Competition c) async {
    final list = _read();
    final entry = c.id.isEmpty
        ? Competition(
            id: 'l-${maxIdSeq(list.map((x) => x.id)) + 1}',
            title: c.title,
            organizer: c.organizer,
            city: c.city,
            venue: c.venue,
            startDate: c.startDate,
            endDate: c.endDate,
            registrationDeadline: c.registrationDeadline,
            categories: c.categories,
            entryFee: c.entryFee,
            contactWhatsapp: c.contactWhatsapp,
            registrationUrl: c.registrationUrl,
            status: c.status,
            promoted: c.promoted,
            createdBy: c.createdBy,
            createdAt: c.createdAt,
            posterPath: c.posterPath,
            reviewNote: c.reviewNote,
            approvedAt: c.approvedAt,
            latitude: c.latitude,
            longitude: c.longitude,
            mapsUrl: c.mapsUrl,
          )
        : c;
    final saved = entry.copyWith(updatedAt: now());
    final exists = list.any((x) => x.id == saved.id);
    _write(
      exists
          ? [for (final x in list) x.id == saved.id ? saved : x]
          : [saved, ...list],
    );
    return saved;
  }

  @override
  Future<void> review(
    String id, {
    required bool approve,
    String? reason,
  }) async {
    final found = _read().where((c) => c.id == id).firstOrNull;
    if (found == null || found.status != CompetitionStatus.menungguTinjauan) {
      throw StateError('Lomba ini tidak sedang menunggu tinjauan.');
    }
    await save(
      approve
          ? found.copyWith(
              status: CompetitionStatus.menungguBayar,
              approvedAt: now(),
              clearReviewNote: true,
            )
          : found.copyWith(
              status: CompetitionStatus.ditolak,
              reviewNote: reason?.trim(),
              clearApprovedAt: true,
            ),
    );
  }

  @override
  Future<void> cancel(String id) async {
    final found = _read().where((c) => c.id == id).firstOrNull;
    if (found == null) return;
    await save(found.copyWith(status: CompetitionStatus.dibatalkan));
  }

  @override
  Future<Competition?> confirmPaid(String id) async {
    final list = _read();
    final found = list.where((c) => c.id == id).firstOrNull;
    if (found == null) return null;
    return save(
      found.copyWith(status: CompetitionStatus.tayang, promoted: true),
    );
  }
}

/// Lomba contoh untuk mode lokal. Nama lomba, penyelenggara, GOR, dan nomor
/// di sini fiktif. Tanggal dihitung dari [now] supaya tetap akan datang.
List<Competition> seedCompetitions(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime d(int days) => today.add(Duration(days: days));
  return [
    Competition(
      id: 'l-1',
      title: 'Gesit Open Antar-PB',
      organizer: 'Panitia Gesit Open',
      city: 'Surabaya',
      venue: 'GOR Gesit Arena, Sukolilo',
      startDate: d(18),
      endDate: d(19),
      registrationDeadline: d(11),
      categories:
          'Ganda putra (level D–C), Ganda campuran (level D–C), '
          'Tunggal putra (sampai 17 tahun)',
      entryFee: 150000,
      contactWhatsapp: '6282155550303',
      status: CompetitionStatus.tayang,
      promoted: true,
      createdBy: 'contoh',
      createdAt: d(-6),
    ),
    Competition(
      id: 'l-2',
      title: 'Kejuaraan Pelajar Rungkut',
      organizer: 'Komunitas Rungkut Smash',
      city: 'Surabaya',
      venue: 'GOR Rungkut Sejahtera',
      startDate: d(32),
      endDate: d(33),
      registrationDeadline: d(25),
      categories:
          'Tunggal putra (13–15 tahun), Tunggal putri (13–15 tahun), '
          'Tunggal putra (16–18 tahun), Tunggal putri (16–18 tahun)',
      entryFee: 75000,
      contactWhatsapp: '6282155550404',
      status: CompetitionStatus.tayang,
      createdBy: 'contoh',
      createdAt: d(-4),
    ),
    Competition(
      id: 'l-3',
      title: 'Fun Match Ganda Veteran 40+',
      organizer: 'PB Kenari Muda',
      city: 'Sidoarjo',
      venue: 'GOR Kenari, Waru',
      startDate: d(45),
      endDate: d(45),
      registrationDeadline: d(38),
      categories:
          'Ganda putra (40 tahun ke atas), Ganda campuran (40 tahun ke atas)',
      entryFee: 100000,
      contactWhatsapp: '6282155550505',
      status: CompetitionStatus.tayang,
      promoted: true,
      createdBy: 'contoh',
      createdAt: d(-2),
    ),
    Competition(
      id: 'l-4',
      title: 'Turnamen Akhir Pekan Mulyorejo',
      organizer: 'Panitia Mulyorejo Cup',
      city: 'Surabaya',
      venue: 'GOR Mulyorejo Indah',
      startDate: d(-20),
      endDate: d(-19),
      registrationDeadline: d(-27),
      categories: 'Ganda putra umum',
      entryFee: 120000,
      contactWhatsapp: '6282155550606',
      status: CompetitionStatus.tayang,
      createdBy: 'contoh',
      createdAt: d(-40),
    ),
  ];
}
