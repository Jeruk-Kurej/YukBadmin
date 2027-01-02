import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/features/club/state/goers_providers.dart';

void main() {
  String line(List<String> names, int going, {bool mine = false}) =>
      goersLine(names, going: going, mine: mine);

  test('menyebut dua nama, sisanya jumlah', () {
    expect(
      line(['Andi', 'Citra', 'Dewi'], 8),
      'Andi, Citra, dan 6 lainnya ikut',
    );
    expect(
      line(['Andi', 'Citra'], 9, mine: true),
      'Kamu, Andi, dan 7 lainnya ikut',
    );
    expect(line(['Andi'], 2, mine: true), 'Kamu dan Andi ikut');
  });

  test('tanpa nama yang boleh tampil hanya jumlahnya', () {
    expect(line([], 0), 'Belum ada yang ikut');
    expect(line([], 8), '8 orang ikut');
    expect(line([], 1, mine: true), 'Baru kamu yang ikut');
    expect(line([], 5, mine: true), 'Kamu dan 4 lainnya ikut');
    expect(line(['Andi'], 1), 'Andi ikut');
  });
}
