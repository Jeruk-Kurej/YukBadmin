import '../../manage/data/manage_models.dart' show formatLongDate;
import '../../moderation/data/moderation.dart';
import '../../payment/payment.dart';
import '../../payment/payment_log.dart';
import '../widgets/admin_widgets.dart' show inDaysText;
import 'admin_seen.dart';

/// Jenis perubahan di sebuah PB yang perlu admin tahu.
enum PbNewsKind { upgraded, renewed, registered, ending }

/// Satu kejadian di riwayat PB.
typedef PbEvent = ({PbNewsKind kind, DateTime at, PaymentRecord? payment});

bool isPbPlus(PaymentKind kind) =>
    kind == PaymentKind.pbPlusBulan || kind == PaymentKind.pbPlusTahun;

/// "1 bulan" atau "1 tahun".
String plusLength(PaymentKind kind) =>
    kind == PaymentKind.pbPlusTahun ? '1 tahun' : '1 bulan';

/// Riwayat satu PB dari yang terbaru: pembayaran PB Plus yang lunas, lalu hari
/// terdaftarnya.
List<PbEvent> pbHistory(AdminPb pb, List<PaymentRecord> payments) {
  final paid = [
    for (final p in payments)
      if (p.refId == pb.id &&
          isPbPlus(p.kind) &&
          p.status == PaymentStatus.lunas)
        p,
  ]..sort((a, b) => _paidAt(a).compareTo(_paidAt(b)));
  return [
    if (pb.createdAt case final at?)
      (kind: PbNewsKind.registered, at: at, payment: null),
    for (final (i, p) in paid.indexed)
      (
        kind: i == 0 ? PbNewsKind.upgraded : PbNewsKind.renewed,
        at: _paidAt(p),
        payment: p,
      ),
  ]..sort((a, b) => b.at.compareTo(a.at));
}

DateTime _paidAt(PaymentRecord p) => p.paidAt ?? p.createdAt;

/// Yang berubah dalam tujuh hari terakhir, atau PB Plus yang habis dalam tujuh
/// hari ke depan. Null kalau tidak ada.
PbEvent? pbNews(
  AdminPb pb,
  List<PaymentRecord> payments,
  DateTime? plusUntil,
  DateTime now,
) {
  final last = pbHistory(pb, payments).firstOrNull;
  if (last != null && isRecent(last.at, now)) return last;
  if (plusUntil != null &&
      plusUntil.isAfter(now) &&
      plusUntil.difference(now) <= adminNewsWindow) {
    return (kind: PbNewsKind.ending, at: plusUntil, payment: null);
  }
  return null;
}

extension PbNewsText on PbEvent {
  /// Label pendek di baris daftar.
  String label(DateTime now) => switch (kind) {
    PbNewsKind.upgraded => 'Naik ke PB Plus',
    PbNewsKind.renewed => 'Plus diperpanjang',
    PbNewsKind.registered => 'Baru terdaftar',
    PbNewsKind.ending => 'Plus habis ${inDaysText(at, now)}',
  };

  /// Judul di halaman detail dan riwayatnya.
  String title(DateTime now) => switch (kind) {
    PbNewsKind.upgraded => 'Naik ke PB Plus',
    PbNewsKind.renewed => 'PB Plus diperpanjang',
    PbNewsKind.registered => 'PB terdaftar',
    PbNewsKind.ending => 'PB Plus habis ${inDaysText(at, now)}',
  };

  /// Yang dipakai untuk titik biru. PB Plus yang mau habis bukan kabar baru,
  /// jadi berlencana jam.
  bool get isNews => kind != PbNewsKind.ending;

  String dateText() => formatLongDate(at);
}
