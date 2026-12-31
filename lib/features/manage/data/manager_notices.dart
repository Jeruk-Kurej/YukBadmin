import '../../../core/widgets/yb_widgets.dart' show formatRupiah;
import '../../account/data/activity_feed.dart' show PlayerNotice, sessionName;
import '../../pb/data/join_request.dart';
import '../../pb_plus/pb_plus_reports.dart' show eventsWithUnpaid;
import 'manage_models.dart';

enum ManagerNoticeKind {
  /// Pemain minta gabung.
  join('gabung'),

  /// Bukti transfer menunggu dicek.
  proof('bukti'),

  /// Batal setelah bayar: uangnya perlu dikembalikan.
  refund('batal'),

  /// Batal mendadak dan minta uangnya kembali.
  refundRequest('batal'),

  /// Sesi yang sudah lewat dan iurannya belum lunas (PB Plus).
  unpaid('iuran'),

  /// PB Plus hampir berakhir.
  plusEnding('plus-berakhir'),

  /// Kabar tentang PB-nya sendiri: pemilik baru, jawaban calon pengurus, atau
  /// PB dinonaktifkan. Isinya sama dengan di Notifikasi pemain.
  news('pb');

  const ManagerNoticeKind(this.topic);

  /// Awal topik notifikasi HP-nya, sama dengan yang ditulis server.
  final String topic;
}

/// Satu kabar di halaman Notifikasi pengurus.
class ManagerNotice {
  const ManagerNotice({
    required this.kind,
    required this.title,
    required this.message,
    required this.route,
    this.names = const [],
    this.at,
    this.event,
    this.amount = 0,
    this.request,
    this.memberId,
    this.news,
  });

  final ManagerNoticeKind kind;

  /// Orangnya, atau hal yang dikabarkan.
  final String title;
  final String message;

  /// Halaman yang dibuka tombolnya.
  final String route;

  /// Semua orang di kabar ini, dari yang terbaru.
  final List<String> names;

  /// Kapan kabarnya sampai. Null kalau tidak tercatat.
  final DateTime? at;
  final SessionEvent? event;
  final int amount;

  /// Permintaan yang bisa langsung dijawab. Null kalau yang minta gabung
  /// banyak.
  final JoinRequest? request;

  /// Diisi kalau kabarnya tentang satu member saja.
  final String? memberId;
  final PlayerNotice? news;

  /// Berapa yang menunggu pengurus, untuk angka di lonceng.
  int get waiting => switch (kind) {
    ManagerNoticeKind.join ||
    ManagerNoticeKind.proof ||
    ManagerNoticeKind.refund ||
    ManagerNoticeKind.refundRequest => names.length,
    ManagerNoticeKind.unpaid || ManagerNoticeKind.plusEnding => 0,
    ManagerNoticeKind.news => news!.needsAction ? 1 : 0,
  };
}

/// Lebih dari ini yang minta gabung sekaligus dikabarkan jadi satu.
const _joinsApart = 3;

