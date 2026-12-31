import '../../club/data/club_models.dart';
import '../../manage/data/manage_models.dart';
import '../../manage/data/manager_invite.dart';
import '../../moderation/data/moderation.dart' show closingGrace;
import '../../pb/data/pb_models.dart' show dayNames, dayShort;
import '../../../core/widgets/yb_widgets.dart' show formatRupiah;

/// Data turunan untuk Riwayat transaksi dan Notifikasi pemain. Semuanya
/// dihitung dari PB-ku (jadwal dan iuran), tanpa sumber data baru.

/// Satu baris iuran milik pengguna di salah satu PB-nya.
class DueEntry {
  const DueEntry({
    required this.pbId,
    required this.event,
    required this.due,
    required this.deadline,
  });

  final String pbId;
  final SessionEvent event;
  final Due due;
  final PayDeadline deadline;

  /// Telat berapa hari. Null kalau belum lewat batas bayar atau tidak ada yang
  /// perlu dibayar.
  int? lateDays(DateTime now) => due.remindable ? deadline.lateDays(now) : null;

  DueState get state {
    if (due.refund != null) return DueState.refund;
    if (due.paid) return DueState.paid;
    if (due.awaitingCheck) return DueState.checking;
    if (due.proof?.status == ProofStatus.ditolak) return DueState.rejected;
    if (due.isShort) return DueState.short;
    if (due.cancelledAt != null) return DueState.cancelled;
    return DueState.unpaid;
  }
}

enum DueState {
  paid('Lunas'),
  checking('Menunggu dicek'),
  rejected('Bukti perlu diganti'),
  short('Kurang bayar'),
  unpaid('Belum dibayar'),
  cancelled('Batal ikut'),
  refund('Pengembalian');

  const DueState(this.label);
  final String label;

  bool get open => const {unpaid, short, rejected, checking}.contains(this);
}

/// Semua iuran pengguna di semua PB-ku, dari sesi terbaru. Iuran Rp0 tidak
/// ikut karena tidak ada yang perlu dibayar.
List<DueEntry> dueEntries(List<Membership> memberships) => [
  for (final m in memberships)
    for (final e in m.events)
      if (e.dues[m.memberId] case final due? when !due.free)
        DueEntry(
          pbId: m.pbId,
          event: e,
          due: due,
          deadline: m.duesSystem.deadlineOf(e, due),
        ),
]..sort((a, b) => b.event.start.compareTo(a.event.start));

/// Satu notifikasi yang disusun dari jadwal dan iuran di PB-ku.
class PlayerNotice {
  const PlayerNotice({
    required this.pbId,
    required this.title,
    required this.message,
    required this.time,
    required this.kind,
    this.action,
    this.event,
    this.due,
    this.deadline,
    this.dues = const [],
    this.waiting = false,
    this.invite,
    this.answer,
    DateTime? arrived,
    this.arrivalKnown = true,
    String? route,
  }) : route = route ?? '/pb-ku/$pbId',
       arrived = arrived ?? time;

  final String pbId;

  /// Halaman yang dibuka tombol aksinya.
  final String route;
  final String title;
  final String message;

  /// Waktu yang dikabarkan, misalnya kapan sesinya mulai. Ikut jadi kunci
  /// notifikasi HP, jadi jangan dipakai untuk urutan di layar.
  final DateTime time;

  /// Kapan kabarnya sampai: urutan dan tulisan "2 hari lalu" di halaman
  /// Notifikasi.
  final DateTime arrived;

  /// False kalau [arrived] hanya perkiraan untuk urutan. Server tidak
  /// mencatat kapan bukti ditolak atau kapan tagihan sesi mendatang dibuat,
  /// jadi waktunya tidak ditulis di layar.
  final bool arrivalKnown;
  final NoticeKind kind;

  /// Label tombol, kalau notifikasi ini butuh tindakan.
  final String? action;

  /// Sesi dan iuran yang dikabarkan. Null untuk PB yang belum membalas.
  final SessionEvent? event;
  final Due? due;

