import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/platform.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/slider_shapes.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/action_sheet.dart';
import 'package:yukbadmin/core/widgets/delete_button.dart';
import 'package:yukbadmin/core/widgets/select_mark.dart';
import 'package:yukbadmin/core/widgets/time_wheel.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

const ios = TargetPlatformVariant({TargetPlatform.iOS});
const android = TargetPlatformVariant({TargetPlatform.android});
const both = TargetPlatformVariant({
  TargetPlatform.iOS,
  TargetPlatform.android,
});

/// Satu app, dua gaya: iPhone mengikuti HIG, Android mengikuti Material 3.
void main() {
  // Font asli, supaya lebar tulisan sama dengan di HP.
  setUpAll(() async {
    final loader = FontLoader(YbFonts.isi);
    for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
      if (f.path.contains('PlusJakartaSans')) {
        loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
      }
    }
    await loader.load();
  });

  Future<ProviderContainer> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mapTilesEnabledProvider.overrideWithValue(false)],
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

  Future<void> pumpOn(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: buildYbTheme(),
      home: Scaffold(body: Center(child: child)),
    ),
  );

  /// Membuka [open] dari tombol dan mengembalikan hasilnya lewat daftar.
  Future<List<T>> opened<T>(
    WidgetTester tester,
    Future<T> Function(BuildContext) open,
  ) async {
    final results = <T>[];
    await pumpOn(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => results.add(await open(context)),
          child: const Text('Buka'),
        ),
      ),
    );
    await tester.tap(find.text('Buka'));
    await tester.pumpAndSettle();
    return results;
  }

  group('tema', () {
    testWidgets('transisi, riak, dan slider iOS', (tester) async {
      final t = buildYbTheme();
      expect(t.splashFactory, NoSplash.splashFactory);
      expect(t.sliderTheme.thumbShape, isA<YbCapsuleThumb>());
      expect(ybMinTap, 44);
    }, variant: ios);

    testWidgets('transisi, riak, dan slider Android', (tester) async {
      final t = buildYbTheme();
      expect(t.splashFactory, isNot(NoSplash.splashFactory));
      expect(t.sliderTheme.thumbShape, isNot(isA<YbCapsuleThumb>()));
      expect(ybMinTap, 48);
    }, variant: android);

    test('tiap platform memakai transisi halamannya sendiri', () {
      final b = buildYbTheme().pageTransitionsTheme.builders;
      expect(b[TargetPlatform.iOS], isA<CupertinoPageTransitionsBuilder>());
      expect(
        b[TargetPlatform.android],
        isA<PredictiveBackPageTransitionsBuilder>(),
      );
    });

    testWidgets('ikon bilah navigasi Android kontras dengan latarnya', (
      tester,
    ) async {
      await start(tester);
      final style = SystemChrome.latestStyle!;
      expect(style.statusBarIconBrightness, Brightness.light);
      expect(style.systemNavigationBarIconBrightness, Brightness.dark);
      expect(style.systemNavigationBarColor, Colors.transparent);
    }, variant: android);

    testWidgets('warna Android ikut berganti saat HP pindah ke gelap', (
      tester,
    ) async {
      addTearDown(() => YbColors.use(Brightness.light));
      await start(tester);
      Color? bar() =>
          NavigationBarTheme.of(tester.element(find.byType(NavigationBar)))
              .backgroundColor;
      expect(bar(), YbPalette.light.surface);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(bar(), YbPalette.dark.surface);
    }, variant: android);

    testWidgets('Kurangi Gerakan di iPhone mematikan animasi app', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      await start(tester);
      expect(
        MediaQuery.disableAnimationsOf(tester.element(find.byType(YbTabBar))),
        isTrue,
      );
    }, variant: ios);
  });

  group('tab bar', () {
    testWidgets('Android: NavigationBar dengan ikon Material, tanpa buram', (
      tester,
    ) async {
      final c = await start(tester);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(YbTabBar),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      final icons = tester.widgetList<Icon>(
        find.descendant(of: find.byType(YbTabBar), matching: find.byType(Icon)),
      );
      for (final icon in icons) {
        expect(icon.icon!.fontFamily, 'MaterialIcons');
      }
      await tester.tap(
        find.descendant(of: find.byType(YbTabBar), matching: find.text('Akun')),
      );
      await tester.pumpAndSettle();
      expect(c.read(routerProvider).state.matchedLocation, '/akun');
    }, variant: android);

    testWidgets('iOS: kaca mengambang', (tester) async {
      await start(tester);
      expect(find.byType(NavigationBar), findsNothing);
      expect(
        find.descendant(
          of: find.byType(YbTabBar),
          matching: find.byType(BackdropFilter),
        ),
        findsOneWidget,
      );
    }, variant: ios);

    testWidgets('layar kecil dan teks besar: tulisan tab tidak terpotong', (
      tester,
    ) async {
      await start(tester, size: const Size(320, 640), textScale: 1.3);
      expect(tester.takeException(), isNull);
      final bar = tester.getRect(find.byType(YbTabBar));
      final label = tester.getRect(
        find.descendant(
          of: find.byType(YbTabBar),
          matching: find.text('Perlengkapan'),
        ),
      );
      expect(label.bottom, lessThanOrEqualTo(bar.bottom));
      expect(label.height, lessThan(24), reason: 'tetap satu baris');
    }, variant: both);

    testWidgets('menekan tab aktif menggulir halaman ke atas', (tester) async {
      await start(tester);
      final list = find.byType(Scrollable).first;
      await tester.drag(list, const Offset(0, -500));
      await tester.pumpAndSettle();
      final position = tester.state<ScrollableState>(list).position;
      expect(position.pixels, greaterThan(100));
      await tester.tap(
        find.descendant(
          of: find.byType(YbTabBar),
          matching: find.text('Beranda'),
        ),
      );
      await tester.pumpAndSettle();
      expect(position.pixels, 0);
    }, variant: both);
  });

  group('kontrol', () {
    testWidgets('sakelar', (tester) async {
      var on = false;
      await pumpOn(
        tester,
        StatefulBuilder(
          builder: (context, set) => YbSwitchTile(
            title: const Text('Uji'),
            value: on,
            onChanged: (v) => set(() => on = v),
          ),
        ),
      );
      expect(
        find.byType(CupertinoSwitch),
        ybIos ? findsOneWidget : findsNothing,
      );
      expect(find.byType(Switch), ybIos ? findsNothing : findsOneWidget);
      await tester.tap(find.text('Uji'));
      await tester.pumpAndSettle();
      expect(on, isTrue);
    }, variant: both);

    testWidgets('indikator memuat', (tester) async {
      await pumpOn(tester, const YbLoading());
      expect(
        find.byType(CupertinoActivityIndicator),
        ybIos ? findsOneWidget : findsNothing,
      );
      expect(
        find.byType(CircularProgressIndicator),
        ybIos ? findsNothing : findsOneWidget,
      );
      expect(find.bySemanticsLabel('Memuat'), findsOneWidget);
    }, variant: both);

    testWidgets('tombol kembali bulat dengan ikon platform', (tester) async {
      await pumpOn(
        tester,
        const SizedBox(width: 390, child: YbFormHeader(title: 'Uji')),
      );
      expect(
        find.byIcon(ybIos ? CupertinoIcons.back : Icons.arrow_back_rounded),
        findsOneWidget,
      );
      final circle = tester.getSize(
        find.descendant(
          of: find.byType(YbBackButton),
          matching: find.byType(Material),
        ),
      );
      expect(circle.width, circle.height);
    }, variant: both);

    testWidgets('judul halaman di tengah di kedua platform', (tester) async {
      await pumpOn(
        tester,
        const SizedBox(width: 390, child: YbFormHeader(title: 'Uji')),
      );
      final dx = tester.getCenter(find.text('Uji')).dx;
      expect(dx, closeTo(400, 2));
    }, variant: both);

    testWidgets('judul bilah ringkas di tengah setelah digulir', (
      tester,
    ) async {
      for (final back in [false, true]) {
        await pumpOn(
          tester,
          YbCollapsingTitle(
            key: ValueKey(back),
            title: 'Uji ringkas',
            back: back,
            child: ListView(children: const [SizedBox(height: 3000)]),
          ),
        );
        await tester.drag(find.byType(ListView), const Offset(0, -300));
        await tester.pumpAndSettle();
        final title = find.text('Uji ringkas', findRichText: true);
        expect(tester.getCenter(title).dx, closeTo(400, 2), reason: '$back');
      }
    }, variant: both);

    testWidgets('lembar pilihan mengembalikan nilai yang sama', (tester) async {
      final got = await opened<String?>(
        tester,
        (context) => showYbActionSheet<String>(
          context,
          title: 'Foto',
          message: 'Pilih sumber.',
          actions: const [
            (label: 'Kamera', icon: Icons.photo_camera_outlined, value: 'k'),
            (label: 'Hapus foto', icon: YbDeleteButton.icon, value: 'h'),
          ],
          destructiveValue: 'h',
        ),
      );
      expect(
        find.byType(CupertinoActionSheet),
        ybIos ? findsOneWidget : findsNothing,
      );
      expect(find.byType(ListTile), ybIos ? findsNothing : findsNWidgets(2));
      // iPhone menaruh pilihan merah paling atas dan tanpa ikon; Android
      // menaruhnya di bawah, tiap baris berikon.
      final red = tester.getCenter(find.text('Hapus foto')).dy;
      final plain = tester.getCenter(find.text('Kamera')).dy;
      expect(red, ybIos ? lessThan(plain) : greaterThan(plain));
      for (final icon in [Icons.photo_camera_outlined, YbDeleteButton.icon]) {
        expect(find.byIcon(icon), ybIos ? findsNothing : findsOneWidget);
      }
      expect(
        tester.widget<Text>(find.text('Hapus foto')).style!.color,
        YbColors.error,
      );
      expect(
        tester.widget<Text>(find.text('Kamera')).style!.color,
        isNot(YbColors.error),
      );
      await tester.tap(find.text('Kamera'));
      await tester.pumpAndSettle();
      expect(got, ['k']);
    }, variant: both);

    testWidgets('pemilih jam', (tester) async {
      final got = await opened<int?>(
        tester,
        (context) => showYbTimeWheel(
          context,
          title: 'Jam mulai',
          initialMinutes: 19 * 60 + 5,
        ),
      );
      expect(
        find.byType(CupertinoDatePicker),
        ybIos ? findsOneWidget : findsNothing,
      );
      expect(
        find.byType(TimePickerDialog),
        ybIos ? findsNothing : findsOneWidget,
      );
      expect(find.text('Jam mulai'), findsOneWidget);
      // 24 jam: tidak ada AM/PM.
      expect(find.text('AM'), findsNothing);
      await tester.tap(find.text(ybIos ? 'Selesai' : 'OK'));
      await tester.pumpAndSettle();
      expect(got, [19 * 60 + 5]);
    }, variant: both);

    testWidgets('dialog tanya', (tester) async {
      final got = await opened<bool>(
        tester,
        (context) => confirmDestructive(
          context,
          title: 'Hapus member?',
          message: 'Data tidak bisa dikembalikan.',
          confirmLabel: 'Hapus',
        ),
      );
      expect(find.byType(AlertDialog), ybIos ? findsNothing : findsOneWidget);
      // Menekan di luar: alert iOS tetap terbuka, dialog Android tertutup.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Hapus member?'), ybIos ? findsOneWidget : findsNothing);
      if (ybIos) {
        await tester.tap(find.text('Hapus'));
        await tester.pumpAndSettle();
      }
      expect(got, [ybIos]);
    }, variant: both);

    testWidgets('tombol dialog yang panjang bertumpuk, tidak terpotong', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await opened<bool>(
        tester,
        (context) => confirmProceed(
          context,
          title: 'Batalkan pendaftaran?',
          message: 'Isian yang sudah dibuat akan hilang.',
          confirmLabel: 'Batalkan pendaftaran',
        ),
      );
      expect(tester.takeException(), isNull);
      final yes = tester.getRect(find.text('Batalkan pendaftaran'));
      final no = tester.getRect(find.text('Batal'));
      expect(yes.overlaps(no), isFalse);
      expect((yes.center.dy - no.center.dy).abs(), greaterThan(30));
      expect(yes.right, lessThanOrEqualTo(320));
      expect(yes.left, greaterThanOrEqualTo(0));
    }, variant: both);

    testWidgets('chip dan segmen: area sentuh dan aksi pembaca layar', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpOn(
        tester,
        SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              YbChoiceChip(label: 'Malam', selected: true, onTap: () {}),
              YbChoiceChip(
                label: 'F',
                round: true,
                selected: false,
                onTap: () {},
              ),
              YbSegmented<int>(
                options: const [(1, 'Ikut', null), (2, 'Tidak ikut', null)],
                selected: 1,
                onChanged: (_) {},
              ),
              YbHeroChip(icon: Icons.star, label: 'Pemula', onTap: () {}),
            ],
          ),
        ),
      );
      for (final label in ['Malam', 'F', 'Ikut', 'Tidak ikut', 'Pemula']) {
        final node = tester.getSemantics(find.bySemanticsLabel(label));
        expect(
          node.getSemanticsData().hasAction(SemanticsAction.tap),
          isTrue,
          reason: label,
        );
        expect(node.rect.height, greaterThanOrEqualTo(ybMinTap), reason: label);
      }
      semantics.dispose();
    }, variant: both);

    testWidgets('tujuh kotak sebaris di 360 dp, celahnya ikut bisa ditekan', (
      tester,
    ) async {
      const days = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
      final taps = <String>[];
      Widget chips(double textScale) => MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: SizedBox(
          width: 360 - 32,
          child: YbEqualChips(
            children: [
              for (final day in days)
                YbChoiceChip(
                  label: day,
                  round: true,
                  selected: false,
                  onTap: () => taps.add(day),
                ),
            ],
          ),
        ),
      );
      double top(String day) => tester.getCenter(find.text(day)).dy;

      await pumpOn(tester, chips(1));
      expect({for (final day in days) top(day)}, hasLength(1));
      // Tepat di sebelah kiri tengah celah antara Sen dan Sel.
      final between =
          (tester.getCenter(find.text('Sen')) +
              tester.getCenter(find.text('Sel'))) /
          2;
      await tester.tapAt(between - const Offset(2, 0));
      await tester.tapAt(between + const Offset(2, 0));
      expect(taps, ['Sen', 'Sel']);

      // Tulisan besar: empat di atas, tiga di bawah.
      await pumpOn(tester, chips(2));
      expect(top('Kam'), top('Sen'));
      expect(top('Jum'), greaterThan(top('Sen')));
      expect(tester.takeException(), isNull);
    }, variant: both);

    testWidgets('tanda pilihan: centang di iPhone, radio atau kotak di '
        'Android', (tester) async {
      Future<IconData?> mark({required bool selected, bool single = false}) =>
          pumpOn(
            tester,
            SelectMark(selected: selected, single: single),
          ).then((_) => tester.widget<Icon>(find.byType(Icon)).icon);
      expect(
        await mark(selected: true, single: true),
        ybIos ? Icons.check_circle_rounded : Icons.radio_button_checked_rounded,
      );
      expect(
        await mark(selected: true),
        ybIos ? Icons.check_circle_rounded : Icons.check_box_rounded,
      );
      expect(
        await mark(selected: false),
        ybIos
            ? Icons.radio_button_unchecked_rounded
            : Icons.check_box_outline_blank_rounded,
      );
    }, variant: both);
  });

  testWidgets('menekan bagian kosong menutup papan ketik', (tester) async {
    final c = await start(tester);
    c.read(routerProvider).go('/cari');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(find.text('Cari PB').first);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);
  }, variant: both);

  test('semua lembar bawah menutupi menu bawah', () {
    // Tanpa useRootNavigator, lembar yang dibuka dari layar tab berhenti di
    // atas menu bawah dan menunya tetap bisa ditekan.
    final missing = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      for (final call in RegExp(
        r'showModalBottomSheet(<[^(]*>)?\(',
      ).allMatches(source)) {
        final args = source.substring(call.end).split('builder:').first;
        if (!args.contains('useRootNavigator: true')) missing.add(file.path);
      }
    }
    expect(missing, isEmpty);
  });
}
