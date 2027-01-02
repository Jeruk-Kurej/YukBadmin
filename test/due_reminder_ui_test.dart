import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart' show MemberType;
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

void main() {
  var now = DateTime(2026, 12, 20, 10);
  setUp(() => now = DateTime(2026, 12, 20, 10));

  Future<(ProviderContainer, String)> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    bool bothKinds = true,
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
          nowProvider.overrideWithValue(() => now),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    final n = c.read(manageProvider.notifier);
    // Pengingat lewat app hanya untuk PB Plus.
    final pb = (await const SeedPbRepository().fetchAll()).first;
    n.registerPb(copyPb(pb, plusUntil: DateTime(2028)));
    final andi = n.addMember(name: 'Andi Pratama', type: MemberType.tetap);
    n.updateMember(andi.copyWith(account: 'akun-andi'));
    final budi = bothKinds
        ? n.addMember(name: 'Budi Santoso', type: MemberType.tetap)
        : null;
    final e = n.addEvent(
      title: 'Latihan rutin',
      start: now.subtract(const Duration(days: 2)),
      durationMinutes: 120,
      venue: 'GOR Uji',
    );
    n.saveAttendance(e.id, {andi.id, ?budi?.id});
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/sesi/${e.id}/iuran');
    await tester.pumpAndSettle();
    return (c, e.id);
  }

  Due dueOf(ProviderContainer c, String e, String name) {
    final s = c.read(manageProvider);
    final id = s.members.firstWhere((m) => m.name.startsWith(name)).id;
    return s.eventById(e)!.dues[id]!;
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  // Tombol ingatkan berupa ikon; salurannya disebut di tooltip.
  const viaAppTip = 'Ingatkan Andi Pratama';
  const chatTip = 'Ingatkan Budi Santoso lewat WhatsApp';
  const chatAgainTip = 'Ingatkan Budi Santoso lagi lewat WhatsApp';
  Finder remindButton(String tooltip) => find.ancestor(
    of: find.byTooltip(tooltip),
    matching: find.byType(IconButton),
  );

  Future<void> tapTip(WidgetTester tester, String tooltip) async {
    await tester.ensureVisible(find.byTooltip(tooltip));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(tooltip));
    await tester.pumpAndSettle();
  }

  testWidgets('tombol per member menyesuaikan saluran', (tester) async {
    await start(tester);
    expect(find.byTooltip(viaAppTip), findsOneWidget);
    expect(find.byTooltip(chatTip), findsOneWidget);
    expect(find.text('Ingatkan semua (2)'), findsOneWidget);
  });

  testWidgets('tombol di semua baris sama lebar dan sama tinggi', (
    tester,
  ) async {
    await start(tester);
    Set<(int, int)> sizesOf(Finder f) => {
      for (final e in f.evaluate())
        (e.size!.width.round(), e.size!.height.round()),
    };
    final remind = {
      ...sizesOf(remindButton(viaAppTip)),
      ...sizesOf(remindButton(chatTip)),
    };
    final pay = sizesOf(find.widgetWithText(FilledButton, 'Tandai lunas'));
    expect(find.widgetWithText(FilledButton, 'Tandai lunas'), findsNWidgets(2));
    expect(remind, hasLength(1));
    expect(pay, hasLength(1));
    // Tombol ikon dan tombol tulisan berbeda lebar, tingginya tetap sama.
    expect(remind.single.$2, pay.single.$2);
  });

  testWidgets('Ingatkan satu member lewat app mencatat dan mengunci tombol', (
    tester,
  ) async {
    final (c, e) = await start(tester);
    await tapTip(tester, viaAppTip);
    // Membuka lembarnya saja belum mengirim apa pun.
    expect(dueOf(c, e, 'Andi').remindedAt, isNull);
    await tap(tester, 'Kirim sekarang');
    expect(find.text('Pengingat dikirim ke Andi'), findsOneWidget);
    expect(find.text('Ingatkan Andi'), findsNothing);
    expect(dueOf(c, e, 'Andi').remindedAt, now);
    expect(find.text('Diingatkan baru saja'), findsOneWidget);
    // Selama jeda, tombol kirimnya mati: menekannya tidak mengubah waktu.
    now = now.add(const Duration(hours: 2));
    await tapTip(tester, 'Ingatkan Andi Pratama lagi');
    await tester.tap(
      find.text('Bisa dikirim lagi besok 10.00'),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(dueOf(c, e, 'Andi').remindedAt, DateTime(2026, 12, 20, 10));
    expect(dueOf(c, e, 'Budi').remindedAt, isNull);
  });

  testWidgets('layar yang dibiarkan terbuka berubah sendiri sampai bisa '
      'diingatkan lagi', (tester) async {
    final (c, e) = await start(tester, bothKinds: false);
    await tapTip(tester, viaAppTip);
    await tap(tester, 'Kirim sekarang');
    // Semua masih dalam jeda: tombol bawah tetap bisa ditekan.
    await tap(tester, 'Ingatkan semua (1)');
    final locked = find.widgetWithText(
      FilledButton,
      'Bisa dikirim lagi besok 10.00',
    );
    expect(tester.widget<FilledButton>(locked).onPressed, isNull);

    now = DateTime(2026, 12, 21, 8);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('Bisa dikirim lagi jam 10.00'), findsOneWidget);
    expect(find.text('Diingatkan 22 jam lalu'), findsOneWidget);

    now = DateTime(2026, 12, 21, 10);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('Diingatkan 1 hari lalu'), findsOneWidget);
    await tap(tester, 'Kirim sekarang (1)');
    expect(dueOf(c, e, 'Andi').remindedAt, now);
    expect(find.text('1 pengingat terkirim'), findsOneWidget);
  });

  testWidgets('tanpa akun: jeda dan tulisannya sama, lewat WhatsApp', (
    tester,
  ) async {
    final (c, e) = await start(tester);
    final budi = c.read(manageProvider).members.last;
    c.read(manageProvider.notifier).remind(e, budi.id);
    await tester.pumpAndSettle();
    expect(find.byTooltip(chatTip), findsNothing);
    final locked = remindButton(chatAgainTip);
    expect(tester.widget<IconButton>(locked).onPressed, isNull);
    expect(find.text('Bisa diingatkan lagi besok 10.00'), findsOneWidget);
    // Tombol bawah untuk semua yang belum bayar, juga yang masih jeda.
    expect(find.text('Ingatkan semua (2)'), findsOneWidget);

    now = now.add(const Duration(hours: 24));
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(
      tester.widget<IconButton>(remindButton(chatAgainTip)).onPressed,
      isNotNull,
    );
    expect(find.text('Ingatkan semua (2)'), findsOneWidget);
  });

  testWidgets('tulisan tombol yang masih jeda tidak pucat', (tester) async {
    final (c, e) = await start(tester);
    final n = c.read(manageProvider.notifier);
    for (final m in c.read(manageProvider).members) {
      n.remind(e, m.id);
    }
    await tester.pumpAndSettle();
    void expectColor(String label, Color color) {
      final text = tester.widget<RichText>(
        find.descendant(of: find.text(label), matching: find.byType(RichText)),
      );
      expect(text.text.style!.color, color, reason: label);
    }

    // Di baris, jedanya ditulis sebagai keterangan, bukan tulisan tombol.
    expectColor('Bisa diingatkan lagi besok 10.00', YbColors.muted);
    await tapTip(tester, 'Ingatkan Andi Pratama lagi');
    expectColor('Bisa dikirim lagi besok 10.00', YbColors.ink);
  });

  testWidgets('Ingatkan semua: yang tanpa akun lewat halaman WhatsApp', (
    tester,
  ) async {
    final (c, e) = await start(tester);
    await tap(tester, 'Ingatkan semua (2)');
    expect(find.text('1 orang belum punya akun'), findsOneWidget);
    await tap(tester, 'Kirim sekarang (1)');
    expect(dueOf(c, e, 'Andi').remindedAt, now);
    expect(dueOf(c, e, 'Budi').remindedAt, isNull);
    expect(find.text('1 pengingat terkirim'), findsOneWidget);
    // Tetap di halaman iuran.
    expect(find.textContaining('2 belum bayar'), findsOneWidget);

    // Halaman WhatsApp hanya memuat yang tanpa akun.
    await tap(tester, 'Ingatkan semua (2)');
    await tap(tester, 'Ingatkan lewat WhatsApp');
    expect(find.text('Kirim pengingat'), findsOneWidget);
    // Namanya di balon pesan dan di daftar penerima.
    expect(find.text('1 penerima'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('penerima-Budi Santoso')),
      findsOneWidget,
    );
    expect(find.text('Andi Pratama'), findsNothing);
  });

  testWidgets('iuran Rp0: tidak ditagih, tapi nominalnya bisa diisi', (
    tester,
  ) async {
    final (c, e) = await start(tester);
    final n = c.read(manageProvider.notifier);
    for (final m in c.read(manageProvider).members) {
      n.setDue(e, m.id, const Due(amount: 0));
    }
    await tester.pumpAndSettle();
    expect(find.text('Tanpa iuran (2)'), findsOneWidget);
    expect(find.textContaining('Belum bayar'), findsNothing);
    expect(find.textContaining('Ingatkan'), findsNothing);
    expect(find.byTooltip(RegExp('^Ingatkan')), findsNothing);
    expect(find.text('Tandai lunas'), findsNothing);
    expect(c.read(manageProvider).eventById(e)!.unpaidCount, 0);
    expect(c.read(manageProvider).paidPercent, isNull);

    // Begitu nominalnya diisi, iurannya kembali ditagih.
    final andi = c.read(manageProvider).members.first.id;
    n.setDue(e, andi, const Due(amount: 25000));
    await tester.pumpAndSettle();
    expect(find.text('Belum bayar (1)'), findsOneWidget);
    expect(find.text('Tandai lunas'), findsOneWidget);
    expect(find.text('Tanpa iuran (1)'), findsOneWidget);
  });

  testWidgets('semua punya akun: tidak menyebut WhatsApp', (tester) async {
    await start(tester, bothKinds: false);
    await tap(tester, 'Ingatkan semua (1)');
    expect(find.textContaining('WhatsApp'), findsNothing);
    expect(find.byTooltip(RegExp('WhatsApp')), findsNothing);
    await tap(tester, 'Kirim sekarang (1)');
    expect(find.text('1 pengingat terkirim'), findsOneWidget);
    expect(find.textContaining('1 belum bayar'), findsOneWidget);
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    final (c, e) = await start(
      tester,
      size: const Size(320, 640),
      textScale: 1.3,
    );
    expect(tester.takeException(), isNull);
    await tap(tester, 'Ingatkan semua (2)');
    expect(tester.takeException(), isNull);
    await tap(tester, 'Kirim sekarang (1)');
    c
        .read(manageProvider.notifier)
        .remind(e, c.read(manageProvider).members.last.id);
    await tester.pumpAndSettle();
    expect(find.text('Bisa diingatkan lagi besok 10.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