  /// Batas bayarnya, untuk kabar iuran yang belum dibayar.
  final PayDeadline? deadline;

  /// Semua iuran dalam satu transfer yang kurang. Kosong untuk kabar lain.
  final List<Due> dues;

  /// Diikutkan pengurus, tapi baru dapat daftar tunggu.
  final bool waiting;

  /// Undangan jadi pengurus untuk akun ini.
  final ManagerInvite? invite;

  /// Jawaban atas undangan dari PB milik akun ini.
  final InviteAnswer? answer;

  /// Nama PB di kabar pengurus. PB-nya belum tentu ada di daftar yang sudah
  /// dimuat.
  String? get pbName => invite?.pbName ?? answer?.pbName;

  /// Yang masih harus dibayar menurut kabar ini.
  int get amount => dues.isEmpty
      ? due?.remaining ?? 0
      : dues.fold(0, (sum, d) => sum + d.remaining);

  bool get needsAction => action != null;
}

enum NoticeKind {
  session,
  rejected,
  short,
  unpaid,
  reminder,
  paid,
  followUp,
  newOwner,
  managerInvite,
  managerAnswer,

  /// Pengurus mengikutkan member ini ke satu sesi.
  enrolled,

  /// Pengurus mengubah tanggal, jam, atau tempat sesi yang diikuti.
  reschedule,

  /// PB-nya sedang dihapus pemiliknya.
  pbClosing,

  /// PB yang diurus dinonaktifkan tim YukBadmin.
  pbSuspended,

  /// Permintaan gabung diterima atau ditolak pengurus.
  joinAccepted,
  joinDeclined,
}

