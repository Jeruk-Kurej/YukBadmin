import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/bar_chart.dart';

/// Tiga bulan lalu satu bulan perkiraan.
const _columns = [
  ChartColumn(label: 'Okt', note: '2026', values: [100, 40], spoken: 'Oktober'),
  ChartColumn(label: 'Nov', values: [0, 0], spoken: 'November'),
  ChartColumn(
    label: 'Des',
    values: [60, 20],
    expected: [40, 20],
    spoken: 'Desember',
  ),
  ChartColumn(
    label: 'Jan',
    note: '2027',
    values: [0, 0],
    expected: [90, 30],
    spoken: 'Januari, perkiraan',
  ),
];

class _Host extends StatefulWidget {
  const _Host({this.average});

  final (String, int)? average;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  int selected = 2;

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: YbBarChart(
          label: 'Grafik kas per bulan',
          series: [
            (name: 'Masuk', color: YbChart.first),
            (name: 'Keluar', color: YbChart.second),
          ],
          columns: _columns,
          selected: selected,
          onSelect: (i) => setState(() => selected = i),
          tickText: (v) => '$v',
          average: widget.average,
        ),
      ),
    ),
  );
}

void main() {
  group('angka sumbu', () {
    test('paling banyak empat garis dengan angka bulat', () {
      expect(chartTicks(0), [0, 1]);
      expect(chartTicks(1), [0, 1]);
      expect(chartTicks(12), [0, 5, 10, 15]);
      expect(chartTicks(20), [0, 10, 20]);
      expect(chartTicks(90000), [0, 50000, 100000]);
      expect(chartTicks(1340000), [0, 500000, 1000000, 1500000]);
      expect(chartTicks(3), [0, 1, 2, 3]);
    });

    test('rupiah ringkas', () {
      expect(compactRupiah(0), '0');
      expect(compactRupiah(500), '500');
      expect(compactRupiah(50000), '50 rb');
      expect(compactRupiah(1500000), '1,5 jt');
      expect(compactRupiah(2000000), '2 jt');
      expect(compactRupiah(1250000000), '1,25 M');
    });
  });

  testWidgets('menekan satu kolom memilihnya', (tester) async {
    await tester.pumpWidget(const _Host());
    await tester.pumpAndSettle();
    final box = tester.getRect(find.byKey(const Key('grafik-batang')));
    // Kolom terakhir ada di ujung kanan.
    await tester.tapAt(Offset(box.right - 10, box.center.dy));
    await tester.pumpAndSettle();
    final chart = tester.widget<YbBarChart>(find.byType(YbBarChart));
    expect(chart.selected, 3);
    // Menggeser jari ke kiri melewati kolom lain.
    await tester.dragFrom(
      Offset(box.right - 10, box.center.dy),
      Offset(-box.width, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<YbBarChart>(find.byType(YbBarChart)).selected, 0);
  });

  testWidgets('pembaca layar bisa membaca dan berpindah kolom', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const _Host());
    await tester.pumpAndSettle();
    final node = tester.getSemantics(
      find.bySemanticsLabel('Grafik kas per bulan'),
    );
    expect(node.value, 'Desember');
    expect(node.increasedValue, 'Januari, perkiraan');
    expect(node.decreasedValue, 'November');
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.increase,
        viewId: tester.view.viewId,
        nodeId: node.id,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<YbBarChart>(find.byType(YbBarChart)).selected, 3);
    handle.dispose();
  });

  testWidgets('keterangan warna, perkiraan, dan rata-rata tertulis', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host(average: ('Rata-rata 50', 50)));
    await tester.pumpAndSettle();
    for (final text in ['Masuk', 'Keluar', 'Perkiraan', 'Rata-rata 50']) {
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('muat di layar 320 dengan huruf 1,3', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(const _Host(average: ('Rata-rata 50', 50)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
