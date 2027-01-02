import 'dart:math' show min;

import '../../pb/data/pb_models.dart';

const monthNames = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

/// "Rabu, 18 November 2026". Tahunnya selalu disebut, supaya jelas juga di
/// sekitar pergantian tahun.
String formatFullDate(DateTime d) =>
    '${dayNames[d.weekday]}, ${d.day} ${monthNames[d.month - 1]} ${d.year}';

/// "18 November 2026"
String formatLongDate(DateTime d) =>
    '${d.day} ${monthNames[d.month - 1]} ${d.year}';

/// "27 Des", untuk angka pendek yang keterangannya ada di dekatnya.
String formatDayMonth(DateTime d) =>
    '${d.day} ${monthNames[d.month - 1].substring(0, 3)}';

/// "latihan 27 Desember 2026", untuk menyebut satu sesi di tengah kalimat.
String sessionShort(SessionEvent e) {
  final what = e.title.toLowerCase().startsWith('latihan')
      ? 'latihan'
      : e.title;
  return '$what ${formatLongDate(e.start)}';
}

/// Kehadiran dicatat mulai hari sesinya. Sebelum itu belum ada yang datang,
/// dan menyimpannya langsung menerbitkan tagihan.
bool attendanceOpen(SessionEvent e, DateTime now) =>
    e.attendanceSaved || calendarDays(now, e.start) <= 0;

/// Tulisan tombol menuju halaman kehadiran.
String attendanceAction(SessionEvent e, DateTime now) => e.attendanceSaved
    ? 'Ubah kehadiran'
    : attendanceOpen(e, now)
    ? 'Catat kehadiran'
    : 'Atur yang ikut';

/// Halaman di balik [attendanceAction].
String attendancePath(SessionEvent e, DateTime now) =>
    attendanceOpen(e, now) ? '/sesi/${e.id}/kehadiran' : '/sesi/${e.id}/ikut';

/// Selisih minggu antara [now] dan [start]: 0 minggu ini, -1 minggu lalu.
/// Minggu dimulai hari Senin.
int sessionWeek(DateTime start, DateTime now) {
  final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
  return (calendarDays(monday, start) / 7).floor();
}

/// Sudah ada sesi bernama sama yang jamnya bertabrakan.
bool sessionExists(
  List<SessionEvent> events, {
  required String title,
  required DateTime start,
  required int minutes,
  Set<String> except = const {},
}) {
  final end = start.add(Duration(minutes: minutes));
  final name = title.trim().toLowerCase();
  return events.any(
    (e) =>
        !except.contains(e.id) &&
        e.title.trim().toLowerCase() == name &&
        e.start.isBefore(end) &&
        e.end.isAfter(start),
  );
}

/// Selisih tanggal, tanpa melihat jamnya: dari Senin malam ke Selasa pagi
/// sudah 1 hari.
int calendarDays(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// Inisial dua huruf dari nama orang.
String initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    final p = parts.first;
    return p.substring(0, p.length < 2 ? p.length : 2).toUpperCase();
  }
  return (parts.first[0] + parts.elementAt(1)[0]).toUpperCase();
}

/// Mengubah nomor lokal "0812 3456 7890" menjadi "6281234567890" untuk wa.me.
/// Mengembalikan null kalau bukan nomor ponsel Indonesia yang masuk akal.
String? normalizeWhatsapp(String input) {
  var digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('0')) digits = '62${digits.substring(1)}';
  if (digits.startsWith('8')) digits = '62$digits';
  if (!digits.startsWith('628')) return null;
  if (digits.length < 11 || digits.length > 15) return null;
  return digits;
}

/// "6281234567890" menjadi "0812 3456 7890".
String displayWhatsapp(String normalized) {
  final local = normalized.startsWith('62')
      ? '0${normalized.substring(2)}'
      : normalized;
  final buffer = StringBuffer();
  for (var i = 0; i < local.length; i++) {
    if (i > 0 && i % 4 == 0) buffer.write(' ');
    buffer.write(local[i]);
  }
  return buffer.toString();
}

class Member {
  const Member({
    required this.id,
    required this.name,
    required this.type,
    this.level,
    this.whatsapp,
    this.photoPath,
    this.account,
  });

  final String id;
  final String name;
  final MemberType type;
  final Level? level;

  /// Akun pemain yang tertaut lewat permintaan gabung (email di mode lokal,
  /// id Supabase Auth di server). Null untuk member yang hanya dicatat.
  final String? account;

  /// Nomor ternormalisasi (62...), kalau diisi.
  final String? whatsapp;

  /// Path foto member di perangkat, kalau diisi.
  final String? photoPath;

  String get initials => initialsOf(name);
  String get typeShort => type == MemberType.tetap ? 'Tetap' : 'Insidental';

  Member copyWith({
    String? name,
    MemberType? type,
    Level? level,
    bool clearLevel = false,
    String? whatsapp,
    bool clearWhatsapp = false,
    String? photoPath,
    bool clearPhoto = false,
    String? account,
    bool clearAccount = false,
  }) => Member(
    id: id,
    name: name ?? this.name,
    type: type ?? this.type,
    level: clearLevel ? null : (level ?? this.level),
    whatsapp: clearWhatsapp ? null : (whatsapp ?? this.whatsapp),
    photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
    account: clearAccount ? null : (account ?? this.account),
  );
}

/// Jawaban member atas undangan sesi.
enum Rsvp {
  ikut('Ikut'),
  tidak('Tidak ikut'),

  /// Mau ikut tapi kuota sesi penuh: menunggu ada yang batal.
  tunggu('Daftar tunggu');

  const Rsvp(this.label);
  final String label;
}

enum ProofStatus { menunggu, disetujui, ditolak }

/// Foto bukti transfer yang dikirim member untuk satu iuran.
class PaymentProof {
  const PaymentProof({
    required this.path,
    required this.sentAt,
    this.status = ProofStatus.menunggu,
    this.reason,
  });

  /// Path berkas di perangkat. Nanti diganti URL Supabase Storage.
  final String path;
  final DateTime sentAt;
  final ProofStatus status;

  /// Alasan penolakan dari pengurus, supaya member tahu apa yang diperbaiki.
  final String? reason;

  /// Nama berkasnya tanpa folder. Satu transfer untuk beberapa sesi disimpan
  /// dengan nama yang sama di folder tiap sesi.
  String get fileName => path.split(RegExp(r'[/\\]')).last;

  PaymentProof copyWith({ProofStatus? status, String? reason}) => PaymentProof(
    path: path,
    sentAt: sentAt,
    status: status ?? this.status,
    reason: reason,
  );
}