/// Notifikasi pemain dari data PB-ku: sesi 2 hari ke depan yang belum
/// dijawab, bukti yang ditolak, transfer yang kurang, iuran belum dibayar, dan iuran yang baru
/// tercatat lunas (7 hari terakhir). [followUps] berisi PB yang sudah
/// dihubungi tapi masih menunggu balasan pengurus lebih dari 2 hari.
/// [inherited] berisi PB yang baru diteruskan ke akun ini dan belum diisi
/// nomor WhatsApp-nya. [managers] berisi undangan jadi pengurus dan
/// jawabannya; judul dan isinya sama dengan notifikasi HP dari server
/// (`20261225100000_undangan_pengurus.sql`). [joins] berisi permintaan gabung
/// yang baru dijawab pengurus.
List<PlayerNotice> playerNotices(
  List<Membership> memberships,
  DateTime now,
  Map<String, String> pbNames, {
  List<(String, DateTime)> followUps = const [],
  List<({String id, String name})> inherited = const [],
  ManagerNews managers = const ManagerNews(),
  List<({String id, String name, DateTime deleteAt})> closing = const [],
  List<({String id, String name, DateTime at})> suspended = const [],
  List<({String pbId, bool accepted, DateTime at})> joins = const [],
}) {
  // Jam HP bisa sedikit tertinggal dari server.
  DateTime notLater(DateTime t) => t.isAfter(now) ? now : t;
  final out = <PlayerNotice>[
    for (final pb in inherited)
      PlayerNotice(
        pbId: pb.id,
        title: 'Kamu sekarang pemilik ${pb.name}',
        message:
            'Isi nomor WhatsApp dan cara bayarnya supaya member bisa '
            'menghubungimu.',
        // Server tidak mencatat kapan PB-nya diteruskan. Waktunya tetap, supaya
        // di HP dikabarkan sekali saja.
        time: DateTime(2026),
        arrived: now,
        arrivalKnown: false,
        kind: NoticeKind.newOwner,
        action: 'Isi sekarang',
        route: '/kelola/profil',
      ),
    for (final i in managers.invites)
      PlayerNotice(
        pbId: i.pbId,
        title: 'Kamu diajak jadi pengurus 🏸',
        message:
            '${i.from.isEmpty ? 'Pemilik' : i.from} mengajakmu ikut mengurus '
            '${i.pbName}. Buka app untuk menjawab.',
        time: i.at,
        arrived: notLater(i.at),
        kind: NoticeKind.managerInvite,
        action: 'Jawab sekarang',
        invite: i,
        route: '/kelola/beranda',
      ),
    for (final a in managers.answers)
      PlayerNotice(
        pbId: a.pbId,
        title: a.accepted
            ? '${a.name} sekarang pengurus 🎉'
            : '${a.name} belum bisa jadi pengurus',
        message: a.accepted
            ? 'Sekarang kalian mengurus ${a.pbName} bersama.'
            : 'Kamu bisa mengajak member lain di ${a.pbName}.',
        time: a.at,
        arrived: notLater(a.at),
        kind: NoticeKind.managerAnswer,
        answer: a,
        route: '/kelola/pengurus',
      ),
    for (final pb in closing)
      PlayerNotice(
        pbId: pb.id,
        title: '${pb.name} akan dihapus',
        message:
            'Pemiliknya menghapus PB ini. Jadwal dan catatan iuranmu bisa '
            'dilihat sampai ${formatLongDate(pb.deleteAt)}.',
        time: pb.deleteAt.subtract(closingGrace),
        arrived: notLater(pb.deleteAt.subtract(closingGrace)),
        kind: NoticeKind.pbClosing,
      ),
    for (final pb in suspended)
      PlayerNotice(
        pbId: pb.id,
        title: '${pb.name} dinonaktifkan',
        message: 'Lihat alasannya, lalu perbaiki atau minta ditinjau ulang.',
        time: pb.at,
        arrived: notLater(pb.at),
        kind: NoticeKind.pbSuspended,
        action: 'Lihat alasannya',
        route: '/kelola/beranda',
      ),
    for (final j in joins)
      PlayerNotice(
        pbId: j.pbId,
        title: j.accepted
            ? 'Kamu diterima di ${pbNames[j.pbId] ?? 'PB'} 🎉'
            : 'Permintaan ke ${pbNames[j.pbId] ?? 'PB'} belum diterima',
        message: j.accepted
            ? 'Jadwal dan iurannya sudah ada di PB-ku.'
            : 'Tanya dulu ke pengurusnya, lalu kirim lagi.',
        time: j.at,
        arrived: notLater(j.at),
        kind: j.accepted ? NoticeKind.joinAccepted : NoticeKind.joinDeclined,
        route: j.accepted ? null : '/pb/${j.pbId}',
      ),
    for (final (pbId, since) in followUps)
      PlayerNotice(
        pbId: pbId,
        title: '${pbNames[pbId] ?? 'PB'} belum membalas',
        message:
            'Sudah ${now.difference(since).inDays} hari sejak kamu menghubungi pengurus. Hubungi lagi, atau tandai statusnya kalau sudah dibalas.',
        time: since,
        arrived: notLater(since.add(const Duration(days: 2))),
        kind: NoticeKind.followUp,
        action: 'Lihat PB tersimpan',
        route: '/tersimpan',
      ),
  ];
  for (final m in memberships) {
    final name = pbNames[m.pbId] ?? 'PB';
    // Satu transfer bisa untuk beberapa sesi: kurangnya dikabarkan sekali.
    final short = <String, List<SessionDue>>{};
    for (final e in m.events) {
      final due = e.dues[m.memberId];
      // Ajakan muncul dua hari sebelum main, atau begitu sesinya dibuat kalau
      // dibuatnya mepet.
      final twoDaysBefore = e.start.subtract(const Duration(days: 2));
      final invited = switch (e.createdAt) {
        final made? when made.isAfter(twoDaysBefore) => made,
        _ => twoDaysBefore,
      };
      final soon =
          e.start.isAfter(now) &&
          e.start.difference(now) <= const Duration(days: 2);
      if (soon && !e.rsvps.containsKey(m.memberId)) {
        out.add(
          PlayerNotice(
            pbId: m.pbId,
            title: '${e.title} ${dayShort[e.start.weekday]}, ${_hm(e.start)}',
            message:
                '$name di ${e.venue}. Kamu belum menjawab ikut atau tidak.',
            time: e.start,
            arrived: notLater(invited),
            kind: NoticeKind.session,
            action: 'Jawab sekarang',
            event: e,
          ),
        );
      }
      if (e.enrolled[m.memberId] case final at?
          when e.start.isAfter(now) && e.isListed(m.memberId)) {
        final waiting = e.rsvps[m.memberId] == Rsvp.tunggu;
        out.add(
          PlayerNotice(
            pbId: m.pbId,
            title: waiting
                ? 'Kamu masuk daftar tunggu $name'
                : 'Kamu diikutkan main di $name 🏸',
            message:
                '${e.title} ${formatFullDate(e.start)}, ${_hm(e.start)} di '
                '${e.venue}. Tidak bisa? Ubah di app.',
            time: at,
            arrived: notLater(at),
            kind: NoticeKind.enrolled,
            event: e,
            waiting: waiting,
          ),
        );
      }
      if (e.changedAt case final changed?
          when e.start.isAfter(now) && e.rsvps[m.memberId] == Rsvp.ikut) {
        out.add(
          PlayerNotice(
            pbId: m.pbId,
            title: 'Jadwal $name berubah',
            message:
                '${e.title} sekarang ${formatLongDate(e.start)}, '
                '${_hm(e.start)} di ${e.venue}.',
            time: changed,
            arrived: notLater(changed),
            kind: NoticeKind.reschedule,
            event: e,
          ),
        );
      }
      if (due == null) continue;
      final entry = DueEntry(
        pbId: m.pbId,
        event: e,
        due: due,
        deadline: m.duesSystem.deadlineOf(e, due),
      );
      switch (entry.state) {
        case DueState.rejected:
          out.add(
            PlayerNotice(
              pbId: m.pbId,
              title: 'Bukti transfer perlu diganti',
              message:
                  'Pengurus $name: ${due.proof?.reason ?? 'bukti belum bisa diterima.'}',
              time: due.proof!.sentAt,
              arrivalKnown: false,
              kind: NoticeKind.rejected,
              action: 'Kirim ulang bukti',
              event: e,
              due: due,
            ),
          );
        case DueState.short when !m.isPlus(now) || !_remindedSince(due):
          final file = due.partProofs.lastOrNull?.split('/').last ?? e.id;
          short.putIfAbsent(file, () => []).add((e, due));
        case DueState.unpaid || DueState.short
            when due.billable && due.remindedAt != null && m.isPlus(now):
          // Pengurus menekan Ingatkan: waktunya jadi waktu notifikasi, jadi
          // tiap pengingat baru juga sampai ke HP sebagai notifikasi baru.
          // Hanya PB Plus; PB Gratis mengingatkan lewat WhatsApp.
          out.add(
            PlayerNotice(
              pbId: m.pbId,
              title: 'Pengurus $name mengingatkan iuran',
              message:
                  '${due.isShort ? 'Sisa ' : ''}${formatRupiah(due.remaining)} untuk ${e.title}, ${formatFullDate(e.start)} belum dibayar.',
              time: due.remindedAt!,
              kind: NoticeKind.reminder,
              action: 'Bayar iuran',
              event: e,
              due: due,
              deadline: entry.deadline,
            ),
          );
        case DueState.unpaid when due.billable:
          out.add(
            PlayerNotice(
              pbId: m.pbId,
              title: 'Iuran ${formatRupiah(due.amount)} belum dibayar',
              message: '$name · ${e.title}, ${formatFullDate(e.start)}.',
              time: e.start,
              arrived: e.start.isAfter(now) ? notLater(invited) : null,
              arrivalKnown: !e.start.isAfter(now),
              kind: NoticeKind.unpaid,
              action: 'Bayar iuran',
              event: e,
              due: due,
              deadline: entry.deadline,
            ),
          );
        case DueState.paid
            when due.paidAt != null &&
                now.difference(due.paidAt!) <= const Duration(days: 7):
          out.add(
            PlayerNotice(
              pbId: m.pbId,
              title: 'Iuran tercatat lunas',
              message:
                  'Pembayaran ${formatRupiah(due.amount)} untuk $name sudah disetujui.',
              time: due.paidAt!,
              kind: NoticeKind.paid,
              event: e,
              due: due,
            ),
          );
        default:
          break;
      }
    }
    for (final transfer in short.values) {
      transfer.sort((a, b) => a.$1.start.compareTo(b.$1.start));
      final (e, due) = transfer.first;
      final dues = [for (final (_, d) in transfer) d];
      final left = dues.fold(0, (sum, d) => sum + d.remaining);
      out.add(
        PlayerNotice(
          pbId: m.pbId,
          title: 'Transfermu kurang ${formatRupiah(left)}',
          message: '$name: ${_shortSentence(e, dues)}',
          time: due.receivedAt ?? e.start,
          arrived: notLater(due.receivedAt ?? e.start),
          arrivalKnown: due.receivedAt != null,
          kind: NoticeKind.short,
          action: 'Bayar sisanya',
          event: e,
          due: due,
          dues: dues,
        ),
      );
    }
  }
  out.sort((a, b) {
    if (a.needsAction != b.needsAction) return a.needsAction ? -1 : 1;
    return b.time.compareTo(a.time);
  });
  return out;
}

