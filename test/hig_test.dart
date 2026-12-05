import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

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
    await tester.pumpWidget(
      ProviderScope(
        overrides: [geocodingProvider.overrideWithValue(const FakeGeocoding())],
        child: const YukBadminApp(),
      ),
    );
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
    await pickLocation(tester);
    await tester.enterText(field('Nomor WhatsApp pengurus'), '081234567890');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buat sekarang'));
    await tester.pumpAndSettle();

    final state = c.read(manageProvider);
    expect(state.hasPb, isTrue);
    expect(state.pb!.name, 'PB Uji Cepat');
    // Kecamatan, wilayah, dan titik peta terisi dari kolom "Lokasi GOR".
    expect(state.pb!.district, 'Gubeng');
    expect(state.pb!.area, 'Surabaya Timur');
    expect(state.pb!.latitude, closeTo(-7.2795, 1e-6));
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

  group('aksen', () {
    Widget wrap(Widget child) => MaterialApp(
      theme: buildYbTheme(),
      home: Scaffold(body: child),
    );

    testWidgets('judul seksi punya penanda primary', (tester) async {
      await tester.pumpWidget(wrap(const YbSectionTitle('Tips')));
      final marker = find.byKey(const Key('yb-section-marker'));
      final deco = tester.widget<Container>(marker).decoration as BoxDecoration;
      expect(deco.color, YbColors.primary);
      expect(tester.getSize(marker), const Size(4, 18));
    });

    testWidgets('penanda bisa dimatikan', (tester) async {
      await tester.pumpWidget(
        wrap(const YbSectionTitle('Tips', marker: false)),
      );
      expect(find.byKey(const Key('yb-section-marker')), findsNothing);
    });

    testWidgets('layar kecil dan teks besar: judul seksi panjang tidak '
        'meluber', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        wrap(
          const YbSectionTitle(
            'Tips dan edukasi untuk pemain pemula',
            action: 'Lihat semua',
          ),
        ),
      );
      expect(find.byKey(const Key('yb-section-marker')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    for (final brightness in Brightness.values) {
      group('ikon baris (${brightness.name})', () {
        setUp(() => YbColors.use(brightness));
        tearDown(() => YbColors.use(Brightness.light));

        testWidgets('ikon baris dalam lingkaran primarySoft', (tester) async {
          await tester.pumpWidget(
            wrap(
              YbGroup(
                children: [
                  YbListRow(
                    title: 'Bantuan',
                    icon: Icons.help_outline_rounded,
                    onTap: () {},
                  ),
                ],
              ),
            ),
          );
          final circle = tester.widget<Container>(
            find.byKey(const Key('yb-row-icon')),
          );
          expect(
            (circle.decoration as BoxDecoration).color,
            YbColors.primarySoft,
          );
          final icon = tester.widget<Icon>(
            find.byIcon(Icons.help_outline_rounded),
          );
          expect(icon.color, YbColors.primary);
        });

        testWidgets('ikon baris status memakai warna status', (tester) async {
          await tester.pumpWidget(
            wrap(
              const YbGroup(
                children: [
                  YbListRow(
                    title: 'Lunas',
                    icon: Icons.check_rounded,
                    iconTone: YbTagTone.success,
                  ),
                ],
              ),
            ),
          );
          final circle = tester.widget<Container>(
            find.byKey(const Key('yb-row-icon')),
          );
          expect(
            (circle.decoration as BoxDecoration).color,
            YbColors.successSoft,
          );
          expect(
            tester.widget<Icon>(find.byIcon(Icons.check_rounded)).color,
            YbColors.success,
          );
        });
      });
    }
  });
}