/// Membagi [received] rupiah ke beberapa iuran yang dibayar dengan satu
/// transfer, sesuai sisa tagihannya ([owed]). Kekurangannya ikut terbagi, jadi
/// selama uangnya belum cukup tidak ada iuran yang lunas duluan.
List<int> splitReceived(List<int> owed, int received) {
  final total = owed.fold(0, (sum, o) => sum + o);
  final short = total - received;
  if (short <= 0) return [...owed];
  // Dicoba dari pecahan yang enak dibaca.
  for (final step in const [1000, 500, 100, 1]) {
    final shares = short % step == 0 ? _shares(owed, total, short, step) : null;
    if (shares != null) {
      return [for (final (i, o) in owed.indexed) o - shares[i]];
    }
  }
  // Kurangnya hanya beberapa rupiah: tidak cukup dibagi ke semua sesi.
  var left = received;
  return [
    for (final o in owed)
      () {
        final part = left < o ? left : o;
        left -= part;
        return part;
      }(),
  ];
}

/// Pembagian [short] per kelipatan [step], minimal satu [step] tiap iuran.
/// Null kalau tidak bisa.
List<int>? _shares(List<int> owed, int total, int short, int step) {
  if (owed.any((o) => o < step)) return null;
  final out = [
    for (final o in owed) (short * o ~/ total ~/ step * step).clamp(step, o),
  ];
  var left = short - out.fold(0, (sum, x) => sum + x);
  while (left != 0) {
    final before = left;
    for (var i = 0; i < out.length && left != 0; i++) {
      if (left > 0 && out[i] + step <= owed[i]) {
        out[i] += step;
        left -= step;
      } else if (left < 0 && out[i] > step) {
        out[i] -= step;
        left += step;
      }
    }
    if (left == before) return null;
  }
  return out;
}

/// Cara bayar yang dipilih saat menandai lunas.
enum PayMethod { tunai, transfer }

/// Iuran satu member untuk satu sesi.
class Due {
  const Due({
    required this.amount,
    this.paid = false,
    this.transferred = false,
    this.received = 0,
    this.partProofs = const [],
    this.receivedAt,
    this.proof,
    this.refund,
    this.paidAt,
    this.cancelledAt,
    this.remindedAt,
    this.remindNextAt,
    this.remindEveryDays,
    this.billedAt,
  });

  final int amount;
  final bool paid;

  /// Lunas lewat transfer tapi tanpa foto bukti, misalnya disalin dari buku
  /// catatan. Selalu false selama belum lunas.
  final bool transferred;

  /// Uang yang sudah masuk selama iurannya belum lunas, misalnya Rp40.000 dari
  /// Rp60.000. Diisi pengurus saat mengecek bukti yang nominalnya kurang.
  final int received;

  /// Bukti yang uangnya sudah dihitung di [received]. Bukti berikutnya
  /// ditambahkan, bukan menggantikan.
  final List<String> partProofs;

  /// Kapan [received] terakhir dicatat.
  final DateTime? receivedAt;

  /// Yang masih harus dibayar.
  int get remaining => paid || received >= amount ? 0 : amount - received;

  /// Uang iuran ini yang sudah di tangan pengurus.
  int get moneyIn => paid ? amount : received;

  /// Sudah dibayar sebagian dan masih menunggu sisanya.
  bool get isShort => billable && !paid && !awaitingCheck && received > 0;

  /// Semua foto bukti, dari yang paling lama.
  List<String> get proofPaths => [...partProofs, ?proof?.path];

  /// Terakhir kali pengurus mengingatkan iuran ini (notifikasi di app atau
  /// WhatsApp). Null kalau belum pernah.
  final DateTime? remindedAt;

  /// Kapan pengingat otomatis berikutnya dikirim. Null kalau tidak diatur.
  /// Server yang mengirim lalu memajukan waktunya, jadi tetap jalan walau app
  /// pengurus tertutup.
  final DateTime? remindNextAt;

  /// Diulang tiap berapa hari. Null berarti sekali saja.
  final int? remindEveryDays;

  /// Kapan tagihannya dibuat. Null untuk tagihan lama yang waktunya belum
  /// dicatat.
  final DateTime? billedAt;

  /// Pengingat otomatis masih berguna: tagihannya berlaku dan belum lunas.
  /// Selama bukti transfer menunggu dicek jadwalnya tetap disimpan.
  bool get canSchedule => billable && !paid;

  /// Belum ada uang, bukti, atau pembatalan sama sekali.
  bool get untouched =>
      !paid &&
      received == 0 &&
      proof == null &&
      refund == null &&
      cancelledAt == null;

  /// Jeda minimal sebelum iuran yang sama diingatkan lagi.
  static const remindCooldown = Duration(hours: 24);

  /// Boleh diingatkan: belum lunas, belum mengirim bukti, bukan milik member
  /// yang sudah batal.
  bool get remindable => billable && !paid && !awaitingCheck;

  /// Baru diingatkan kurang dari [remindCooldown] yang lalu.
  bool remindedRecently(DateTime now) =>
      remindedAt != null && now.difference(remindedAt!) < remindCooldown;

  /// Kapan boleh diingatkan lagi. Null kalau belum pernah diingatkan.
  DateTime? get remindAgainAt => remindedAt?.add(remindCooldown);

  /// Bukti transfer terakhir, kalau member mengirimnya.
  final PaymentProof? proof;

  /// Pengembalian uang setelah member batal ikut padahal sudah bayar.
  final Refund? refund;

  /// Kapan ditandai lunas, untuk riwayat pembayaran (K9f).
  final DateTime? paidAt;

  /// Diisi kalau member batal ikut saat bukti transfernya belum dicek. Uang
  /// mungkin sudah terkirim, jadi catatannya disimpan sampai pengurus memeriksa.
  final DateTime? cancelledAt;

  /// Nominalnya Rp0, jadi tidak ada yang perlu dibayar. Catatannya disimpan
  /// supaya pengurus masih bisa mengisi nominalnya.
  bool get free =>
      amount == 0 && !paid && refund == null && cancelledAt == null;

  /// Masih dihitung sebagai iuran: ada nominalnya, tidak sedang dikembalikan,
  /// dan bukan tagihan belum lunas milik member yang sudah batal.
  bool get billable =>
      refund == null && (paid || (cancelledAt == null && amount > 0));

  /// Lunas lewat transfer: ada bukti yang disetujui, atau dicatat begitu oleh
  /// pengurus. Selain itu berarti tunai.
  bool get paidByTransfer =>
      paid &&
      (transferred ||
          proof?.status == ProofStatus.disetujui ||
          received > 0 && received >= amount);

  /// Bukti sudah dikirim dan menunggu dicek pengurus.
  bool get awaitingCheck =>
      !paid && refund == null && proof?.status == ProofStatus.menunggu;

  /// Bukti dicek dan yang masuk baru [money] rupiah: uangnya dicatat, fotonya
  /// disimpan, dan sisanya masih ditagih.
  Due withPartial(int money, DateTime at) => copyWith(
    received: received + money,
    partProofs: proofPaths,
    receivedAt: at,
    clearProof: true,
  );

  /// Mengubah nominal. Kalau uang yang sudah masuk ternyata cukup, iurannya
  /// langsung lunas.
  Due withAmount(int amount, DateTime now) {
    // Yang tadinya Rp0 baru ditagih sekarang.
    final next = copyWith(
      amount: amount,
      billedAt: this.amount == 0 && amount > 0 ? now : null,
    );
    return !paid && refund == null && received > 0 && received >= amount
        ? next.copyWith(paid: true, paidAt: now)
        : next;
  }