String _hm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}.${t.minute.toString().padLeft(2, '0')}';

/// Kabar sampai seminggu terakhir. Yang lebih lama turun ke bawah garis, dan
/// jeda lebih jauh dari ini memisahkan kartu.
const _week = Duration(days: 7);

/// Kabar berurutan dari satu PB: satu kartu di halaman Notifikasi.
class NoticeCard {
  NoticeCard._(PlayerNotice first) : notices = [first];

  /// Dari yang paling baru, tidak pernah kosong.
  final List<PlayerNotice> notices;

  PlayerNotice get latest => notices.first;
  String get pbId => latest.pbId;

  /// Tiga kabar atau lebih dilipat: hanya [latest] yang langsung terlihat.
  bool get folds => notices.length > 2;
}

/// Susunan halaman Notifikasi, dari kabar paling baru. Kabar dari PB yang sama
/// jadi satu kartu selama tidak diselingi PB lain dan jedanya tidak lebih dari
/// seminggu.
({List<NoticeCard> recent, List<NoticeCard> older}) noticeCards(
  List<PlayerNotice> notices,
  DateTime now,
) {
  DateTime sessionStart(PlayerNotice n) => n.event?.start ?? n.time;
  final sorted = [...notices]
    ..sort((a, b) {
      final byArrival = b.arrived.compareTo(a.arrived);
      if (byArrival != 0) return byArrival;
      // Sampai bersamaan: PB yang sama berdampingan, sesi terbaru di atas.
      final byPb = a.pbId.compareTo(b.pbId);
      return byPb != 0 ? byPb : sessionStart(b).compareTo(sessionStart(a));
    });
  final recent = <NoticeCard>[];
  final older = <NoticeCard>[];
  for (final n in sorted) {
    final section = now.difference(n.arrived) > _week ? older : recent;
    final card = section.lastOrNull;
    if (card != null &&
        card.pbId == n.pbId &&
        card.notices.last.arrived.difference(n.arrived) <= _week) {
      card.notices.add(n);
    } else {
      section.add(NoticeCard._(n));
    }
  }
  return (recent: recent, older: older);
}

