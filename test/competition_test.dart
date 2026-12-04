import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/competition/widgets/competition_card.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';
import 'package:yukbadmin/features/payment/payment.dart';
import 'package:yukbadmin/main.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/competition/data/competition_models.dart';
import 'package:yukbadmin/features/competition/state/competition_providers.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';

final _now = DateTime(2026, 12, 2, 10);

void main() {
  group('tanggal lomba', () {
    test('urutan tanggal diperiksa', () {
      final start = DateTime(2026, 12, 20);
      expect(
        competitionDatesError(
          start,
          DateTime(2026, 12, 19),
          DateTime(2026, 12, 10),
        ),
        startsWith('Tanggal selesai tidak boleh'),
      );
      expect(
        competitionDatesError(start, start, DateTime(2026, 12, 21)),
        startsWith('Batas pendaftaran harus'),
      );
      expect(competitionDatesError(start, start, start), isNull);
    });

    test('teks rentang tanggal', () {
      expect(
        competitionDateRange(DateTime(2026, 12, 12), DateTime(2026, 12, 14)),
        '12–14 Des 2026',
      );
      expect(
        competitionDateRange(DateTime(2026, 12, 12), DateTime(2026, 12, 12)),
        '12 Des 2026',
      );
      expect(
        competitionDateRange(DateTime(2026, 12, 31), DateTime(2027, 1, 1)),
        '31 Des 2026 – 1 Jan 2027',
      );
    });
  });

  group('lomba lokal', () {
    ProviderContainer make(LocalStore store) {
      final c = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          nowProvider.overrideWithValue(() => _now),
        ],
      );
      addTearDown(c.dispose);
      c.read(sessionProvider.notifier).signInDemo();
      return c;
    }

    Competition draft(String me) => Competition(
      id: '',
      title: 'Lomba Uji',
      organizer: 'Panitia Uji',
      city: 'Surabaya',
      venue: 'GOR Uji',
      startDate: DateTime(2026, 12, 20),
      endDate: DateTime(2026, 12, 20),
      registrationDeadline: DateTime(2026, 12, 15),
      categories: 'Ganda putra',
      entryFee: 50000,
      contactWhatsapp: '6281234567890',
      status: CompetitionStatus.menungguBayar,
      createdBy: me,
      createdAt: _now,
    );

    test('contoh punya lomba publik; yang sudah lewat tidak tampil', () async {
      final c = make(MemoryLocalStore());
      final all = await c.read(competitionsProvider.future);
      final public = c.read(publicCompetitionsProvider).value!;
      expect(public, isNotEmpty);
      final past = all.where((x) => x.isFinished(_now));
      expect(past, isNotEmpty);
      expect(public.map((x) => x.id), isNot(contains(past.first.id)));
      // Terdekat dulu.
      expect(public.first.startDate.isAfter(public.last.startDate), isFalse);
    });

    test(
      'lomba baru menunggu bayar; setelah lunas tayang dan Promosi',
      () async {
        final c = make(MemoryLocalStore());
        await c.read(competitionsProvider.future);
        final me = c.read(myUserKeyProvider)!;
        final saved = await c
            .read(competitionsProvider.notifier)
            .save(draft(me));
        expect(saved.id, isNotEmpty);
        expect(
          c.read(publicCompetitionsProvider).value!.map((x) => x.id),
          isNot(contains(saved.id)),
        );
        expect(c.read(myCompetitionsProvider).value!.single.id, saved.id);

        final paid = await c
            .read(competitionsProvider.notifier)
            .confirmPaid(saved.id);
        expect(paid!.status, CompetitionStatus.tayang);
        expect(paid.promoted, isTrue);
        expect(
          c.read(publicCompetitionsProvider).value!.map((x) => x.id),
          contains(saved.id),
        );
      },
    );

    test('tersimpan di perangkat dan cache rusak kembali ke contoh', () async {
      final store = MemoryLocalStore();
      final c = make(store);
      await c.read(competitionsProvider.future);
      final me = c.read(myUserKeyProvider)!;
      await c.read(competitionsProvider.notifier).save(draft(me));
      final again = make(store);
      final list = await again.read(competitionsProvider.future);
      expect(list.where((x) => x.title == 'Lomba Uji'), hasLength(1));

      final broken = make(MemoryLocalStore({CacheKeys.competitions: '{rusak'}));
      expect(await broken.read(competitionsProvider.future), isNotEmpty);
    });
  });

  group('Info Lomba di app', () {
    Future<ProviderContainer> start(
      WidgetTester tester, {
      bool admin = false,
      PaymentGateway? gateway,
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nowProvider.overrideWithValue(() => _now),
            if (admin)
              adminEmailsProvider.overrideWithValue({'bryan@contoh.id'}),
            if (gateway != null)
              paymentGatewayProvider.overrideWithValue(gateway),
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

    Finder field(String label) => find.descendant(
      of: find.widgetWithText(LabeledField, label),
      matching: find.byType(TextFormField),
    );

    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> pickDay(WidgetTester tester, String label, int day) async {
      await tapVisible(
        tester,
        find.descendant(
          of: find.widgetWithText(LabeledField, label),
          matching: find.byType(OutlinedButton),
        ),
      );
      await tester.tap(find.text('$day').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    Future<void> type(WidgetTester tester, String label, String text) async {
      await tester.ensureVisible(field(label));
      await tester.pumpAndSettle();
      await tester.enterText(field(label), text);
      await tester.pumpAndSettle();
    }

    Future<void> fillForm(
      WidgetTester tester, {
      String title = 'Uji Open',
    }) async {
      await type(tester, 'Nama lomba', title);
      await type(tester, 'Penyelenggara', 'Panitia Uji');
      await type(tester, 'Kota', 'Surabaya');
      await type(tester, 'Tempat', 'GOR Uji');
      await pickDay(tester, 'Tanggal mulai', 20);
      await pickDay(tester, 'Tanggal selesai', 21);
      await pickDay(tester, 'Batas pendaftaran', 15);
      await type(tester, 'Kategori', 'Ganda putra umum');
      await type(tester, 'Biaya pendaftaran', '50000');
      await type(tester, 'WhatsApp penyelenggara', '081234567890');
    }

    testWidgets('Beranda: Info lomba, Lihat semua, lalu detail', (
      tester,
    ) async {
      final c = await start(tester);
      expect(find.widgetWithText(YbSectionTitle, 'Info lomba'), findsOneWidget);
      // Lomba yang sudah lewat tidak tampil.
      expect(find.text('Turnamen Akhir Pekan Mulyorejo'), findsNothing);

      await tapVisible(
        tester,
        find.descendant(
          of: find.widgetWithText(YbSectionTitle, 'Info lomba'),
          matching: find.text('Lihat semua'),
        ),
      );
      expect(find.text('Promosikan lombamu'), findsOneWidget);
      final first = c.read(publicCompetitionsProvider).value!.first;
      await tester.tap(find.text(first.title).first);
      await tester.pumpAndSettle();
      expect(find.text('oleh ${first.organizer}'), findsOneWidget);
      await tester.ensureVisible(find.text('Hubungi penyelenggara'));
      expect(find.text('Hubungi penyelenggara'), findsOneWidget);
    });

    testWidgets('promosikan lomba: isi, bayar (demo), lalu tayang', (
      tester,
    ) async {
      final c = await start(tester);
      c.read(routerProvider).push('/info-lomba/promosi');
      await tester.pumpAndSettle();
      await fillForm(tester);
      await tester.tap(find.text('Lanjut ke pembayaran'));
      await tester.pumpAndSettle();

      expect(find.text('Menunggu pembayaran'), findsOneWidget);
      expect(find.textContaining('Mode demo'), findsOneWidget);
      final mine = c.read(myCompetitionsProvider).value!.single;
      expect(mine.status, CompetitionStatus.menungguBayar);
      expect(mine.entryFee, 50000);

      await tapVisible(tester, find.text('Bayar Rp150.000'));
      final paid = c.read(competitionByIdProvider(mine.id)).value!;
      expect(paid.status, CompetitionStatus.tayang);
      expect(paid.promoted, isTrue);
      expect(find.text('Menunggu pembayaran'), findsNothing);

      c.read(routerProvider).go('/beranda');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(CompetitionCard),
          matching: find.text('Uji Open'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('formulir menolak isian kosong dan tanggal terbalik', (
      tester,
    ) async {
      final c = await start(tester);
      final before = (await c.read(competitionsProvider.future)).length;
      c.read(routerProvider).push('/info-lomba/promosi');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lanjut ke pembayaran'));
      await tester.pumpAndSettle();
      expect(find.text('Pilih tanggal mulai.'), findsOneWidget);
      expect(find.text('Isi nama lombanya.'), findsOneWidget);

      await pickDay(tester, 'Tanggal mulai', 20);
      await pickDay(tester, 'Tanggal selesai', 18);
      await pickDay(tester, 'Batas pendaftaran', 15);
      await tester.tap(find.text('Lanjut ke pembayaran'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Tanggal selesai tidak boleh'),
        findsOneWidget,
      );
      expect(c.read(competitionsProvider).value!.length, before);
    });

    testWidgets('Midtrans belum lunas: Cek status, status tetap menunggu', (
      tester,
    ) async {
      final c = await start(tester, gateway: _PendingGateway());
      c.read(routerProvider).push('/info-lomba/promosi');
      await tester.pumpAndSettle();
      await fillForm(tester);
      await tester.tap(find.text('Lanjut ke pembayaran'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Mode demo'), findsNothing);

      await tapVisible(tester, find.text('Bayar Rp150.000'));
      expect(find.text('Cek status'), findsOneWidget);
      await tapVisible(tester, find.text('Cek status'));
      expect(
        find.textContaining('Pembayaran belum kami terima'),
        findsOneWidget,
      );
      expect(
        c.read(myCompetitionsProvider).value!.single.status,
        CompetitionStatus.menungguBayar,
      );
    });

    testWidgets('lomba orang lain yang belum dibayar tidak bisa dibuka', (
      tester,
    ) async {
      final c = await start(tester);
      await c.read(competitionsProvider.future);
      final other = await c
          .read(competitionsProvider.notifier)
          .save(
            Competition(
              id: '',
              title: 'Lomba Rahasia',
              organizer: 'Orang lain',
              city: 'Surabaya',
              venue: 'GOR',
              startDate: DateTime(2026, 12, 20),
              endDate: DateTime(2026, 12, 20),
              registrationDeadline: DateTime(2026, 12, 15),
              categories: 'Ganda',
              entryFee: 0,
              contactWhatsapp: '6281234567890',
              status: CompetitionStatus.menungguBayar,
              createdBy: 'orang-lain@contoh.id',
              createdAt: _now,
            ),
          );
      c.read(routerProvider).push('/info-lomba/${other.id}');
      await tester.pumpAndSettle();
      expect(find.text('Lomba ini tidak tersedia'), findsOneWidget);
      expect(find.text('Lomba Rahasia'), findsNothing);
    });

    testWidgets('Lombaku menampilkan status lomba sendiri', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).push('/lombaku');
      await tester.pumpAndSettle();
      expect(find.text('Belum ada lomba yang kamu promosikan'), findsOneWidget);
      await tester.tap(find.text('Promosikan lomba'));
      await tester.pumpAndSettle();
      await fillForm(tester, title: 'Lomba Saya');
      await tester.tap(find.text('Lanjut ke pembayaran'));
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Lombaku'));
      expect(find.text('Lomba Saya'), findsOneWidget);
      expect(find.text('Menunggu bayar'), findsOneWidget);
    });

    testWidgets('admin: tambah lomba gratis, segmen, turunkan, tayangkan', (
      tester,
    ) async {
      final c = await start(tester, admin: true);
      c.read(routerProvider).go('/admin/lomba');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Selesai'));
      await tester.pumpAndSettle();
      expect(find.text('Turnamen Akhir Pekan Mulyorejo'), findsOneWidget);

      await tester.tap(find.text('Tambah'));
      await tester.pumpAndSettle();
      await fillForm(tester, title: 'Lomba Admin');
      await tester.tap(find.text('Tayangkan'));
      await tester.pumpAndSettle();
      final added = c
          .read(competitionsProvider)
          .value!
          .firstWhere((x) => x.title == 'Lomba Admin');
      expect(added.status, CompetitionStatus.tayang);
      expect(added.promoted, isFalse);

      c.read(routerProvider).push('/admin/lomba/l-1');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Turunkan'));
      await tester.pumpAndSettle();
      expect(find.text('Turunkan lomba?'), findsOneWidget);
      await tester.tap(find.text('Turunkan').last);
      await tester.pumpAndSettle();
      expect(
        c.read(publicCompetitionsProvider).value!.map((x) => x.id),
        isNot(contains('l-1')),
      );
      await tester.tap(find.widgetWithText(OutlinedButton, 'Tayangkan lagi'));
      await tester.pumpAndSettle();
      expect(
        c.read(publicCompetitionsProvider).value!.map((x) => x.id),
        contains('l-1'),
      );
    });

    testWidgets('layar kecil dan teks besar: Info Lomba', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final c = await start(tester, admin: true, size: const Size(320, 640));
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final route in [
        '/info-lomba',
        '/info-lomba/l-1',
        '/info-lomba/promosi',
        '/lombaku',
      ]) {
        c.read(routerProvider).push(route);
        await tester.pumpAndSettle();
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -3000),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: route);
        c.read(routerProvider).pop();
        await tester.pumpAndSettle();
      }
      c.read(routerProvider).go('/admin/lomba');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}

/// Gerbang bayar seperti Midtrans: halaman bayar dibuka, belum lunas.
class _PendingGateway implements PaymentGateway {
  @override
  bool get isDemo => false;

  @override
  Future<PaymentOutcome> start(PaymentKind kind, String refId) async =>
      const PaymentPending('YB-uji');
}
