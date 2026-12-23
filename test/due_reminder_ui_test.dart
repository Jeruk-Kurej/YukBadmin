import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart' show MemberType;
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

void main() {
  final now = DateTime(2026, 12, 20, 10);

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
    n.registerPb((await const SeedPbRepository().fetchAll()).first);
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

  testWidgets('tombol per member menyesuaikan saluran', (tester) async {
    await start(tester);
    expect(find.text('Ingatkan'), findsOneWidget);
    expect(find.text('Chat WhatsApp'), findsOneWidget);
    expect(find.text('Ingatkan semua (2)'), findsOneWidget);
  });

  testWidgets('tombol di semua baris sama lebar dan sama tinggi', (
    tester,
  ) async {
    await start(tester);
    final sizes = {
      for (final label in ['Ingatkan', 'Chat WhatsApp', 'Tandai lunas'])
        for (final e in find.widgetWithText(OutlinedButton, label).evaluate())
          (e.size!.width.round(), e.size!.height.round()),
    };
    expect(sizes, hasLength(1));
  });

  testWidgets('Ingatkan satu member lewat app mencatat dan mengunci tombol', (
    tester,
  ) async {
    final (c, e) = await start(tester);
    await tester.tap(find.text('Ingatkan'));
    await tester.pumpAndSettle();
    expect(find.text('Pengingat dikirim ke Andi'), findsOneWidget);
    expect(dueOf(c, e, 'Andi').remindedAt, now);
    expect(find.text('Sudah diingatkan'), findsOneWidget);
    expect(find.textContaining('diingatkan baru saja'), findsOneWidget);
    // Tombol mati: menekannya tidak mengubah waktu.
    await tester.tap(find.text('Sudah diingatkan'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(dueOf(c, e, 'Budi').remindedAt, isNull);
  });

  testWidgets('Ingatkan semua: kirim ke yang punya akun, lalu WhatsApp', (
    tester,
  ) async {
    final (c, e) = await start(tester);
    await tester.tap(find.text('Ingatkan semua (2)'));
    await tester.pumpAndSettle();
    expect(dueOf(c, e, 'Andi').remindedAt, now);
    expect(dueOf(c, e, 'Budi').remindedAt, isNull);
    expect(
      find.text('1 pengingat terkirim · 1 belum punya akun'),
      findsOneWidget,
    );
    // Halaman WhatsApp hanya memuat yang tanpa akun.
    expect(find.text('Kirim pengingat'), findsOneWidget);
    expect(find.text('Budi Santoso'), findsOneWidget);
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

  testWidgets('semua punya akun: tidak pindah halaman', (tester) async {
    await start(tester, bothKinds: false);
    await tester.tap(find.text('Ingatkan semua (1)'));
    await tester.pumpAndSettle();
    expect(find.text('1 pengingat terkirim'), findsOneWidget);
    expect(find.text('Iuran sesi'), findsOneWidget);
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    await start(tester, size: const Size(320, 640), textScale: 1.3);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Ingatkan semua (2)'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