/// "baru saja", "3 jam lalu", "2 hari lalu", atau tanggalnya kalau sudah lewat
/// seminggu. Null kalau waktunya tidak diketahui.
String? noticeAge(PlayerNotice n, DateTime now) =>
    n.arrivalKnown ? ageText(n.arrived, now) : null;

/// Lihat [noticeAge].
String ageText(DateTime t, DateTime now) {
  final d = now.difference(t);
  if (d.inMinutes < 60) return 'baru saja';
  if (d.inHours < 24) return '${d.inHours}\u00A0jam lalu';
  if (d <= _week) return '${d.inDays}\u00A0hari lalu';
  final date = '${t.day}\u00A0${monthNames[t.month - 1].substring(0, 3)}';
  return t.year == now.year ? date : '$date ${t.year}';
}

/// Kalimat satu kabar. `overdue` menyambung kalimatnya dan ditonjolkan: sudah
/// berapa hari iurannya lewat batas bayar.
({String text, String? overdue}) noticeSentence(PlayerNotice n, DateTime now) {
  ({String text, String? overdue}) plain(String text) =>
      (text: text, overdue: null);

  final e = n.event;
  if (n.kind == NoticeKind.newOwner) {
    return plain(
      'PB ini diteruskan ke kamu, jadi sekarang kamu pemiliknya. ${n.message}',
    );
  }
  if (n.invite case final invite?) {
    return plain(
      '${invite.from.isEmpty ? 'Pemilik PB' : invite.from} mengajakmu jadi '
      'pengurus. Mau bantu atur jadwal dan iurannya?',
    );
  }
  if (n.answer case final answer?) {
    return plain(
      answer.accepted
          ? '${answer.name} sekarang ikut mengurus PB ini.'
          : '${answer.name} belum bisa jadi pengurus.',
    );
  }
  if (n.kind == NoticeKind.pbClosing) return plain(n.message);
  if (n.kind == NoticeKind.joinAccepted) {
    return plain('Kamu diterima! ${n.message}');
  }
  if (n.kind == NoticeKind.joinDeclined) {
    return plain('Permintaan gabungmu belum diterima. ${n.message}');
  }
  if (n.kind == NoticeKind.pbSuspended) {
    return plain('PB ini dinonaktifkan tim YukBadmin. ${n.message}');
  }
  if (e == null) {
    final days = now.difference(n.time).inDays;
    return plain(
      'Pengurus belum membalas sejak kamu hubungi $days\u00A0hari lalu. Coba '
      'hubungi lagi, atau tandai kalau sudah dibalas.',
    );
  }
  final session = sessionName(e);
  switch (n.kind) {
    case NoticeKind.session:
      return plain(
        '${_nearDay(e.start, now)} jam\u00A0${_hm(e.start)} '
        '${_inSentence(e.title)} di ${e.venue}. '
        '${e.isFull ? 'Kuotanya penuh, mau masuk daftar tunggu?' : 'Bisa ikut?'}',
      );
    case NoticeKind.short:
      return plain(_shortSentence(e, n.dues));
    case NoticeKind.unpaid || NoticeKind.reminder:
      final late = n.deadline!.lateDays(now);
      final what = n.due!.isShort ? 'Sisa iuran' : 'Iuran';
      return late == null
          ? plain(
              '$what $session belum dibayar. '
              'Batas bayarnya ${n.deadline!.label}.',
            )
          : (text: '$what $session belum dibayar,', overdue: lateText(late));
    case NoticeKind.rejected:
      final reason = n.due?.proof?.reason?.trim() ?? '';
      final end = RegExp(r'[.!?]$').hasMatch(reason) ? '' : '.';
      return plain(
        'Bukti transfer iuran $session belum diterima pengurus.'
        '${reason.isEmpty ? '' : ' Alasannya: $reason$end'}',
      );
    case NoticeKind.paid:
      return plain(
        'Iuran ${formatRupiah(n.due!.amount)} untuk $session sudah lunas.',
      );
    case NoticeKind.enrolled:
      final where = n.waiting
          ? 'memasukkanmu ke daftar tunggu'
          : 'mengikutkanmu ke';
      return plain(
        'Pengurus $where $session jam\u00A0${_hm(e.start)}. '
        'Tidak bisa? Ubah jawabanmu.',
      );
    case NoticeKind.reschedule:
      return plain(
        'Jadwalnya berubah. ${e.title} sekarang ${dayNames[e.start.weekday]}, '
        '${e.start.day}\u00A0${monthNames[e.start.month - 1]}\u00A0'
        '${e.start.year} jam\u00A0${_hm(e.start)} di ${e.venue}.',
      );
    case NoticeKind.pbClosing ||
        NoticeKind.pbSuspended ||
        NoticeKind.followUp ||
        NoticeKind.newOwner ||
        NoticeKind.managerInvite ||
        NoticeKind.managerAnswer ||
        NoticeKind.joinAccepted ||
        NoticeKind.joinDeclined:
      return plain(n.message);
  }
}

