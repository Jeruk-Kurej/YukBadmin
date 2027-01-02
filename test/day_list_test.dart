import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';

void main() {
  test('daftar hari dibaca seperti kalimat, urut dari Senin', () {
    expect(dayList(const []), '');
    expect(dayList([6]), 'Sabtu');
    expect(dayList([6, 3]), 'Rabu dan Sabtu');
    expect(dayList([5, 1, 3]), 'Senin, Rabu, dan Jumat');
    // Empat ke atas disingkat supaya tetap sebaris.
    expect(dayList([1, 2, 3, 4]), 'Sen, Sel, Rab, dan Kam');
    expect(dayList([1, 2, 3, 4, 5, 6, 7]), 'Setiap hari');
  });
}
