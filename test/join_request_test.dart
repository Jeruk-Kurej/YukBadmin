import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/pages/join_requests_section.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/join_request.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/state/join_request_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

const _pb = Pb(
  id: 'pb-milikku',
  name: 'PB East',
  venue: 'GOR East',
  district: 'Gubeng',
  area: 'Surabaya Timur',
  memberCount: 0,
  quota: 30,
  minLevel: Level.d,
  maxLevel: Level.b,
  memberTypes: {MemberType.tetap, MemberType.insidental},
  feePerSession: 150000,
  sessions: [
    PbSession(
      weekday: 3,
      startHour: 19,
      startMinute: 0,
      endHour: 22,
      endMinute: 0,
      venue: 'GOR East',
    ),
  ],
  about: '',
  rules: [],
  manager: PbManager(name: 'Bryan Carlie', whatsapp: '6281234567890'),
  openForNewMembers: true,
  artSeed: 0,
);

JoinRequest _req({String name = 'Rina Pratiwi', String wa = '6282222222222'}) =>
    JoinRequest(
      id: 'jr-1',
      pbId: 'pb-milikku',
      account: 'rina@contoh.id',
      name: name,
      whatsapp: wa,
      createdAt: DateTime(2026, 11, 29),
    );

void main() {
  group('saran catatan member yang sama', () {
    const members = [
      Member(id: 'm-1', name: 'Rina P.', type: MemberType.tetap),
      Member(
        id: 'm-2',
        name: 'Bu Rina',
        type: MemberType.tetap,
        whatsapp: '6282222222222',
      ),
      Member(
        id: 'm-3',
        name: 'Rina',
        type: MemberType.tetap,
        account: 'orang-lain',
      ),
      Member(id: 'm-4', name: 'Andi', type: MemberType.tetap),
    ];

    test('nomor sama lebih dulu, lalu nama depan sama', () {
      expect(suggestedMatches(_req(), members).map((m) => m.id), [
        'm-2',
        'm-1',
      ]);
    });

    test('member yang sudah tertaut tidak disarankan', () {
      expect(
        suggestedMatches(_req(wa: '6289999999999'), members).map((m) => m.id),
        ['m-1'],
      );
    });
  });

  group('alur gabung di satu HP (mode lokal)', () {
    Future<ProviderContainer> start(
      WidgetTester tester, {
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mapTilesEnabledProvider.overrideWithValue(false),
            nowProvider.overrideWithValue(() => DateTime(2026, 11, 16, 10)),
          ],
          child: const YukBadminApp(),
        ),
      );
      return ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
    }

    testWidgets('pemain minta gabung, pengurus menautkan ke catatan lama', (
      tester,
    ) async {
      final c = await start(tester);
      // Pengurus mencatat Rina secara manual lebih dulu (kasus PB East).
      c.read(sessionProvider.notifier).signInDemo();
      c.read(manageProvider.notifier)
        ..registerPb(_pb)
        ..addMember(
          name: 'Rina P.',
          type: MemberType.tetap,
          whatsapp: '6282222222222',
        );
      await tester.pumpAndSettle();

      // Rina masuk dan minta gabung dari Detail PB contoh.
      c
          .read(sessionProvider.notifier)
          .signInEmail(name: 'Rina Pratiwi', email: 'rina@contoh.id');
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/beranda');
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/pb/pb-smash-surabaya');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gabung'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kirim permintaan'));
      await tester.pumpAndSettle();
      expect(
        find.text('Isi nomor WhatsApp yang aktif, misalnya 0812 3456 7890.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Misal: 0812 3456 7890'),
        '0822 2222 2222',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kirim permintaan'));
      await tester.pumpAndSettle();
      expect(find.text('Menunggu diterima'), findsOneWidget);
      // Tunggu snackbar "Permintaan terkirim" hilang.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Untuk uji di satu HP: permintaan diarahkan ke PB milik pengurus.
      final repo = c.read(joinRequestRepositoryProvider);
      final sent = (await repo.fetch()).single;
      expect(sent.whatsapp, '6282222222222');
      await repo.cancel(sent.id);
      await c
          .read(joinRequestsProvider.notifier)
          .send(pb: _pb, name: 'Rina Pratiwi', whatsapp: '082222222222');

      // Pengurus menerima di tab Member.
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/kelola/member');
      await tester.pumpAndSettle();
      expect(find.text('Rina Pratiwi mau gabung'), findsOneWidget);
      await tester.tap(find.text('Jawab'));
      await tester.pumpAndSettle();
      expect(find.text('Mungkin sama'), findsOneWidget);
      final confirm = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.widgetWithText(FilledButton, 'Terima'),
      );
      await tester.ensureVisible(confirm);
      await tester.pumpAndSettle();
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(
        find.text('Rina Pratiwi ditautkan ke catatan member yang sudah ada.'),
        findsOneWidget,
      );
      final members = c.read(manageProvider).members;
      expect(members, hasLength(1), reason: 'tidak ada nama dobel');
      expect(members.single.account, 'rina@contoh.id');
      expect(find.text('Rina Pratiwi mau gabung'), findsNothing);
      final requests = await repo.fetch();
      expect(
        requests.where((r) => r.status == JoinRequestStatus.diterima),
        hasLength(1),
      );
    });

    testWidgets('pengurus menolak dengan konfirmasi', (tester) async {
      final c = await start(tester);
      c
          .read(sessionProvider.notifier)
          .signInEmail(name: 'Rina Pratiwi', email: 'rina@contoh.id');
      await tester.pumpAndSettle();
      await c
          .read(joinRequestsProvider.notifier)
          .send(pb: _pb, name: 'Rina Pratiwi', whatsapp: '082222222222');
      c.read(sessionProvider.notifier).signInDemo();
      c.read(manageProvider.notifier).registerPb(_pb);
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/kelola/member');
      await tester.pumpAndSettle();
      expect(find.text('Rina Pratiwi mau gabung'), findsOneWidget);
      await tester.tap(find.text('Jawab'));
      await tester.pumpAndSettle();
      final decline = find.widgetWithText(FilledButton, 'Tolak');
      await tester.ensureVisible(decline);
      await tester.pumpAndSettle();
      await tester.tap(decline);
      await tester.pumpAndSettle();
      // Ditanya dulu sebelum ditolak.
      expect(find.text('Tolak permintaan Rina Pratiwi?'), findsOneWidget);
      await tester.tap(find.text('Tolak').last);
      await tester.pumpAndSettle();
      expect(find.text('Rina Pratiwi mau gabung'), findsNothing);
      final r = (await c.read(joinRequestRepositoryProvider).fetch()).single;
      expect(r.status, JoinRequestStatus.ditolak);
    });

    testWidgets('lembar gabung tidak meluber di layar kecil dan teks besar', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, size: const Size(320, 640));
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/beranda');
      await tester.pumpAndSettle();
      // Akun contoh sudah member PB Smash, jadi pakai PB lain.
      c.read(routerProvider).push('/pb/pb-rajawali');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gabung'));
      await tester.pumpAndSettle();
      expect(find.text('Kirim permintaan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