  Due copyWith({
    int? amount,
    bool? paid,
    bool? transferred,
    int? received,
    List<String>? partProofs,
    DateTime? receivedAt,
    PaymentProof? proof,
    bool clearProof = false,
    Refund? refund,
    bool clearRefund = false,
    DateTime? paidAt,
    bool clearPaidAt = false,
    DateTime? cancelledAt,
    bool clearCancelledAt = false,
    DateTime? remindedAt,
    DateTime? billedAt,
  }) => Due(
    amount: amount ?? this.amount,
    paid: paid ?? this.paid,
    transferred: (paid ?? this.paid) && (transferred ?? this.transferred),
    received: received ?? this.received,
    partProofs: partProofs ?? this.partProofs,
    receivedAt: receivedAt ?? this.receivedAt,
    proof: clearProof ? null : (proof ?? this.proof),
    refund: clearRefund ? null : (refund ?? this.refund),
    paidAt: clearPaidAt ? null : (paidAt ?? this.paidAt),
    cancelledAt: clearCancelledAt ? null : (cancelledAt ?? this.cancelledAt),
    remindedAt: remindedAt ?? this.remindedAt,
    billedAt: billedAt ?? this.billedAt,
  ).withReminder(remindNextAt, remindEveryDays);

  /// Mengatur pengingat otomatis mulai [at], diulang tiap [everyDays] hari
  /// (null berarti sekali). [at] null mematikannya. Tagihan yang sudah beres
  /// tidak pernah punya jadwal.
  Due withReminder(DateTime? at, [int? everyDays]) {
    final next = canSchedule ? at : null;
    return Due(
      amount: amount,
      paid: paid,
      transferred: transferred,
      received: received,
      partProofs: partProofs,
      receivedAt: receivedAt,
      proof: proof,
      refund: refund,
      paidAt: paidAt,
      cancelledAt: cancelledAt,
      remindedAt: remindedAt,
      remindNextAt: next,
      remindEveryDays: next == null ? null : everyDays,
      billedAt: billedAt,
    );
  }
}

/// Status pengembalian uang (K24 Pembatalan dan pengembalian).
enum RefundStatus {
  /// Pengurus perlu mentransfer balik, lalu menandainya.
  perlu,

  /// Member batal mendadak dan mengajukan pengembalian; menunggu pengurus.
  diajukan,

  /// Batal mendadak tanpa pengajuan, atau pengajuannya ditolak.
  tidakKembali,

  /// Uang sudah ditransfer balik.
  selesai,
}

class Refund {
  const Refund({
    required this.status,
    required this.cancelledAt,
    this.reason,
    this.requested = false,
    this.rejected = false,
    this.doneAt,
  });

  final RefundStatus status;
  final DateTime cancelledAt;

  /// Alasan dari member saat mengajukan (sakit, keperluan mendadak, ...).
  final String? reason;

  /// Lewat pengajuan member (batal kurang dari batas waktu).
  final bool requested;

  /// Pengajuan ditolak pengurus.
  final bool rejected;
  final DateTime? doneAt;

  /// Uangnya masih menunggu pengurus.
  bool get pending =>
      status == RefundStatus.perlu || status == RefundStatus.diajukan;

  Refund copyWith({
    RefundStatus? status,
    String? reason,
    bool? requested,
    bool? rejected,
    DateTime? doneAt,
  }) => Refund(
    status: status ?? this.status,
    cancelledAt: cancelledAt,
    reason: reason ?? this.reason,
    requested: requested ?? this.requested,
    rejected: rejected ?? this.rejected,
    doneAt: doneAt ?? this.doneAt,
  );
}

/// Kapan dan bagaimana iuran dibayar (K22 Sistem iuran).
enum DuesTiming {
  sebelum('Bayar sebelum main', 'Harga tetap, ditagih setelah menjawab ikut.'),
  setelahTetap('Bayar setelah main', 'Harga tetap, ditagih ke yang hadir.'),
  perOrang(
    'Dihitung dari pemakaian',
    'Dari match, shuttlecock, atau lapangannya.',
  );

  const DuesTiming(this.label, this.hint);
  final String label;
  final String hint;
}

/// Cara mencatat pemakaian untuk iuran per orang (K22b).
enum UsageMode {
  perOrang('Per orang'),
  perMatch('Per match');

  const UsageMode(this.label);
  final String label;
}

/// Aturan iuran satu PB.
class DuesSystem {
  const DuesSystem({
    this.timing = DuesTiming.sebelum,
    this.cancelHours = 24,
    this.payFirst = false,
    this.payDays = 3,
    this.remindUnpaid = true,
    this.autoBill = true,
    this.usageMode = UsageMode.perOrang,
    this.matchPrice = 10000,
    this.shuttlePrice = 4000,
    this.courtPrice = 100000,
    this.courtCapacity = 8,
    this.minCourts = 1,
    this.maxCourts = 2,
  });

  final DuesTiming timing;

  /// Batal paling lambat sekian jam sebelum sesi supaya uang kembali.
  final int cancelHours;

  /// Sebelum main: member baru tercatat ikut setelah mengirim bukti bayar.
  final bool payFirst;

  /// [payFirst] hanya berlaku kalau iurannya memang dibayar sebelum main.
  bool get asksPaymentFirst => payFirst && timing == DuesTiming.sebelum;

  /// Setelah main: batas bayarnya sekian hari setelah sesi.
  final int payDays;

  /// Pilihan [payDays] di Sistem iuran.
  static const payDayChoices = [1, 3, 7];

  /// Pengingat otomatis H-1 (sebelum main) atau H+1 (setelah main).
  final bool remindUnpaid;

  /// Setelah main harga tetap: tagihan terkirim otomatis saat kehadiran disimpan.
  final bool autoBill;
  final UsageMode usageMode;
  final int matchPrice;
  final int shuttlePrice;
  final int courtPrice;
  final int courtCapacity;
  final int minCourts;
  final int maxCourts;

  bool get afterPlay => timing != DuesTiming.sebelum;

  int billFor(Usage u) => u.matches * matchPrice + u.shuttles * shuttlePrice;

  /// Kisaran biaya lapangan per orang yang dilihat pemain (P8k): paling
  /// murah saat lapangan penuh, paling mahal saat lapangan tambahan baru
  /// terisi satu orang.
  (int, int) get courtShareRange {
    final low = courtPrice ~/ courtCapacity;
    if (maxCourts <= minCourts) return (low, low);
    final high =
        courtPrice * maxCourts ~/ (courtCapacity * (maxCourts - 1) + 1);
    return (low, high);
  }