/// "latihan rutin Selasa, 22 Desember 2026"
String sessionName(SessionEvent e) =>
    '${_inSentence(e.title)} ${dayNames[e.start.weekday]}, '
    '${e.start.day}\u00A0${monthNames[e.start.month - 1]}\u00A0${e.start.year}';

/// Sudah diingatkan pengurus sejak uang sebagiannya dicatat, jadi kabar
/// terbarunya adalah pengingat itu.
bool _remindedSince(Due due) {
  final reminded = due.remindedAt;
  final received = due.receivedAt;
  return reminded != null && (received == null || reminded.isAfter(received));
}

/// Kabar satu transfer yang kurang untuk [dues], mulai dari sesi [first].
String _shortSentence(SessionEvent first, List<Due> dues) {
  final received = dues.fold(0, (sum, d) => sum + d.received);
  final amount = dues.fold(0, (sum, d) => sum + d.amount);
  final what = dues.length > 1
      ? '${dues.length}\u00A0sesi'
      : sessionName(first);
  return 'Uang untuk $what baru masuk ${formatRupiah(received)} dari '
      '${formatRupiah(amount)}. Transfer sisanya, lalu kirim satu bukti lagi.';
}

/// Judul bawaan seperti "Latihan rutin" ditulis kecil di tengah kalimat. Judul
/// buatan pengurus tidak diubah karena bisa berupa nama acara.
String _inSentence(String title) => sessionKinds.any((k) => title.startsWith(k))
    ? title[0].toLowerCase() + title.substring(1)
    : title;

