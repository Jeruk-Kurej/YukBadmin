import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';

void main() {
  Widget host(
    Widget child, {
    Size size = const Size(390, 844),
    double scale = 1,
  }) => MaterialApp(
    theme: buildYbTheme(),
    home: MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );

  Widget form() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const FormSection(1, 'Identitas toko', first: true),
      LabeledField(label: 'Nama toko', child: TextFormField()),
      const FormSection(2, 'Kontak dan lokasi'),
      LabeledField(
        label: 'Tahun berdiri',
        optional: true,
        child: TextFormField(),
      ),
      BottomActionBar(
        children: [
          Expanded(
            child: FilledButton(onPressed: () {}, child: const Text('Simpan')),
          ),
        ],
      ),
    ],
  );

  testWidgets('bagian bernomor dan tanda (opsional) tampil', (tester) async {
    await tester.pumpWidget(host(form()));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('Kontak dan lokasi'), findsOneWidget);
    expect(find.text('(opsional)'), findsOneWidget);
    expect(find.text('Tahun berdiri'), findsOneWidget);
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
  });

  test('tepi stiker tetap punya bayangan saat disalin atau dianimasikan', () {
    final border = YbStickerInputBorder(
      borderSide: const BorderSide(width: 1.5),
      borderRadius: BorderRadius.circular(8),
      shadowColor: const Color(0xFF000000),
    );
    expect(
      border.copyWith(borderSide: BorderSide.none).shadowOffset,
      const Offset(2, 3),
    );
    final mid =
        border.lerpFrom(const OutlineInputBorder(), 0.5)!
            as YbStickerInputBorder;
    expect(mid.shadowOffset, const Offset(1, 1.5));
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      host(form(), size: const Size(320, 640), scale: 1.3),
    );
    await tester.tap(find.byType(TextFormField).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