  /// Batas bayar iuran [due] untuk [event]. Yang dibayar sebelum main
  /// batasnya saat sesi mulai; setelah main, [payDays] hari setelah sesi.
  ///
  /// Tagihan yang baru dibuat setelah sesinya mulai dihitung sejak dibuat,
  /// supaya orang tidak langsung telat saat pertama melihatnya.
  ///
  /// Server menghitungnya sendiri untuk notifikasi (`due_deadline` di
  /// 20261224100000_batas_bayar.sql), jadi ubah bersamaan.
  PayDeadline deadlineOf(SessionEvent event, Due due) {
    final billed = due.billedAt;
    final billedLate = billed != null && billed.isAfter(event.start);
    if (!afterPlay && !billedLate) return PayDeadline.at(event.start);
    final from = billedLate ? billed : event.start;
    return PayDeadline(DateTime(from.year, from.month, from.day + payDays));
  }

  DuesSystem copyWith({
    DuesTiming? timing,
    int? cancelHours,
    bool? payFirst,
    int? payDays,
    bool? remindUnpaid,
    bool? autoBill,
    UsageMode? usageMode,
    int? matchPrice,
    int? shuttlePrice,
    int? courtPrice,
    int? courtCapacity,
    int? minCourts,
    int? maxCourts,
  }) => DuesSystem(
    timing: timing ?? this.timing,
    cancelHours: cancelHours ?? this.cancelHours,
    payFirst: payFirst ?? this.payFirst,
    payDays: payDays ?? this.payDays,
    remindUnpaid: remindUnpaid ?? this.remindUnpaid,
    autoBill: autoBill ?? this.autoBill,
    usageMode: usageMode ?? this.usageMode,
    matchPrice: matchPrice ?? this.matchPrice,
    shuttlePrice: shuttlePrice ?? this.shuttlePrice,
    courtPrice: courtPrice ?? this.courtPrice,
    courtCapacity: courtCapacity ?? this.courtCapacity,
    minCourts: minCourts ?? this.minCourts,
    maxCourts: maxCourts ?? this.maxCourts,
  );
}

/// Batas bayar satu iuran.
class PayDeadline {
  /// Boleh dibayar sampai [day] habis.
  const PayDeadline(this.day) : start = null;

  /// Harus dibayar sebelum sesinya mulai.
  PayDeadline.at(DateTime this.start)
    : day = DateTime(start.year, start.month, start.day);

  /// Tanggalnya, pukul 00.00.
  final DateTime day;
  final DateTime? start;

  /// Mulai saat ini dihitung telat.
  DateTime get lateFrom => start ?? DateTime(day.year, day.month, day.day + 1);

  /// Sudah telat berapa hari. Null kalau belum lewat, 0 kalau baru lewat hari
  /// ini.
  int? lateDays(DateTime now) =>
      lateFrom.isAfter(now) ? null : calendarDays(day, now);

  /// "Jumat, 11 Desember 2026", dengan jam mulainya kalau dibayar sebelum
  /// main.
  String get label => switch (start) {
    final start? => '${formatFullDate(day)}, ${SessionEvent.hmOf(start)}',
    null => formatFullDate(day),
  };
}

/// Telat paling lama di antara [deadlines], lihat [PayDeadline.lateDays].
int? longestLate(Iterable<PayDeadline> deadlines, DateTime now) {
  int? longest;
  for (final d in deadlines) {
    final days = d.lateDays(now);
    if (days != null && days > (longest ?? -1)) longest = days;
  }
  return longest;
}

/// Seberapa lewat batas bayarnya. Menentukan warna kartu tagihan.
enum DueStage {
  onTime,
  late,

  /// Telat seminggu atau lebih.
  veryLate;

  static DueStage of(int? lateDays) => switch (lateDays) {
    null => onTime,
    < 7 => late,
    _ => veryLate,
  };
}

/// "Telat 3 hari", dengan spasi yang tidak terpisah baris. [several]: yang
/// paling lama di antara beberapa iuran.
String lateTitle(int days, {bool several = false}) => switch (days) {
  0 => 'Lewat batas bayar',
  _ => '${several ? 'Paling lama telat' : 'Telat'}\u00A0$days\u00A0hari',
};

/// Seperti [lateTitle], untuk menyambung kalimat: "belum dibayar, telat 3
/// hari".
String lateText(int days, {bool several = false}) {
  if (days == 0) return 'sudah lewat batasnya';
  final title = lateTitle(days, several: several);
  return title[0].toLowerCase() + title.substring(1);
}

extension DuesSystemLabel on DuesSystem {
  /// Ringkasan satu baris untuk menu Akun pengurus.
  String summary(int fee) => switch (timing) {
    DuesTiming.sebelum => 'Sebelum main, ${_rp(fee)}',
    DuesTiming.setelahTetap => 'Setelah main, ${_rp(fee)}',
    DuesTiming.perOrang =>
      'Dari pemakaian, ${_rp(matchPrice)} per match dan '
          '${_rp(shuttlePrice)} per shuttlecock',
  };

  /// Penjelasan cara bayar untuk pemain (bagian "Cara bayar").
  String explain(int fee) => switch (timing) {
    DuesTiming.sebelum =>
      '${_rp(fee)} per sesi. Batal ≥$cancelHours jam sebelumnya, uang kembali.',
    DuesTiming.setelahTetap =>
      '${_rp(fee)} per sesi, ditagih setelah kamu dicatat hadir.',
    DuesTiming.perOrang =>
      '${_rp(matchPrice)} per match dan ${_rp(shuttlePrice)} per shuttlecock, ditagih setelah main.',
  };

  /// Batas bayar sebagai aturan, bukan untuk satu tagihan.
  String get deadlineRule =>
      afterPlay ? '$payDays hari setelah main' : 'Sebelum sesi mulai';

  String get timingShort => switch (timing) {
    DuesTiming.sebelum => 'Sebelum main',
    DuesTiming.setelahTetap => 'Setelah main',
    DuesTiming.perOrang => 'Setelah main, per orang',
  };
}

String _rp(int n) {
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return 'Rp$b';
}

/// Pemakaian satu pemain di satu sesi (iuran per orang).
class Usage {
  const Usage({this.matches = 0, this.shuttles = 0});

  final int matches;
  final int shuttles;

  Usage copyWith({int? matches, int? shuttles}) => Usage(
    matches: matches ?? this.matches,
    shuttles: shuttles ?? this.shuttles,
  );
}

/// Satu match di mode "per match": empat pemain dan shuttlecock yang dipakai.
class MatchRecord {
  const MatchRecord({
    required this.court,
    required this.players,
    this.shuttles = 1,
  });

  final int court;
  final List<String> players;
  final int shuttles;
}

/// Hasil ikut sambil membayar. [full]: tempatnya keburu habis, jadi tidak ada
/// yang dicatat.
enum JoinPaid { joined, full, failed }

/// Untuk apa uang PB keluar.
enum ExpenseKind {
  lapangan('Sewa lapangan'),
  shuttlecock('Shuttlecock'),
  pelatih('Pelatih'),
  konsumsi('Konsumsi'),
  lainnya('Lainnya');

  const ExpenseKind(this.label);
  final String label;
}

/// Satu pengeluaran PB untuk satu sesi. Hanya pengurus yang melihatnya.
class Expense {
  const Expense({
    required this.id,
    required this.kind,
    required this.amount,
    required this.at,
    this.note,
  });

