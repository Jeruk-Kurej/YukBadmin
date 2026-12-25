import 'package:flutter/cupertino.dart' show CupertinoSwitch;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/slider_shapes.dart';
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
    await pickLocation(tester);
    await renameVenue(tester, 'GOR Uji');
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

  testWidgets('sakelar memakai CupertinoSwitch dan baris bisa ditekan', (
    tester,
  ) async {
    final c = await start(tester);
    c.read(routerProvider).go('/akun');
    await tester.pumpAndSettle();
    final sw = find.byType(CupertinoSwitch);
    await tester.ensureVisible(sw.first);
    await tester.pumpAndSettle();
    final before = tester.widget<CupertinoSwitch>(sw.first).value;
    await tester.tap(find.text('Profilku terlihat member lain'));
    await tester.pumpAndSettle();
    expect(tester.widget<CupertinoSwitch>(sw.first).value, !before);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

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

    testWidgets('judul seksi tanpa batang hiasan (gaya HIG)', (tester) async {
      await tester.pumpWidget(wrap(const YbSectionTitle('Tips')));
      expect(find.byKey(const Key('yb-section-marker')), findsNothing);
      expect(find.bySemanticsLabel('Tips'), findsOneWidget);
    });

    for (final brightness in Brightness.values) {
      testWidgets('kartu bertepi tegas tanpa bayangan (${brightness.name})', (
        tester,
      ) async {
        YbColors.use(brightness);
        addTearDown(() => YbColors.use(Brightness.light));
        await tester.pumpWidget(
          wrap(
            const Column(
              children: [
                YbCard(child: Text('Kartu')),
                YbGroup(children: [Text('Baris')]),
              ],
            ),
          ),
        );
        for (final type in [YbCard, YbGroup]) {
          final card = find.byType(type);
          final shape =
              tester
                      .widget<Material>(
                        find
                            .descendant(
                              of: card,
                              matching: find.byType(Material),
                            )
                            .first,
                      )
                      .shape!
                  as RoundedRectangleBorder;
          expect(shape.side, BorderSide(color: YbDepth.popEdge, width: 1.5));
          final shadows = tester
              .widgetList<DecoratedBox>(
                find.descendant(of: card, matching: find.byType(DecoratedBox)),
              )
              .map((w) => w.decoration)
              .whereType<BoxDecoration>()
              .where((d) => d.boxShadow?.isNotEmpty ?? false);
          expect(shadows, isEmpty, reason: '$type');
        }
      });

      testWidgets('kartu formulir bergaris rambut; bayangan hanya di mode '
          'terang (${brightness.name})', (tester) async {
        YbColors.use(brightness);
        addTearDown(() => YbColors.use(Brightness.light));
        await tester.pumpWidget(
          wrap(
            const Column(
              children: [
                YbCard(look: YbCardLook.soft, child: Text('Kartu')),
                YbGroup(look: YbCardLook.soft, children: [Text('Baris')]),
              ],
            ),
          ),
        );
        BorderSide side(Finder of) =>
            ((tester
                        .widget<Material>(
                          find
                              .descendant(
                                of: of,
                                matching: find.byType(Material),
                              )
                              .first,
                        )
                        .shape!)
                    as RoundedRectangleBorder)
                .side;
        expect(side(find.byType(YbCard)).color, YbColors.line);
        expect(side(find.byType(YbGroup)).color, YbColors.line);

        final box = tester.widget<DecoratedBox>(
          find
              .descendant(
                of: find.byType(YbCard),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        final shadows = (box.decoration as BoxDecoration).boxShadow ?? [];
        expect(shadows.isEmpty, brightness == Brightness.dark);
        // Daftar berkelompok tetap datar seperti Settings iOS.
        final groupShadows = tester
            .widgetList<DecoratedBox>(
              find.descendant(
                of: find.byType(YbGroup),
                matching: find.byType(DecoratedBox),
              ),
            )
            .map((w) => w.decoration)
            .whereType<BoxDecoration>()
            .where((d) => d.boxShadow?.isNotEmpty ?? false);
        expect(groupShadows, isEmpty);
      });
    }

    testWidgets('slider gaya iOS: pegangan kapsul, tanpa label melayang', (
      tester,
    ) async {
      var value = 10.0;
      var range = const RangeValues(0, 100);
      await tester.pumpWidget(
        wrap(
          StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                Slider(
                  max: 80,
                  divisions: 8,
                  value: value,
                  onChanged: (v) => setState(() => value = v),
                ),
                RangeSlider(
                  max: 100,
                  divisions: 4,
                  values: range,
                  onChanged: (v) => setState(() => range = v),
                ),
              ],
            ),
          ),
        ),
      );
      final theme = SliderTheme.of(tester.element(find.byType(Slider)));
      expect(theme.thumbShape, isA<YbCapsuleThumb>());
      expect(theme.rangeThumbShape, isA<YbCapsuleRangeThumb>());
      expect(theme.showValueIndicator, ShowValueIndicator.never);
      final thumb = theme.thumbShape!.getPreferredSize(true, true);
      expect(thumb.width, greaterThan(thumb.height));
      // Area sentuh tetap 44 pt walau pegangannya 24 pt.
      expect(
        tester.getSize(find.byType(Slider)).height,
        greaterThanOrEqualTo(44),
      );

      await tester.drag(find.byType(Slider), const Offset(120, 0));
      await tester.pumpAndSettle();
      expect(value, greaterThan(10));
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    for (final (width, text) in [(320.0, 1.3), (320.0, 2.0)]) {
      testWidgets('judul seksi panjang dan tautannya muat di ${width.round()} '
          'dengan huruf $text', (tester) async {
        tester.view.physicalSize = Size(width, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(
          wrap(
            const YbSectionTitle(
              'Tips dan edukasi untuk pemain pemula',
              action: 'Lihat semua',
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      });
    }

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
