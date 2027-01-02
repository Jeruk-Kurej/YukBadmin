import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/smash_splash.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/core/widgets/mascot.dart';
import 'package:yukbadmin/features/auth/intro_page.dart';
import 'package:yukbadmin/features/auth/intro_posters.dart';
import 'package:yukbadmin/features/club/pages/session_ticket.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';
import 'package:yukbadmin/features/pb/pages/pb_card.dart';
import 'package:yukbadmin/main.dart';

/// Pengenalan saat app pertama kali dibuka.
void main() {
  late MemoryLocalStore store;

  // Huruf aslinya dimuat: huruf bawaan tes jauh lebih lebar, jadi tulisannya
  // turun baris lebih cepat daripada di HP.
  setUpAll(() async {
    final files = Directory('assets/fonts').listSync().whereType<File>();
    for (final (family, name) in [
      (YbFonts.isi, 'PlusJakartaSans'),
      (YbFonts.judul, 'BricolageGrotesque'),
      (YbFonts.skor, 'BarlowCondensed'),
    ]) {
      final loader = FontLoader(family);
      for (final f in files) {
        if (f.path.contains(name) && f.path.endsWith('.ttf')) {
          loader.addFont(
            Future.value(ByteData.sublistView(f.readAsBytesSync())),
          );
        }
      }
      await loader.load();
    }
  });

  setUp(() => store = MemoryLocalStore());

  // Dua kata terakhir judul disambung spasi khusus, jadi cukup awalnya.
  final first = find.textContaining('Temukan PB');
  final second = find.textContaining('Ikut sesi lebih');
  final third = find.textContaining('Urus PB');

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          introEnabledProvider.overrideWithValue(true),
        ],
        child: const YukBadminApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tiga slide, sambutan, lalu Masuk; tidak muncul lagi', (
    tester,
  ) async {
    await pumpApp(tester);
    expect(first, findsOneWidget);
    expect(find.text('Lewati'), findsOneWidget);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(second, findsOneWidget);

    // Bisa juga digeser.
    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(third, findsOneWidget);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Selamat datang di YukBadmin'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('diatur tiap PB, bukan YukBadmin'),
      200,
    );
    expect(
      find.textContaining('diatur tiap PB, bukan YukBadmin'),
      findsOneWidget,
    );

    // Kembali ke slide terakhir, lalu maju lagi.
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    expect(third, findsOneWidget);
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mulai'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk dengan email'), findsOneWidget);
    expect(store.read(CacheKeys.introSeen), 'true');

    // Dibuka ulang: langsung ke layar Masuk.
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester);
    expect(find.text('Masuk dengan email'), findsOneWidget);
    expect(first, findsNothing);
  });

  testWidgets('Lewati langsung ke layar Masuk', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk dengan email'), findsOneWidget);
    expect(store.read(CacheKeys.introSeen), 'true');
  });

  testWidgets('contoh di tiap poster adalah kartu asli app, tetapi diam', (
    tester,
  ) async {
    await pumpApp(tester);
    for (final (kind, text) in [
      (PbListCard, 'PB Garuda Muda'),
      (SessionTicket, '19.00–21.00'),
      (PbNumbers, 'Iuran lunas'),
    ]) {
      final card = find.descendant(
        of: find.byType(IntroPoster),
        matching: find.byType(kind),
      );
      expect(card, findsOneWidget, reason: '$kind');
      expect(
        find.descendant(of: card, matching: find.text(text)),
        findsOneWidget,
      );
      // Pembaca layar cukup membaca judul dan penjelasannya.
      expect(find.semantics.byLabel(RegExp(text)), findsNothing);
      // Menekannya tidak membuka apa pun.
      await tester.tapAt(tester.getCenter(card));
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('ketiga poster sama tinggi walau tulisannya beda panjang', (
    tester,
  ) async {
    // Kok yang meloncat digambar oleh dua poster, masing-masing separuh. Kalau
    // tingginya beda, kok terlihat patah di batas halaman.
    tester.platformDispatcher.textScaleFactorTestValue = 1.15;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester, size: const Size(360, 740));
    final heights = <double>{};
    for (var i = 0; i < 3; i++) {
      heights.add(tester.getSize(find.byType(IntroPoster)).height);
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
    }
    expect(heights, hasLength(1));
  });

  testWidgets('diam setelah kok mendarat, supaya HP lama tidak terus bekerja', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          introEnabledProvider.overrideWithValue(true),
          // Gerak berulang menyala seperti di app sungguhan.
          mascotLoopProvider.overrideWithValue(true),
        ],
        child: const YukBadminApp(),
      ),
    );
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    for (final title in [second, third]) {
      await tester.tap(find.text('Lanjut'));
      // Geserannya, lalu riak di tombolnya.
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(title, findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    }
  });

  testWidgets('kok dan kartu menunggu sampai pembuka terbuka', (tester) async {
    Widget page({required bool open}) => ProviderScope(
      overrides: [localStoreProvider.overrideWithValue(store)],
      child: MaterialApp(
        home: SplashGate(open: open, child: const IntroPage()),
      ),
    );
    double cardWidth() => tester.getRect(find.text('PB Garuda Muda')).width;

    await tester.pumpWidget(page(open: false));
    await tester.pump(const Duration(seconds: 3));
    expect(cardWidth(), 0);

    await tester.pumpWidget(page(open: true));
    await tester.pumpAndSettle();
    expect(cardWidth(), greaterThan(80));
  });

  testWidgets('layar kecil dan teks besar: keterangan tidak tertutup tombol', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // Bilah status dan tiga tombol Android ikut memakan tempat.
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
    await pumpApp(tester, size: const Size(320, 640));
    for (final body in [
      'Saring PB menurut level',
      'Lihat jadwal sesi',
      'Untuk pengurus',
    ]) {
      expect(
        tester.getRect(find.textContaining(body)).bottom,
        lessThan(tester.getRect(find.byType(FilledButton)).top),
        reason: body,
      );
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester, size: const Size(320, 640));
    for (var i = 0; i < 3; i++) {
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Selamat datang di YukBadmin'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Mulai'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk dengan Google'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('bergeser sendiri', () {
    /// Menunggu satu giliran, lalu geserannya selesai.
    Future<void> turn(WidgetTester tester) async {
      await tester.pump(introTurn);
      await tester.pumpAndSettle();
    }

    testWidgets('tiap beberapa detik, dan berhenti di slide terakhir', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(first, findsOneWidget, reason: 'jangan terlalu cepat');
      await turn(tester);
      expect(second, findsOneWidget);
      await turn(tester);
      expect(third, findsOneWidget);
      await turn(tester);
      await turn(tester);
      expect(third, findsOneWidget);
      expect(find.text('Selamat datang di YukBadmin'), findsNothing);
    });

    testWidgets('tombol Kembali mundur, lalu tidak bergeser sendiri lagi', (
      tester,
    ) async {
      await pumpApp(tester);
      expect(find.byTooltip('Kembali'), findsNothing);
      await turn(tester);
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(first, findsOneWidget);
      expect(find.byTooltip('Kembali'), findsNothing);
      await turn(tester);
      await turn(tester);
      expect(first, findsOneWidget);
    });

    testWidgets('digeser mundur juga menghentikannya', (tester) async {
      await pumpApp(tester);
      await turn(tester);
      expect(second, findsOneWidget);
      await tester.drag(find.byType(PageView), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(first, findsOneWidget);
      await turn(tester);
      await turn(tester);
      expect(first, findsOneWidget);
    });

    testWidgets('menunggu selama layar disentuh', (tester) async {
      await pumpApp(tester);
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(PageView)),
      );
      await turn(tester);
      await turn(tester);
      expect(first, findsOneWidget);
      await finger.up();
      await turn(tester);
      expect(second, findsOneWidget);
    });

    testWidgets('menunggu selama app di latar belakang', (tester) async {
      await pumpApp(tester);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump(introTurn * 2);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(first, findsOneWidget);
      await turn(tester);
      expect(second, findsOneWidget);
    });

    for (final (name, features) in [
      (
        'gerakan dikurangi',
        const FakeAccessibilityFeatures(disableAnimations: true),
      ),
      (
        'pembaca layar',
        const FakeAccessibilityFeatures(accessibleNavigation: true),
      ),
    ]) {
      testWidgets('tidak untuk $name', (tester) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue = features;
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        await pumpApp(tester);
        await turn(tester);
        await turn(tester);
        expect(first, findsOneWidget);
      });
    }
  });
}
