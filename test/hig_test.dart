import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

void main() {
  group('nominal rupiah', () {
    TextEditingValue type(String text) => RupiahInputFormatter()
        .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text));

    test('diberi titik ribuan saat diketik', () {
      expect(type('12000').text, '12.000');
      expect(type('1500000').text, '1.500.000');
      expect(type('150').text, '150');
      expect(type('').text, '');
      // Hasil tetap terbaca sebagai angka.
      expect(parseRupiah(type('1250000').text), 1250000);
    });

    test('groupRupiah', () {
      expect(groupRupiah(0), '0');
      expect(groupRupiah(100000), '100.000');
    });
  });

  Future<ProviderContainer> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    return c;
  }

  Finder field(String label) => find.descendant(
    of: find.widgetWithText(LabeledField, label),
    matching: find.byType(TextFormField),
  );

  testWidgets('Daftarkan PB: langsung dibuat dari langkah pertama, sisanya '
      'diisi nanti', (tester) async {
    final c = await start(tester);
    c.read(routerProvider).push('/daftar-pb');
    await tester.pumpAndSettle();

    await tester.enterText(field('Nama PB'), 'PB Uji Cepat');
    await tester.enterText(field('Nama GOR atau lapangan'), 'GOR Uji');
    await tester.enterText(field('Kecamatan'), 'Gubeng');
    await tester.enterText(field('Nomor WhatsApp pengurus'), '081234567890');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buat sekarang'));
    await tester.pumpAndSettle();

    final state = c.read(manageProvider);
    expect(state.hasPb, isTrue);
    expect(state.pb!.name, 'PB Uji Cepat');
    // Nilai awal: semua level, iuran 0. Bisa dilengkapi nanti.
    expect(state.pb!.minLevel, Level.values.first);
    expect(state.pb!.maxLevel, Level.values.last);
    expect(state.pb!.feePerSession, 0);
  });

  testWidgets('Daftarkan PB: Buat sekarang tetap memeriksa profil', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).push('/daftar-pb');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buat sekarang'));
    await tester.pumpAndSettle();
    expect(c.read(manageProvider).hasPb, isFalse);
  });

  testWidgets('sakelar memakai CupertinoSwitch dan baris bisa diketuk', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).go('/akun');
    await tester.pumpAndSettle();
    final sw = find.byType(CupertinoSwitch);
    await tester.ensureVisible(sw.first);
    await tester.pumpAndSettle();
    final before = tester.widget<CupertinoSwitch>(sw.first).value;
    await tester.tap(find.text('Tampilkan profilku ke sesama member'));
    await tester.pumpAndSettle();
    expect(tester.widget<CupertinoSwitch>(sw.first).value, !before);
  });

  testWidgets('layar kecil dan teks besar: Daftarkan PB tidak meluber', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final c = await start(tester, size: const Size(320, 640));
    c.read(routerProvider).push('/daftar-pb');
    await tester.pumpAndSettle();
    expect(find.text('Buat sekarang'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
