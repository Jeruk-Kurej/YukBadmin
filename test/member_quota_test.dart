import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/payment/payment.dart';
import 'package:yukbadmin/features/payment/purchase_channel.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'page_walk.dart' show loadAppFonts;
import 'test_helpers.dart';

final _now = DateTime(2026, 12, 20, 10);

/// PB Gratis dibatasi 35 member aktif. Kuota yang lebih besar dari itu
/// menawarkan PB Plus saat mendaftar, dan tidak pernah dipasang begitu saja.
void main() {
  setUpAll(loadAppFonts);

  Future<ProviderContainer> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    PurchaseChannel channel = PurchaseChannel.inApp,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          nowProvider.overrideWithValue(() => _now),
          geocodingProvider.overrideWithValue(const FakeGeocoding()),
          purchaseChannelProvider(PaymentKind.pbPlusBulan)
              .overrideWithValue(channel),
        ],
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

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.descendant(
    of: find.widgetWithText(LabeledField, label),
    matching: find.byType(TextFormField),
  );

  Future<void> type(WidgetTester tester, String label, String text) async {
    await tester.ensureVisible(field(label));
    await tester.pumpAndSettle();
    await tester.enterText(field(label), text);
    await tester.pumpAndSettle();
  }

  /// Mengisi dua langkah pertama, lalu membuka langkah "Periksa".
  Future<void> register(WidgetTester tester, String quota) async {
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(routerProvider).go('/daftar-pb');
    await tester.pumpAndSettle();
    await type(tester, 'Nama PB', 'PB Besar');
    await pickLocation(tester);
    await type(tester, 'Nomor WhatsApp pengurus', '081234567890');
    await tap(tester, find.text('Lanjut'));
    await tap(tester, find.text('C'));
    await type(tester, 'Iuran per sesi', '30000');
    await type(tester, 'Kuota member', quota);
  }

  group('Daftarkan PB', () {
    testWidgets('di atas batas: PB Plus ditawarkan, lalu langsung ke '
        'halaman paketnya', (tester) async {
      final c = await start(tester);
      await register(tester, '35');
      expect(find.text('PB Gratis sampai 35 member aktif.'), findsOneWidget);
      await type(tester, 'Kuota member', '60');
      expect(
        find.text('Di atas 35 member perlu PB Plus. Paketnya dipilih nanti.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Pilih paket'), findsOneWidget);
      expect(find.textContaining('kuota 60 member'), findsOneWidget);
      expect(find.text('Rp49.000'), findsOneWidget);
      expect(find.text('Kuota 60 member'), findsOneWidget);
      expect(find.text('Kuota 35 member'), findsOneWidget);
      await tap(tester, find.text('Daftarkan PB'));
      expect(c.read(manageProvider).pb!.quota, 60);
      expect(find.text('Naik ke PB Plus'), findsOneWidget);
      // Kembali dari halaman paket sampai di Beranda pengurus.
      c.read(routerProvider).pop();
      await tester.pumpAndSettle();
      expect(find.text('PB Besar'), findsWidgets);
      expect(find.text('Daftarkan PB'), findsNothing);
    });

    testWidgets('memilih PB Gratis: kuotanya jadi 35, tidak diarahkan ke '
        'pembayaran', (tester) async {
      final c = await start(tester);
      await register(tester, '60');
      await tap(tester, find.text('Lanjut'));
      await tap(tester, find.text('PB Gratis'));
      expect(find.textContaining('kuota 35 member'), findsOneWidget);
      await tap(tester, find.text('Daftarkan PB'));
      expect(c.read(manageProvider).pb!.quota, 35);
      expect(find.text('Naik ke PB Plus'), findsNothing);
    });

    testWidgets('sampai batas: tidak ada pilihan paket', (tester) async {
      final c = await start(tester);
      await register(tester, '35');
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Pilih paket'), findsNothing);
      await tap(tester, find.text('Daftarkan PB'));
      expect(c.read(manageProvider).pb!.quota, 35);
      expect(find.text('Naik ke PB Plus'), findsNothing);
    });

    testWidgets('kuota kosong, nol, atau terlalu besar disebut salahnya', (
      tester,
    ) async {
      await start(tester);
      await register(tester, '');
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Isi kuota member.'), findsOneWidget);
      await type(tester, 'Kuota member', '0');
      expect(find.text('Isi angka minimal 1.'), findsOneWidget);
      await type(tester, 'Kuota member', '1001');
      expect(find.text('Maksimal 1.000 member.'), findsOneWidget);
    });

    testWidgets('tanpa tombol beli di app: hanya batasnya yang disebut', (
      tester,
    ) async {
      final c = await start(tester, channel: PurchaseChannel.statusOnly);
      await register(tester, '60');
      expect(
        find.text('PB Gratis sampai 35 member aktif, jadi kuotanya 35 dulu.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Pilih paket'), findsNothing);
      expect(find.textContaining('Rp49.000'), findsNothing);
      await tap(tester, find.text('Daftarkan PB'));
      expect(c.read(manageProvider).pb!.quota, 35);
    });

    testWidgets('muat di layar kecil dengan huruf besar', (tester) async {
      await start(tester, size: const Size(320, 640), textScale: 1.3);
      await register(tester, '60');
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Lanjut'));
      await tester.ensureVisible(find.text('Pilih paket'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Profil PB', () {
    Future<ProviderContainer> profile(
      WidgetTester tester, {
      required int quota,
      DateTime? plusUntil,
    }) async {
      final c = await start(tester);
      final pb = (await const SeedPbRepository().fetchAll()).first;
      c
          .read(manageProvider.notifier)
          .registerPb(copyPb(pb, quota: quota, plusUntil: plusUntil));
      c.read(routerProvider).go('/kelola/profil');
      await tester.pumpAndSettle();
      return c;
    }

    testWidgets('PB Gratis: kuotanya bisa diganti sampai batasnya', (
      tester,
    ) async {
      final c = await profile(tester, quota: 20);
      await type(tester, 'Kuota member', '40');
      await tap(tester, find.text('Simpan perubahan'));
      expect(
        find.text('PB Gratis sampai 35 member. Lebih dari itu perlu PB Plus.'),
        findsOneWidget,
      );
      expect(c.read(manageProvider).pb!.quota, 20);
      await type(tester, 'Kuota member', '35');
      await tap(tester, find.text('Simpan perubahan'));
      expect(c.read(manageProvider).pb!.quota, 35);
      await tap(tester, find.text('Lihat PB Plus'));
      expect(find.text('Naik ke PB Plus'), findsOneWidget);
    });

    testWidgets('PB Plus: tanpa batas itu', (tester) async {
      final c = await profile(
        tester,
        quota: 30,
        plusUntil: DateTime(2027, 6, 1),
      );
      expect(find.textContaining('PB Gratis sampai'), findsNothing);
      await type(tester, 'Kuota member', '120');
      await tap(tester, find.text('Simpan perubahan'));
      expect(c.read(manageProvider).pb!.quota, 120);
    });

    testWidgets('kuota lama yang sudah lebih besar tidak menahan perubahan '
        'lain', (tester) async {
      final c = await profile(tester, quota: 60);
      await type(tester, 'Nama PB', 'PB Ganti Nama');
      await tap(tester, find.text('Simpan perubahan'));
      expect(c.read(manageProvider).pb!.name, 'PB Ganti Nama');
      expect(c.read(manageProvider).pb!.quota, 60);
    });
  });
}