  final String id;
  final ExpenseKind kind;
  final int amount;
  final String? note;

  /// Kapan dicatat.
  final DateTime at;
}

/// Pengeluaran paling besar yang bisa dicatat (batas yang sama di server).
const maxExpense = 100000000;

/// Tagihan paling besar untuk satu orang di satu sesi (batas yang sama di
/// server).
const maxDue = 5000000;

/// Lapangan satu sesi kalau pengurus belum mengisinya.
const defaultCourts = 2;

/// Paling banyak lapangan dalam satu sesi (batas yang sama di server).
const maxSessionCourts = 20;

/// Pemain paling banyak yang masih nyaman di satu lapangan.
const idealPerCourt = 8;

/// Kuota yang disarankan untuk [courts] lapangan.
int idealPlayers(int courts) => courts * idealPerCourt;

/// Jenis sesi yang umum di PB. Nama sesi tetap bisa ditulis bebas.
const sessionKinds = ['Latihan rutin', 'Sparing', 'Main bareng'];

/// Satu pertemuan PB pada tanggal tertentu.
class SessionEvent {
  const SessionEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.durationMinutes,
    required this.venue,
    this.attendees = const {},
    this.dues = const {},
    this.attendanceSaved = false,
    this.rsvps = const {},
    this.courts = defaultCourts,
    this.usage = const {},
    this.matches = const [],
    this.billsSent = false,
    this.quota,
    this.waitlist = const [],
    this.promoted = const {},
    this.enrolled = const {},
    this.coachFee,
    this.expenses = const [],
    this.createdAt,
    this.changedAt,
    this.revision,
  });

  final String id;
  final String title;
  final DateTime start;
  final int durationMinutes;
  final String venue;

  /// Id member yang hadir.
  final Set<String> attendees;

  /// Iuran per id member. Dibuat saat kehadiran disimpan.
  final Map<String, Due> dues;
  final bool attendanceSaved;

  /// Konfirmasi ikut atau tidak per id member.
  final Map<String, Rsvp> rsvps;

  /// Jumlah lapangan yang dipakai.
  final int courts;

  /// Pemakaian per id member (iuran per orang).
  final Map<String, Usage> usage;

  /// Daftar match (iuran per orang, mode per match).
  final List<MatchRecord> matches;

  /// Tagihan per orang sudah dikirim ke pemain.
  final bool billsSent;

  /// Batas pemain yang ikut. Null berarti tanpa batas.
  final int? quota;

  /// Id member di daftar tunggu, urut dari yang paling dulu mendaftar.
  /// Jawaban mereka [Rsvp.tunggu].
  final List<String> waitlist;

  /// Member yang otomatis masuk dari daftar tunggu, untuk pemberitahuan.
  final Set<String> promoted;

  /// Member yang diikutkan pengurus dan kapan. Yang menjawab sendiri tidak ada
  /// di sini.
  final Map<String, DateTime> enrolled;

  /// Biaya pelatih per orang di sesi ini, ditambahkan ke iurannya. 0 berarti
  /// ada pelatih dan sudah termasuk iuran, null berarti tanpa pelatih.
  final int? coachFee;

  /// Uang PB yang keluar untuk sesi ini, dari yang paling dulu dicatat.
  final List<Expense> expenses;

  /// Kapan sesinya dibuat pengurus. Null untuk data lama yang belum
  /// mencatatnya.
  final DateTime? createdAt;

  /// Kapan jadwalnya (tanggal, jam, atau tempat) terakhir diubah pengurus.
  final DateTime? changedAt;

  /// Penanda versi dari server saat sesi ini dibaca, supaya yang belum berubah
  /// tidak diunduh lagi. Null kalau sesinya belum pernah dibaca dari server
  /// atau sudah diubah di HP ini: [copyWith] sengaja tidak menyalinnya.
  final String? revision;

  /// Kuota terisi penuh.
  bool get isFull => quota != null && goingCount >= quota!;

  int get waitingCount => waitlist.length;

  /// Ikut atau menunggu tempat.
  bool isListed(String memberId) =>
      const {Rsvp.ikut, Rsvp.tunggu}.contains(rsvps[memberId]);

  /// Urutan di daftar tunggu, mulai dari 1. Null kalau tidak menunggu.
  int? waitPosition(String memberId) {
    final i = waitlist.indexOf(memberId);
    return i < 0 ? null : i + 1;
  }

  /// Iuran yang sedang dalam urusan pengembalian.
  Iterable<MapEntry<String, Due>> get refunds =>
      dues.entries.where((d) => d.value.refund != null);

  /// Yang hadir tapi belum punya tagihan, misalnya saat tagihan otomatis mati.
  Iterable<String> get unbilledAttendees => attendees.where((id) {
    final due = dues[id];
    return due == null || due.refund?.status == RefundStatus.selesai;
  });

  /// Pemakaian yang boleh ditagih. Setelah kehadiran dicatat, hanya milik yang
  /// hadir; kalau ada biaya pelatih, yang hadir tanpa main ikut ditagih.
  Iterable<MapEntry<String, Usage>> get chargeableUsage => [
    for (final u in usage.entries)
      if (!attendanceSaved || attendees.contains(u.key)) u,
    if ((coachFee ?? 0) > 0)
      for (final id in attendees)
        if (!usage.containsKey(id)) MapEntry(id, const Usage()),
  ];

  int get goingCount => rsvps.values.where((r) => r == Rsvp.ikut).length;
  int get notGoingCount => rsvps.values.where((r) => r == Rsvp.tidak).length;

  /// Jumlah bukti transfer yang belum dicek pengurus.
  int get proofsToCheck => dues.values.where((d) => d.awaitingCheck).length;

  DateTime get end => start.add(Duration(minutes: durationMinutes));

  String get timeRange => '${_hm(start)}–${_hm(end)}';
  String get startTime => _hm(start);

  /// Iuran yang masih berlaku.
  Iterable<Due> get _active => dues.values.where((d) => d.billable);

  /// Uang yang jadi milik PB, termasuk yang baru dibayar sebagian dan batal
  /// mendadak yang tidak dikembalikan.
  int get collected => dues.values
      .where(
        (d) =>
            d.refund == null || d.refund!.status == RefundStatus.tidakKembali,
      )
      .fold(0, (sum, d) => sum + d.moneyIn);
  int get outstanding => _active.fold(0, (sum, d) => sum + d.remaining);

  /// Semua tagihan yang masih berlaku, lunas maupun belum.
  int get billed => _active.fold(0, (sum, d) => sum + d.amount);
  int get unpaidCount => _active.where((d) => !d.paid).length;

  /// Semua pengeluaran sesi ini.
  int get spent => expenses.fold(0, (sum, x) => sum + x.amount);

  /// Sisa uang sesi ini. Minus kalau pengeluarannya lebih besar.
  int get balance => collected - spent;

  /// Iuran satu orang di sesi ini: [base] (iuran PB) ditambah pelatihnya.
  int feeFor(int base) => min(base + (coachFee ?? 0), maxDue);

  /// Iuran [memberId] yang dihitung dari pemakaiannya, dengan pelatihnya.
  int billFor(String memberId, DuesSystem sys) =>
      feeFor(sys.billFor(usage[memberId] ?? const Usage()));

  /// Belum lunas dan belum mengirim bukti: yang perlu diingatkan, termasuk
  /// yang baru saja diingatkan.
  int get remindableCount => dues.values.where((d) => d.remindable).length;

  /// Kapan jeda pengingat yang paling dulu habis. Null kalau tidak ada yang
  /// sedang dalam jeda.
  DateTime? nextRemindAt(DateTime now) => dues.values
      .where((d) => d.remindable && d.remindedRecently(now))
      .map((d) => d.remindAgainAt!)
      .fold(null, (a, b) => a == null || b.isBefore(a) ? b : a);

  /// Konfirmasi ikut. Kalau iuran dibayar sebelum main, tagihan dibuat saat
  /// itu juga.
  ///
  /// Kalau kuota penuh, member masuk daftar tunggu tanpa tagihan.
  SessionEvent confirm(String memberId, DuesSystem sys, int fee) {
    if (rsvps[memberId] == Rsvp.ikut) return this;
    if (isFull) {
      return copyWith(
        rsvps: {...rsvps, memberId: Rsvp.tunggu},
        waitlist: waitlist.contains(memberId)
            ? waitlist
            : [...waitlist, memberId],
      );
    }
    return _admit(memberId, sys, fee);
  }

  /// Memasukkan member sebagai yang ikut dan membuat tagihannya.
  SessionEvent _admit(String memberId, DuesSystem sys, int fee) {
    final dues = {...this.dues};
    final old = dues[memberId];
    final before = sys.timing == DuesTiming.sebelum;
    if (old == null) {
      if (before) dues[memberId] = Due(amount: feeFor(fee));
    } else if (old.refund?.status == RefundStatus.selesai && !before) {
      // Uangnya sudah kembali; tagihan baru dibuat setelah main.
      dues.remove(memberId);
    } else {
      dues[memberId] = rejoin(old, feeFor(fee));
    }
    return copyWith(
      rsvps: {...rsvps, memberId: Rsvp.ikut},
      dues: dues,
      waitlist: [...waitlist]..remove(memberId),
    );
  }

  /// Yang harus dibayar [memberId] sebelum bisa tercatat ikut, kalau PB
  /// memintanya ([DuesSystem.payFirst]). 0 berarti boleh langsung menjawab.
  /// Yang masuk daftar tunggu baru ditagih setelah dapat tempat.
  ///
  /// Server memeriksanya sendiri (`pay_first_amount` di
  /// 20261230110000_uang_sesi.sql), jadi ubah bersamaan.
  int payFirst(String memberId, DuesSystem sys, int fee) {
    if (!sys.asksPaymentFirst || isListed(memberId) || isFull) return 0;
    final due = dues[memberId];
    if (due == null || due.refund?.status == RefundStatus.selesai) {
      return feeFor(fee);
    }
    return due.awaitingCheck ? 0 : due.remaining;
  }

  /// Ikut sekaligus mengirim bukti bayarnya.
  SessionEvent joinPaid(
    String memberId,
    PaymentProof proof,
    DuesSystem sys,
    int fee,
  ) {
    final e = confirm(memberId, sys, fee);
    final due = e.dues[memberId];
    if (due == null || due.paid) return e;
    return e.copyWith(
      dues: {
        ...e.dues,
        memberId: due.copyWith(proof: proof),
      },
    );
  }

  /// Mengganti biaya pelatih. Tagihan yang belum tersentuh ikut berubah; yang
  /// sudah dibayar, sudah ada buktinya, atau nominalnya pernah diubah sendiri
  /// tetap.
  SessionEvent withCoach(int? coachFee, DuesSystem sys, int fee) {
    final next = copyWith(coachFee: () => coachFee);
    int amount(SessionEvent e, String id) =>
        sys.timing == DuesTiming.perOrang ? e.billFor(id, sys) : e.feeFor(fee);
    return next.copyWith(
      dues: {
        for (final MapEntry(key: id, value: due) in dues.entries)
          id: due.untouched && due.amount == amount(this, id)
              ? due.copyWith(amount: amount(next, id))
              : due,
      },
    );
  }

  /// Pengurus mengikutkan [add] dan mencatat [remove] tidak ikut sekaligus,
  /// juga untuk yang belum menjawab. Yang batal
  /// didahulukan, jadi antrean yang sudah ada mendapat tempatnya lebih dulu.
  SessionEvent enroll({
    Iterable<String> add = const [],
    Iterable<String> remove = const [],
    required DateTime now,
    required DuesSystem sys,
    required int fee,
  }) {
    var e = this;
    for (final id in remove) {
      if (e.rsvps[id] != Rsvp.tidak) e = e.cancel(id, now, sys, fee);
    }
    for (final id in add) {
      if (e.isListed(id)) continue;
      e = e.confirm(id, sys, fee);
      e = e.copyWith(enrolled: {...e.enrolled, id: now});
    }
    return e;
  }

  /// Memasukkan antrean terdepan selama kuota masih ada.
  SessionEvent fillFromWaitlist(DuesSystem sys, int fee) {
    var e = this;
    while (e.waitlist.isNotEmpty && !e.isFull) {
      final next = e.waitlist.first;
      e = e._admit(next, sys, fee);
      e = e.copyWith(promoted: {...e.promoted, next});
    }
    return e;
  }

  /// Mengganti kuota lalu memasukkan antrean kalau kuotanya bertambah. Yang
  /// sudah ikut tidak dikeluarkan walaupun kuota diturunkan.
  SessionEvent withQuota(int? quota, DuesSystem sys, int fee) =>
      copyWith(quota: () => quota).fillFromWaitlist(sys, fee);

  /// Menghapus jawaban member. Kalau dia tadinya ikut, antrean terdepan
  /// masuk.
  SessionEvent clearRsvp(String memberId, DuesSystem sys, int fee) => copyWith(
    rsvps: {...rsvps}..remove(memberId),
    waitlist: [...waitlist]..remove(memberId),
    enrolled: {...enrolled}..remove(memberId),
  ).fillFromWaitlist(sys, fee);

  /// Iuran member yang batal lalu ikut lagi. Kalau uangnya sudah dikembalikan,
  /// ditagih dari awal. Kalau belum, uang masih di pengurus, jadi urusan
  /// pengembaliannya dibatalkan.
  static Due rejoin(Due old, int fee) =>
      old.refund?.status == RefundStatus.selesai
      ? Due(amount: fee)
      : old.copyWith(clearRefund: true, clearCancelledAt: true);

  /// Batal ikut. Belum bayar: tagihan dihapus, kecuali bukti transfernya masih
  /// menunggu dicek. Sudah bayar, juga kalau baru sebagian: uang kembali kalau batal paling lambat
  /// [DuesSystem.cancelHours] jam sebelumnya, kalau lebih mepet tidak kembali
  /// kecuali member mengajukan. Pengembalian yang sudah berjalan tidak diubah.
  ///
  /// Yang batal dari daftar tunggu cukup keluar antrean. Yang batal ikut
  /// digantikan antrean terdepan, yang ditagih sebesar [fee].
  SessionEvent cancel(String memberId, DateTime now, DuesSystem sys, int fee) {
    if (rsvps[memberId] == Rsvp.tunggu) {
      return copyWith(
        rsvps: {...rsvps, memberId: Rsvp.tidak},
        waitlist: [...waitlist]..remove(memberId),
        enrolled: {...enrolled}..remove(memberId),
      );
    }
    final dues = {...this.dues};
    final due = dues[memberId];
    if (due != null && due.refund == null) {
      if (due.paid) {
        dues[memberId] = due.copyWith(refund: _refundAt(now, sys));
      } else if (due.awaitingCheck) {
        dues[memberId] = due.copyWith(cancelledAt: now);
      } else if (due.received > 0) {
        dues[memberId] = due.copyWith(refund: _refundAt(now, sys));
      } else if (due.cancelledAt == null) {
        dues.remove(memberId);
      }
    }
    return copyWith(
      rsvps: {...rsvps, memberId: Rsvp.tidak},
      dues: dues,
      enrolled: {...enrolled}..remove(memberId),
    ).fillFromWaitlist(sys, fee);
  }

  /// Menyesuaikan pengembalian setelah status bayar member yang sudah batal
  /// berubah: begitu uangnya dinyatakan masuk, semua atau sebagian, uang itu
  /// ikut aturan pembatalan.
  Due settleCancelled(Due due, DuesSystem sys) {
    final at = due.cancelledAt;
    if (at == null) return due;
    final checking = due.proof?.status == ProofStatus.menunggu;
    if (!due.paid && (due.received == 0 || checking)) {
      return due.copyWith(clearRefund: true);
    }
    if (due.refund != null) return due;
    return due.copyWith(refund: _refundAt(at, sys));
  }

  Refund _refundAt(DateTime cancelledAt, DuesSystem sys) => Refund(
    status: start.difference(cancelledAt).inMinutes >= sys.cancelHours * 60
        ? RefundStatus.perlu
        : RefundStatus.tidakKembali,
    cancelledAt: cancelledAt,
  );

  /// Batal mendadak tapi member mengajukan pengembalian dengan alasan. Hanya
  /// berlaku untuk uang yang belum kembali dan belum diproses.
  SessionEvent requestRefund(String memberId, String reason) {
    if (dues[memberId]?.refund?.status != RefundStatus.tidakKembali) {
      return this;
    }
    return _withRefund(
      memberId,
      (r) => r.copyWith(
        status: RefundStatus.diajukan,
        reason: reason,
        requested: true,
      ),
    );
  }

  /// Pengurus menyetujui atau menolak pengajuan pengembalian.
  SessionEvent decideRefund(String memberId, {required bool approve}) =>
      _withRefund(
        memberId,
        (r) => r.copyWith(
          status: approve ? RefundStatus.perlu : RefundStatus.tidakKembali,
          rejected: !approve,
        ),
      );

  /// Pengurus sudah mentransfer balik uangnya.
  SessionEvent markRefunded(String memberId, DateTime now) => _withRefund(
    memberId,
    (r) => r.copyWith(status: RefundStatus.selesai, doneAt: now),
  );

  /// Mengembalikan status pengembalian, untuk tombol "Batalkan".
  SessionEvent setRefundStatus(String memberId, RefundStatus status) =>
      _withRefund(
        memberId,
        (r) => Refund(
          status: status,
          cancelledAt: r.cancelledAt,
          reason: r.reason,
          requested: r.requested,
        ),
      );

  SessionEvent _withRefund(String memberId, Refund Function(Refund) change) {
    final due = dues[memberId];
    final refund = due?.refund;
    if (due == null || refund == null) return this;
    return copyWith(
      dues: {
        ...dues,
        memberId: due.copyWith(refund: change(refund)),
      },
    );
  }

  /// Menghitung pemakaian per pemain dari daftar match.
  static Map<String, Usage> usageFromMatches(List<MatchRecord> matches) {
    final out = <String, Usage>{};
    for (final m in matches) {
      for (final p in m.players) {
        final u = out[p] ?? const Usage();
        out[p] = Usage(matches: u.matches + 1, shuttles: u.shuttles);
      }
      // Shuttlecock dibagi rata; sisa pembagian dibebankan ke pemain pertama.
      if (m.players.isEmpty) continue;
      final each = m.shuttles ~/ m.players.length;
      final rest = m.shuttles % m.players.length;
      for (final (i, p) in m.players.indexed) {
        final u = out[p]!;
        out[p] = u.copyWith(shuttles: u.shuttles + each + (i < rest ? 1 : 0));
      }
    }
    return out;
  }

  /// "19.00"
  static String hmOf(DateTime t) => _hm(t);

  static String _hm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

  SessionEvent copyWith({
    String? title,
    DateTime? start,
    int? durationMinutes,
    String? venue,
    Set<String>? attendees,
    Map<String, Due>? dues,
    bool? attendanceSaved,
    Map<String, Rsvp>? rsvps,
    int? courts,
    Map<String, Usage>? usage,
    List<MatchRecord>? matches,
    bool? billsSent,
    int? Function()? quota,
    List<String>? waitlist,
    Set<String>? promoted,
    Map<String, DateTime>? enrolled,
    int? Function()? coachFee,
    List<Expense>? expenses,
    DateTime? changedAt,
    String? revision,
  }) => SessionEvent(
    id: id,
    title: title ?? this.title,
    start: start ?? this.start,
    durationMinutes: durationMinutes ?? this.durationMinutes,
    venue: venue ?? this.venue,
    attendees: attendees ?? this.attendees,
    dues: dues ?? this.dues,
    attendanceSaved: attendanceSaved ?? this.attendanceSaved,
    rsvps: rsvps ?? this.rsvps,
    courts: courts ?? this.courts,
    usage: usage ?? this.usage,
    matches: matches ?? this.matches,
    billsSent: billsSent ?? this.billsSent,
    quota: quota == null ? this.quota : quota(),
    waitlist: waitlist ?? this.waitlist,
    promoted: promoted ?? this.promoted,
    enrolled: enrolled ?? this.enrolled,
    coachFee: coachFee == null ? this.coachFee : coachFee(),
    expenses: expenses ?? this.expenses,
    createdAt: createdAt,
    changedAt: changedAt ?? this.changedAt,
    revision: revision,
  );
}

