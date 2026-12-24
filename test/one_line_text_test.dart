import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/widgets/fit_text.dart';

/// Tanggal dan jam di kartu iuran. Di tes, tiap huruf selebar ukuran hurufnya:
/// 30 huruf berukuran 10 butuh lebar 300.
void main() {
  const date = 'Selasa, 8 Desember 2026, 19–21.';

  Future<Text> show(WidgetTester tester, double width, {double scale = 1}) {
    return tester
        .pumpWidget(
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                child: SizedBox(
                  width: width,
                  child: const YbOneLine(date, style: TextStyle(fontSize: 10)),
                ),
              ),
            ),
          ),
        )
        .then((_) => tester.widget<Text>(find.byType(Text)));
  }

  double lines(WidgetTester tester) => tester.getSize(find.byType(Text)).height;

  testWidgets('muat: ukurannya tetap', (tester) async {
    final text = await show(tester, date.length * 10 + 5);
    expect(text.style!.fontSize, 10);
    expect(lines(tester), 10);
  });

  testWidgets('hampir muat: mengecil sedikit, tetap satu baris', (
    tester,
  ) async {
    final text = await show(tester, date.length * 9.2);
    expect(text.data, date);
    expect(text.style!.fontSize, closeTo(9.2, 0.1));
    expect(lines(tester), lessThan(10));
  });

  testWidgets('tidak muat: turun baris, tidak mengecil, jam tidak patah', (
    tester,
  ) async {
    final text = await show(tester, 200);
    expect(text.style!.fontSize, 10);
    expect(text.semanticsLabel, date);
    expect(lines(tester), 20);
    expect(text.data, contains('19\u2060–\u206021.'));
  });

  testWidgets('huruf HP dibesarkan: tidak dikecilkan lagi', (tester) async {
    await show(tester, date.length * 10 + 5, scale: 1.3);
    expect(lines(tester), 26);
  });
}