/// "Hari ini", "Besok", "Lusa", atau tanggalnya.
String _nearDay(DateTime day, DateTime now) {
  final days = DateTime(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime(now.year, now.month, now.day)).inDays;
  return switch (days) {
    0 => 'Hari ini',
    1 => 'Besok',
    2 => 'Lusa',
    _ => formatFullDate(day),
  };
}

/// Isi kabar yang dilipat: "1 iuran belum dibayar, 1 ajakan main". Yang perlu
/// dibayar disebut lebih dulu.
String noticeContents(Iterable<PlayerNotice> notices) {
  int count(Set<NoticeKind> kinds) =>
      notices.where((n) => kinds.contains(n.kind)).length;
  return [
    for (final (kinds, label) in const [
      ({NoticeKind.unpaid, NoticeKind.reminder}, 'iuran belum dibayar'),
      ({NoticeKind.short}, 'transfer kurang'),
      ({NoticeKind.rejected}, 'bukti perlu diganti'),
      ({NoticeKind.session}, 'ajakan main'),
      ({NoticeKind.enrolled}, 'kabar diikutkan main'),
      ({NoticeKind.reschedule}, 'jadwal berubah'),
      ({NoticeKind.pbSuspended}, 'PB dinonaktifkan'),
      ({NoticeKind.pbClosing}, 'PB akan dihapus'),
      ({NoticeKind.paid}, 'iuran lunas'),
      ({NoticeKind.followUp}, 'PB belum membalas'),
      ({NoticeKind.newOwner}, 'serah terima PB'),
      ({NoticeKind.managerInvite}, 'ajakan jadi pengurus'),
      ({NoticeKind.managerAnswer}, 'jawaban ajakan'),
      ({NoticeKind.joinAccepted}, 'permintaan diterima'),
      ({NoticeKind.joinDeclined}, 'permintaan ditolak'),
    ])
      // Angka dan kata pertamanya tidak terpisah baris.
      if (count(kinds) case final n when n > 0) '$n\u00A0$label',
  ].join(', ');
}