enum CoManagerStatus { diundang, aktif }

/// Pengurus lain yang ikut mengelola PB bersama pemilik.
class CoManager {
  const CoManager({
    required this.id,
    required this.name,
    required this.whatsapp,
    this.account,
    this.status = CoManagerStatus.diundang,
    this.invitedAt,
    this.answeredAt,
  });

  final String id;
  final String name;

  /// Nomor ternormalisasi (62...). Kosong kalau tidak diisi.
  final String whatsapp;

  /// Akunnya (lihat [Member.account]). Null untuk undangan lama yang hanya
  /// berisi nomor WhatsApp dan tidak bisa dijawab di app.
  final String? account;
  final CoManagerStatus status;
  final DateTime? invitedAt;

  /// Kapan undangannya dijawab.
  final DateTime? answeredAt;

  String get initials => initialsOf(name);
  bool get active => status == CoManagerStatus.aktif;

  /// Undangannya belum dijawab.
  bool get pending => !active && answeredAt == null;

  /// Undangannya ditolak. Tetap tercatat supaya pemilik PB tahu.
  bool get declined => !active && answeredAt != null;

  CoManager answered(DateTime at, {required bool accept}) => CoManager(
    id: id,
    name: name,
    whatsapp: whatsapp,
    account: account,
    status: accept ? CoManagerStatus.aktif : status,
    invitedAt: invitedAt,
    answeredAt: at,
  );
}

