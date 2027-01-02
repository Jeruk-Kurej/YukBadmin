import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/notifications/app_icon.dart';
import 'package:yukbadmin/features/account/data/activity_feed.dart';
import 'package:yukbadmin/features/account/state/app_icon_sync.dart';
import 'package:yukbadmin/features/club/data/club_models.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/pb_plus/pb_plus_widgets.dart';
import 'package:yukbadmin/main.dart';

import 'page_walk.dart' show loadAppFonts;

const _launcher = MethodChannel('plugins.flutter.io/url_launcher');
final _now = DateTime(2026, 12, 20, 10);
final _plus = DateTime(2027, 6, 1);

/// Pengingat iuran lewat app (langsung, terjadwal, dan ikon app yang berubah)
/// adalah fitur PB Plus. PB Gratis tetap melihat siapa yang belum bayar dan
/// menghubunginya lewat WhatsApp.
void main() {
  setUpAll(loadAppFonts);

  /// PB dengan Andi (punya akun) dan Budi (tanpa akun), dua-duanya belum bayar.
  Future<(ProviderContainer, String)> start(
    WidgetTester tester, {
    DateTime? plusUntil,
    List<String>? opened,
    Size size = const Size(390, 844),
    double textScale = 1,
    String? andiPhone = '6281211110001',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_launcher, (call) async {
      if (call.method == 'launch') {
        opened?.add((call.arguments as Map)['url'] as String);
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(_launcher, null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          nowProvider.overrideWithValue(() => _now),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    final n = c.read(manageProvider.notifier);
    final pb = (await const SeedPbRepository().fetchAll()).first;
    n.registerPb(copyPb(pb, plusUntil: plusUntil));
    final andi = n.addMember(
      name: 'Andi Pratama',
      type: MemberType.tetap,
      whatsapp: andiPhone,
    );
    n.updateMember(andi.copyWith(account: 'akun-andi'));
    final budi = n.addMember(
      name: 'Budi Santoso',
      type: MemberType.tetap,
      whatsapp: '6281211110002',
    );
    final e = n.addEvent(
      title: 'Latihan rutin',
      start: _now.subtract(const Duration(days: 2)),
      durationMinutes: 120,
      venue: 'GOR Uji',
    );
    n.saveAttendance(e.id, {andi.id, budi.id});
    n.billAttendees(e.id);
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/sesi/${e.id}/iuran');
    await tester.pumpAndSettle();
    return (c, e.id);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        150,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  /// Tombol pengingat lewat app (bukan WhatsApp).
  final lewatApp = RegExp(r'^Ingatkan (?!.*WhatsApp)');

  group('PB Gratis', () {
    testWidgets('yang punya akun juga dihubungi lewat WhatsApp', (
      tester,
    ) async {
      final opened = <String>[];
      final (c, id) = await start(tester, opened: opened);
      expect(find.byTooltip(RegExp(r'lewat WhatsApp$')), findsNWidgets(2));
      expect(find.byTooltip(lewatApp), findsNothing);
      await tap(tester, find.byTooltip('Ingatkan Andi Pratama lewat WhatsApp'));
      expect(opened.single, contains('6281211110001'));
      expect(find.text('Kirim sekarang'), findsNothing);
      final dues = c.read(manageProvider).eventById(id)!.dues;
      expect(dues.values.where((d) => d.remindedAt == _now), hasLength(1));
    });

    testWidgets('nomornya belum diisi: disebut apa yang kurang', (
      tester,
    ) async {
      await start(tester, andiPhone: null);
      await tap(tester, find.byTooltip('Ingatkan Andi Pratama lewat WhatsApp'));
      expect(
        find.text('Nomor WhatsApp Andi belum diisi. Isi dulu di data member.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'Ingatkan semua: daftar WhatsApp berisi semua yang belum bayar',
      (tester) async {
        await start(tester);
        await tap(tester, find.text('Ingatkan semua (2)'));
        expect(find.text('Kirim pengingat'), findsOneWidget);
        expect(find.text('2 penerima'), findsOneWidget);
        expect(find.textContaining('Yang punya akun'), findsNothing);
        expect(
          find.byKey(const ValueKey('penerima-Andi Pratama')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('penerima-Budi Santoso')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'pengingat otomatis ditawarkan di tempatnya, berlabel PB Plus',
      (tester) async {
        final (c, _) = await start(tester);
        final row = find.widgetWithText(AutoReminderRow, 'Pengingat otomatis');
        expect(row, findsOneWidget);
        // Di baris datar labelnya berupa tulisan, bukan kotak PlusBadge.
        expect(
          find.descendant(of: row, matching: find.text('PB Plus')),
          findsOneWidget,
        );
        await tap(tester, row);
        expect(
          find.text('Yang belum bayar diingatkan otomatis'),
          findsOneWidget,
        );
        expect(find.text('Coba PB Plus'), findsOneWidget);
        // Sesudah PB Plus aktif, halamannya menunjukkan cara memakainya.
        c.read(manageProvider.notifier).extendPlusLocal(1, _now);
        await tester.pumpAndSettle();
        expect(find.text('Coba PB Plus'), findsNothing);
        expect(find.text('Pengingat otomatis sudah aktif'), findsOneWidget);
      },
    );

    testWidgets('jadwal yang dulu diatur tidak ditulis akan terkirim', (
      tester,
    ) async {
      final (c, id) = await start(
        tester,
        plusUntil: _now.subtract(const Duration(days: 1)),
      );
      final member = c
          .read(manageProvider)
          .members
          .firstWhere((m) => m.account != null);
      c
          .read(manageProvider.notifier)
          .setReminder(
            id,
            [member.id],
            at: _now.add(const Duration(days: 1)),
            everyDays: 1,
          );
      await tester.pumpAndSettle();
      expect(find.textContaining('Otomatis besok'), findsNothing);
      expect(find.text('Atur pengingat'), findsNothing);
    });

    testWidgets('muat di layar kecil dengan huruf besar', (tester) async {
      final (c, id) = await start(
        tester,
        size: const Size(320, 640),
        textScale: 1.3,
      );
      expect(tester.takeException(), isNull);
      c.read(routerProvider).push('/sesi/$id/pengingat');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      c.read(routerProvider).push('/kelola/pengingat-otomatis');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('PB Plus', () {
    testWidgets('dikirim lewat app, tanpa penawaran PB Plus', (tester) async {
      await start(tester, plusUntil: _plus);
      expect(find.byTooltip(lewatApp), findsOneWidget);
      expect(find.byTooltip(RegExp(r'lewat WhatsApp$')), findsOneWidget);
      expect(find.text('Pengingat otomatis'), findsNothing);
      await tap(tester, find.text('Ingatkan semua (2)'));
      expect(find.text('Kirim sekarang (1)'), findsOneWidget);
    });

    testWidgets('halaman WhatsApp hanya untuk yang belum punya akun', (
      tester,
    ) async {
      final (c, id) = await start(tester, plusUntil: _plus);
      c.read(routerProvider).push('/sesi/$id/pengingat');
      await tester.pumpAndSettle();
      expect(find.text('1 penerima'), findsOneWidget);
      expect(find.text('Andi Pratama'), findsNothing);
    });
  });

  testWidgets('Paket PB menyebut cara mengingatkan di tiap paket', (
    tester,
  ) async {
    final (c, _) = await start(tester);
    c.read(routerProvider).push('/kelola/paket');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Pengingat iuran ke member'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.bySemanticsLabel(
        RegExp(
          r'^Pengingat iuran ke member\. Gratis: WhatsApp\. Plus: Otomatis',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        RegExp(r'^Ikon app ikut berubah\. Gratis: tidak ada\. Plus: ada'),
      ),
      findsOneWidget,
    );
    // Dulu tertulis dua-duanya bisa mengirim pengingat otomatis.
    expect(find.textContaining('mengirim pengingat otomatis'), findsNothing);
  });

  group('di HP member', () {
    Membership pb(String id, {DateTime? plusUntil, DateTime? remindedAt}) =>
        Membership(
          pbId: id,
          memberId: 'm',
          type: MemberType.tetap,
          fee: 30000,
          plusUntil: plusUntil,
          events: [
            SessionEvent(
              id: 'e-$id',
              title: 'Latihan rutin',
              start: _now.subtract(Duration(days: id == 'gratis' ? 9 : 4)),
              durationMinutes: 120,
              venue: 'GOR',
              dues: {'m': Due(amount: 30000, remindedAt: remindedAt)},
            ),
          ],
        );

    test('ikon app hanya menghitung iuran PB Plus', () {
      expect(oldestMissedDeadline([pb('gratis')], _now), isNull);
      final since = oldestMissedDeadline([
        pb('gratis'),
        pb('plus', plusUntil: _plus),
      ], _now);
      expect(since, DateTime(2026, 12, 16));
      expect(AppMood.of(since, _now), AppMood.curiga);
      expect(
        oldestMissedDeadline([pb('plus', plusUntil: _now)], _now),
        isNull,
        reason: 'PB Plus-nya sudah berakhir',
      );
    });

    test('"mengingatkan iuran" hanya dari PB Plus', () {
      List<NoticeKind> kinds(Membership m) => [
        for (final n in playerNotices([m], _now, {m.pbId: 'PB East'})) n.kind,
      ];
      final at = _now.subtract(const Duration(hours: 1));
      expect(kinds(pb('plus', plusUntil: _plus, remindedAt: at)), [
        NoticeKind.reminder,
      ]);
      expect(kinds(pb('gratis', remindedAt: at)), [NoticeKind.unpaid]);
    });

    test('masa PB Plus tersimpan di HP', () {
      final m = pb('plus', plusUntil: _plus);
      expect(membershipFromJson(membershipToJson(m)).plusUntil, _plus);
      expect(m.copyWith(events: const []).plusUntil, _plus);
      expect(
        membershipFromJson(membershipToJson(pb('gratis'))).plusUntil,
        isNull,
      );
    });
  });
}
