import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/club/data/payment_info.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';

/// Bukti transfer yang menunggu dicek, seperti yang dilihat member di PB-ku.
void main() {
  final now = DateTime(2027, 1, 2, 14);

  SessionDue due(String id, int day, String path, {bool cancelled = false}) => (
    SessionEvent(
      id: id,
      title: 'Latihan rutin',
      start: DateTime(2026, 12, day, 19),
      durationMinutes: 180,
      venue: 'GOR Kertajaya',
    ),
    Due(
      amount: 30000,
      cancelledAt: cancelled ? now : null,
      proof: PaymentProof(path: path, sentAt: now),
    ),
  );

  test('satu transfer untuk beberapa sesi tampil sebagai satu bukti', () {
    final a = due('a', 2, 'pb/a/saya/170-bukti.jpg');
    final b = due('b', 9, 'pb/b/saya/180-bukti.jpg');
    final c = due('c', 16, 'pb/c/saya/170-bukti.jpg');
    expect(proofGroups([a, b, c]), [
      [a, c],
      [b],
    ]);
  });

  test('yang dibatalkan dipisah, karena aturan uangnya berbeda', () {
    final a = due('a', 2, '/x/170.jpg');
    final b = due('b', 9, '/y/170.jpg', cancelled: true);
    expect(proofGroups([a, b]), hasLength(2));
  });

  test('waktu kirim disebut dekat-dekat dulu, lalu tanggal lengkap', () {
    String text(DateTime at) => proofSentText(at, now);
    expect(text(DateTime(2027, 1, 2, 10, 15)), 'Dikirim hari ini, 10.15');
    expect(text(DateTime(2027, 1, 1, 23, 5)), 'Dikirim kemarin, 23.05');
    expect(text(DateTime(2026, 12, 30, 9)), 'Dikirim Rabu, 30 Desember 2026');
  });

  test('nama rekening tidak mengulang kata "Transfer"', () {
    String name(String info) => paymentWays(info).first.account;
    expect(name('Transfer BCA 1234567890 a.n. Hendra'), 'BCA a.n. Hendra');
    expect(name('BCA 1234567890'), 'BCA');
    // Ditulis pengurus dalam dua baris.
    expect(name('BCA 1234567890\na.n. Hendra'), 'BCA a.n. Hendra');
  });
}