/// Semua data PB yang dikelola pengguna.
class ManageState {
  const ManageState({
    this.pb,
    this.members = const [],
    this.events = const [],
    this.coManagers = const [],
    this.duesSystem = const DuesSystem(),
  });

  /// Aturan iuran PB (K22).
  final DuesSystem duesSystem;

  /// Null berarti pengguna belum mendaftarkan PB.
  final Pb? pb;
  final List<Member> members;
  final List<SessionEvent> events;

  /// Pengurus selain pemilik, termasuk yang baru diundang. Pemilik adalah
  /// pengguna yang mendaftarkan PB.
  final List<CoManager> coManagers;

  /// Yang benar-benar ikut mengurus.
  int get helpers => coManagers.where((c) => c.active).length;

  /// Bukti transfer yang menunggu dicek, di semua sesi.
  int get proofsToCheck => events.fold(0, (sum, e) => sum + e.proofsToCheck);

  /// Iuran [memberId] yang dibayar dengan transfer yang sama dengan sesi
  /// [eventId], termasuk sesi itu sendiri, dari yang paling lama.
  List<(SessionEvent, Due)> sameTransfer(String eventId, String memberId) {
    final file = eventById(eventId)?.dues[memberId]?.proof?.fileName;
    return [
      for (final e in events)
        if (e.dues[memberId] case final due?
            when due.awaitingCheck &&
                (e.id == eventId || due.proof!.fileName == file))
          (e, due),
    ]..sort((a, b) => a.$1.start.compareTo(b.$1.start));
  }

