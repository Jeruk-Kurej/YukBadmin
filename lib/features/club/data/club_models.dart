import '../../manage/data/manage_codec.dart';
import '../../manage/data/manage_models.dart';
import '../../pb/data/pb_models.dart';

/// Keanggotaan pengguna di satu PB: yang dilihat member di "PB-ku".
/// Jadwal dan iuran di sini hanya milik member itu; jumlah yang ikut boleh
/// terlihat, nama member lain tidak (keputusan privasi).
class Membership {
  const Membership({
    required this.pbId,
    required this.memberId,
    required this.type,
    this.events = const [],
    this.fee = 0,
    this.duesSystem = const DuesSystem(),
    this.paymentInfo,
    this.plusUntil,
  });

  final String pbId;

  /// Biaya per sesi PB ini.
  final int fee;

  /// Aturan iuran PB ini (cara bayar dan batas pembatalan).
  final DuesSystem duesSystem;

  /// Cara bayar iuran PB ini. Di server hanya member dan pengurus yang boleh
  /// membacanya, jadi tidak ikut daftar PB yang umum.
  final String? paymentInfo;

  /// PB Plus berlaku sampai kapan. Null kalau PB Gratis.
  final DateTime? plusUntil;

  bool isPlus(DateTime now) => plusUntil?.isAfter(now) ?? false;

  /// Id member di catatan pengurus.
  final String memberId;
  final MemberType type;
  final List<SessionEvent> events;

  SessionEvent? eventById(String id) =>
      events.where((e) => e.id == id).firstOrNull;

  Membership copyWith({List<SessionEvent>? events}) => Membership(
    pbId: pbId,
    memberId: memberId,
    type: type,
    events: events ?? this.events,
    fee: fee,
    duesSystem: duesSystem,
    paymentInfo: paymentInfo,
    plusUntil: plusUntil,
  );
}

/// Ringkasan yang dipakai kartu PB-ku dan beranda.
extension MembershipSummary on Membership {
  /// Sesi mendatang, dari yang paling dekat.
  List<SessionEvent> upcoming(DateTime now) =>
      events.where((e) => e.end.isAfter(now)).toList()
        ..sort((a, b) => a.start.compareTo(b.start));

  /// Iuran milik member ini yang belum lunas.
  List<(SessionEvent, Due)> unpaidDues() => [
    for (final e in events)
      if (e.dues[memberId] case final due? when !due.paid && due.billable)
        (e, due),
  ];

  /// Batas bayar semua iuran yang masih perlu dibayar member ini. Yang
  /// buktinya sedang dicek tinggal menunggu pengurus, jadi tidak termasuk.
  List<PayDeadline> deadlines() => [
    for (final (event, due) in unpaidDues())
      if (due.remindable) duesSystem.deadlineOf(event, due),
  ];

  /// Yang harus dibayar sebelum bisa ikut sesi [eventId], lihat
  /// [SessionEvent.payFirst].
  int payFirst(String eventId) =>
      eventById(eventId)?.payFirst(memberId, duesSystem, fee) ?? 0;

  /// Sesi mendatang yang belum dijawab ikut atau tidak.
  int unansweredCount(DateTime now) =>
      upcoming(now)
          .where((e) => e.start.isAfter(now) && !e.rsvps.containsKey(memberId))
          .length;
}

/// Satu iuran beserta sesinya.
typedef SessionDue = (SessionEvent, Due);

/// Iuran milik satu member di satu PB, dipilah menurut keadaannya.
///
/// `unpaid`: yang harus dibayar, dari yang paling lama. `open`: yang masih
/// diurus, yaitu bukti yang menunggu dicek dan uang yang sedang dikembalikan.
/// `done`: yang sudah selesai, dari yang terbaru. Iuran Rp0 dan tagihan sesi
/// yang sudah dibatalkan tidak termasuk.
({List<SessionDue> unpaid, List<SessionDue> open, List<SessionDue> done})
memberDues(List<SessionEvent> events, String memberId) {
  final unpaid = <SessionDue>[];
  final open = <SessionDue>[];
  final done = <SessionDue>[];
  for (final e in events) {
    final due = e.dues[memberId];
    if (due == null) continue;
    if (due.refund case final refund?) {
      final settled = refund.status == RefundStatus.selesai || refund.rejected;
      (settled ? done : open).add((e, due));
    } else if (due.paid) {
      done.add((e, due));
    } else if (due.awaitingCheck) {
      open.add((e, due));
    } else if (due.billable) {
      unpaid.add((e, due));
    }
  }
  int oldest(SessionDue a, SessionDue b) => a.$1.start.compareTo(b.$1.start);
  unpaid.sort(oldest);
  open.sort(oldest);
  done.sort((a, b) => oldest(b, a));
  return (unpaid: unpaid, open: open, done: done);
}

/// Iuran yang buktinya menunggu dicek, dikelompokkan per foto: satu transfer
/// untuk beberapa sesi cukup tampil sekali. Yang sesinya sudah dibatalkan
/// dipisah, karena uangnya mengikuti aturan pembatalan.
List<List<SessionDue>> proofGroups(List<SessionDue> waiting) {
  final groups = <(String, bool), List<SessionDue>>{};
  for (final d in waiting) {
    final due = d.$2;
    groups
        .putIfAbsent((
          due.proof?.fileName ?? d.$1.id,
          due.cancelledAt != null,
        ), () => [])
        .add(d);
  }
  return [...groups.values];
}

/// "Dikirim hari ini, 10.15" untuk bukti yang dikirim pada [at].
String proofSentText(DateTime at, DateTime now) =>
    'Dikirim ${switch (calendarDays(at, now)) {
      0 => 'hari ini, ${SessionEvent.hmOf(at)}',
      1 => 'kemarin, ${SessionEvent.hmOf(at)}',
      _ => formatFullDate(at),
    }}';

Map<String, Object?> membershipToJson(Membership m) => {
  'pbId': m.pbId,
  'memberId': m.memberId,
  'type': m.type.name,
  'events': [for (final e in m.events) eventToJson(e)],
  'fee': m.fee,
  'duesSystem': duesSystemToJson(m.duesSystem),
  'paymentInfo': m.paymentInfo,
  'plusUntil': m.plusUntil?.toIso8601String(),
};

/// Teks JSON dari daftar [membershipToJson].
String membershipsToText(List<Membership> list) {
  final items = [
    for (final m in list)
      jsonWithEvents(membershipToJson(m.copyWith(events: const [])), m.events),
  ];
  return '[${items.join(',')}]';
}

Membership membershipFromJson(Object? json) {
  final m = json! as Map<String, Object?>;
  return Membership(
    pbId: m['pbId']! as String,
    memberId: m['memberId']! as String,
    type: MemberType.values.byName(m['type']! as String),
    events: [for (final e in m['events']! as List) eventFromJson(e)],
    fee: (m['fee'] as int?) ?? 0,
    duesSystem: m['duesSystem'] == null
        ? const DuesSystem()
        : duesSystemFromJson(m['duesSystem']),
    paymentInfo: m['paymentInfo'] as String?,
    plusUntil: switch (m['plusUntil']) {
      final String at => DateTime.parse(at),
      _ => null,
    },
  );
}