/// Kabar untuk pengurus PB yang sedang dibuka, dari yang terbaru. Semuanya
/// dihitung dari data yang sudah ada: permintaan gabung, bukti transfer, dan
/// pembatalan. [plus]: iuran yang belum lunas ikut diingatkan.
List<ManagerNotice> managerNotices(
  ManageState state,
  DateTime now, {
  List<JoinRequest> joins = const [],
  bool plus = false,
  DateTime? plusEnds,
  List<PlayerNotice> news = const [],
}) {
  final requests = [...joins]
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final out = <ManagerNotice>[
    if (requests.length > _joinsApart)
      ManagerNotice(
        kind: ManagerNoticeKind.join,
        title: _people([for (final r in requests) r.name]),
        message: 'Minta gabung PB-mu.',
        route: '/kelola/member',
        names: [for (final r in requests) r.name],
        at: requests.first.createdAt,
      )
    else
      for (final r in requests)
        ManagerNotice(
          kind: ManagerNoticeKind.join,
          title: r.name,
          message:
              'Minta gabung PB-mu. '
              '${r.level == null ? '' : 'Level ${r.level!.label}, '}'
              '${displayWhatsapp(r.whatsapp).replaceAll(' ', '\u00A0')}.',
          route: '/kelola/member',
          names: [r.name],
          at: r.createdAt,
          request: r,
        ),
    if (plus)
      for (final e in eventsWithUnpaid(state.events, now))
        ManagerNotice(
          kind: ManagerNoticeKind.unpaid,
          title: '${e.unpaidCount} orang belum bayar',
          message: 'Iuran ${sessionName(e)} belum lunas semua.',
          route: '/sesi/${e.id}/iuran',
          at: e.end,
          event: e,
          amount: e.outstanding,
        ),
    if (plusEnds != null)
      ManagerNotice(
        kind: ManagerNoticeKind.plusEnding,
        title: 'PB Plus hampir berakhir',
        message:
            'Berlaku sampai '
            '${formatLongDate(plusEnds).replaceAll(' ', '\u00A0')}. '
            'Perpanjang supaya fiturnya tetap jalan.',
        route: '/kelola/paket',
      ),
    for (final n in news)
      ManagerNotice(
        kind: ManagerNoticeKind.news,
        title: n.title,
        message: n.message,
        route: n.route,
        at: n.arrivalKnown ? n.arrived : null,
        news: n,
      ),
  ];

  for (final e in state.events) {
    final proofs = <(String, Due)>[];
    for (final MapEntry(key: id, value: due) in e.dues.entries) {
      final name = state.memberById(id)?.name ?? 'Member';
      if (due.awaitingCheck) proofs.add((id, due));
      final refund = due.refund;
      if (refund == null || !refund.pending) continue;
      final asked = refund.status == RefundStatus.diajukan;
      final reason = refund.reason?.trim() ?? '';
      out.add(
        ManagerNotice(
          kind: asked
              ? ManagerNoticeKind.refundRequest
              : ManagerNoticeKind.refund,
          title: name,
          message: asked
              ? 'Batal ikut ${sessionName(e)} dan minta uangnya kembali.'
                    '${reason.isEmpty ? '' : ' Alasannya: $reason.'}'
              : 'Batal ikut ${sessionName(e)}. Uangnya perlu dikembalikan.',
          route: '/kelola/pembatalan',
          names: [name],
          at: refund.cancelledAt,
          event: e,
          amount: due.moneyIn,
          memberId: id,
        ),
      );
    }
    if (proofs.isEmpty) continue;
    proofs.sort((a, b) => b.$2.proof!.sentAt.compareTo(a.$2.proof!.sentAt));
    final names = [
      for (final (id, _) in proofs) state.memberById(id)?.name ?? 'Member',
    ];
    out.add(
      ManagerNotice(
        kind: ManagerNoticeKind.proof,
        title: _people(names),
        message: 'Mengirim bukti transfer untuk ${sessionName(e)}.',
        route: '/sesi/${e.id}/iuran',
        names: names,
        at: proofs.first.$2.proof!.sentAt,
        event: e,
        amount: proofs.fold(0, (sum, p) => sum + p.$2.remaining),
        memberId: proofs.length == 1 ? proofs.single.$1 : null,
      ),
    );
  }

  // Yang waktunya tidak tercatat di atas, supaya tidak tenggelam.
  return out..sort((a, b) {
    final (at, bt) = (a.at, b.at);
    if (at == null || bt == null) return at == bt ? 0 : (at == null ? -1 : 1);
    return bt.compareTo(at);
  });
}

/// "Rina", atau "Rina dan 3 orang lain".
String _people(List<String> names) => names.length == 1
    ? names.single
    : '${names.first} dan ${names.length - 1} orang lain';

/// Judul dan isi notifikasi HP dari satu kabar. Null untuk yang tidak perlu
/// membunyikan HP dari sini. Kalimatnya sama dengan yang dikirim server.
({String title, String body})? managerAlertText(ManagerNotice n, String pb) {
  final first = n.names.firstOrNull;
  final many = n.names.length > 1;
  return switch (n.kind) {
    ManagerNoticeKind.join => (
      title: many
          ? '${n.names.length} orang mau gabung $pb 🏸'
          : '$first mau gabung $pb 🏸',
      body: many
          ? 'Terbaru dari $first. Terima atau tolak di app.'
          : 'Lihat dulu levelnya, lalu terima atau tolak.',
    ),
    ManagerNoticeKind.proof => (
      title: many
          ? '${n.names.length} bukti transfer menunggu dicek 💸'
          : '$first sudah transfer 💸',
      body: '$pb: cek bukti iuran ${sessionName(n.event!)}.',
    ),
    ManagerNoticeKind.refund => (
      title: '$first batal ikut',
      body:
          '$pb: kembalikan ${formatRupiah(n.amount)} untuk '
          '${sessionName(n.event!)}.',
    ),
    ManagerNoticeKind.refundRequest => (
      title: '$first minta uangnya kembali',
      body: '$pb: ${sessionName(n.event!)}. Setujui atau tolak di app.',
    ),
    _ => null,
  };
}
