import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/club/data/payment_info.dart';

void main() {
  List<(String, String, String?)> read(String? s) => [
    for (final w in paymentWays(s)) (w.title, w.detail, w.copy),
  ];

  test('transfer dan tunai jadi dua baris pendek', () {
    expect(read('Transfer BCA 1234567890 a.n. Hendra, atau tunai saat sesi.'), [
      ('Transfer BCA', '1234567890 a.n. Hendra', '1234567890'),
      ('Tunai', 'Saat sesi', null),
    ]);
  });

  test('beberapa rekening dan dompet digital', () {
    expect(read('BCA: 123-456-7890 atas nama Bryan\nGoPay 0812 3456 7890'), [
      ('BCA', '123-456-7890 a.n. Bryan', '1234567890'),
      ('GoPay', '0812 3456 7890', '081234567890'),
    ]);
    expect(read('tunai'), [('Tunai', 'Langsung ke pengurus', null)]);
  });

  test('tulisan yang tidak dikenali tampil utuh, tidak ada yang hilang', () {
    const text = 'Transfer BCA 1234567890, paling lambat H-1 lewat Bu Sari';
    expect(read(text), [('Cara transfer', text, text)]);
  });

  test('kosong', () {
    expect(paymentWays(null), isEmpty);
    expect(paymentWays('  '), isEmpty);
  });
}