  bool get hasPb => pb != null;

  Member? memberById(String id) => members.where((m) => m.id == id).firstOrNull;
  SessionEvent? eventById(String id) =>
      events.where((e) => e.id == id).firstOrNull;

  /// Sesi yang belum lewat, dari yang paling dekat.
  List<SessionEvent> upcoming(DateTime now) =>
      events.where((e) => e.end.isAfter(now)).toList()
        ..sort((a, b) => a.start.compareTo(b.start));

  /// Sesi yang sudah lewat, dari yang terbaru.
  List<SessionEvent> past(DateTime now) =>
      events.where((e) => !e.end.isAfter(now)).toList()
        ..sort((a, b) => b.start.compareTo(a.start));

  /// Sesi terakhir yang kehadirannya sudah dicatat.
  SessionEvent? get lastRecorded {
    final recorded = events.where((e) => e.attendanceSaved).toList()
      ..sort((a, b) => b.start.compareTo(a.start));
    return recorded.firstOrNull;
  }

  /// Sesi terbaru yang sudah mulai dan iurannya belum masuk semua.
  SessionEvent? lastUnpaid(DateTime now) {
    final open =
        events.where((e) => !e.start.isAfter(now) && e.outstanding > 0).toList()
          ..sort((a, b) => b.start.compareTo(a.start));
    return open.firstOrNull;
  }

  /// Iuran [memberId] di semua sesi: yang belum masuk, dan apakah ada yang
  /// pernah ditagih.
  ({int owed, bool billed}) duesOf(String memberId) {
    var owed = 0;
    var billed = false;
    for (final e in events) {
      final due = e.dues[memberId];
      if (due == null || !due.billable) continue;
      billed = true;
      if (!due.paid) owed += due.remaining;
    }
    return (owed: owed, billed: billed);
  }

  /// Member menurut jawabannya untuk [e]. Yang di daftar tunggu dipisah, bukan
  /// dihitung ikut.
  ({
    List<Member> going,
    List<Member> unanswered,
    List<Member> notGoing,
    List<Member> waiting,
  })
  answers(SessionEvent e) {
    List<Member> who(Rsvp? answer) => [
      for (final m in members)
        if (e.rsvps[m.id] == answer) m,
    ];
    return (
      going: who(Rsvp.ikut),
      unanswered: who(null),
      notGoing: who(Rsvp.tidak),
      waiting: who(Rsvp.tunggu),
    );
  }

  /// Persentase iuran yang sudah lunas dari semua sesi, atau null kalau
  /// belum ada iuran tercatat.
  int? get paidPercent {
    final all = events
        .expand((e) => e.dues.values)
        .where((d) => d.billable || d.refund != null)
        .toList();
    if (all.isEmpty) return null;
    return (all.where((d) => d.paid).length * 100 / all.length).round();
  }

  ManageState copyWith({
    Pb? pb,
    List<Member>? members,
    List<SessionEvent>? events,
    List<CoManager>? coManagers,
    DuesSystem? duesSystem,
  }) => ManageState(
    pb: pb ?? this.pb,
    members: members ?? this.members,
    events: events ?? this.events,
    coManagers: coManagers ?? this.coManagers,
    duesSystem: duesSystem ?? this.duesSystem,
  );

  /// Semua iuran yang sedang dalam urusan pengembalian, dari semua sesi.
  List<(SessionEvent, String, Due)> get refunds => [
    for (final e in events)
      for (final d in e.refunds) (e, d.key, d.value),
  ];

  /// Pengembalian yang perlu ditindak pengurus (transfer balik atau putuskan).
  int get refundsToHandle => refunds
      .where(
        (r) =>
            r.$3.refund!.status == RefundStatus.perlu ||
            r.$3.refund!.status == RefundStatus.diajukan,
      )
      .length;
}

/// Satu baris hasil impor catatan yang menunggu konfirmasi pengurus.
class ImportRow {
  const ImportRow({
    required this.name,
    required this.type,
    this.amount,
    this.paid,
    this.needsReview = false,
    this.reason,
    this.source = '',
  });

  final String name;
  final MemberType type;
  final int? amount;

  /// Null berarti status bayar tidak tertulis di catatan.
  final bool? paid;
  final bool needsReview;
  final String? reason;

  /// Baris asli dari catatan, untuk dibandingkan pengurus.
  final String source;

  ImportRow copyWith({
    String? name,
    MemberType? type,
    bool? needsReview,
    bool clearReason = false,
  }) => ImportRow(
    name: name ?? this.name,
    type: type ?? this.type,
    amount: amount,
    paid: paid,
    needsReview: needsReview ?? this.needsReview,
    reason: clearReason ? null : reason,
    source: source,
  );
}
