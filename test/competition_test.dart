import 'dart:async' show Completer, unawaited;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/yb_brand.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/features/admin/pages/admin_competitions_page.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/competition/widgets/competition_card.dart';
import 'package:yukbadmin/features/competition/widgets/competition_feed.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart';
import 'package:yukbadmin/features/payment/payment.dart';
import 'package:yukbadmin/features/payment/purchase_channel.dart';
import 'package:yukbadmin/main.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/competition/data/competition_models.dart';
import 'package:yukbadmin/features/competition/data/competition_repository.dart';
import 'package:yukbadmin/features/competition/state/competition_providers.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';

import 'test_helpers.dart';

final _now = DateTime(2026, 12, 2, 10);

/// Sumber lomba yang jawabannya ditentukan tesnya.
class _Source extends Fake implements CompetitionRepository {
  _Source(this.answer);

  Future<List<Competition>> Function() answer;

  @override
  Future<List<Competition>> fetchAll() => answer();
}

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
      bool appStoreRelease = false,
      Size size = const Size(390, 844),
      CompetitionRepository? source,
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
            appStoreReleaseProvider.overrideWithValue(appStoreRelease),
            if (source != null)
              competitionRepositoryProvider.overrideWithValue(source),
            photoPickerProvider.overrideWithValue(const _PosterPicker()),
            geocodingProvider.overrideWithValue(const FakeGeocoding()),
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
      await tester.tap(find.text('OKE'));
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
      bool poster = true,
    }) async {
      await type(tester, 'Nama lomba', title);
      await type(tester, 'Penyelenggara', 'Panitia Uji');
      await pickLocation(tester);
      await renameVenue(tester, 'GOR Uji');
      await pickDay(tester, 'Mulai', 20);
      await pickDay(tester, 'Selesai', 21);
      await pickDay(tester, 'Batas pendaftaran', 15);
      await tapVisible(tester, find.text('Tambah kategori'));
      await tapVisible(tester, find.text('Ganda putra'));
      await tapVisible(tester, find.text('Lainnya').last);
      await type(tester, 'Kategori lain', 'Veteran 40+');
      await tapVisible(tester, find.text('Tambah 2 kategori'));
      await type(tester, 'Biaya pendaftaran', '50000');
      await type(tester, 'WhatsApp penyelenggara', '081234567890');
      if (poster) {
        await tapVisible(tester, find.text('Tambah poster'));
        await tester.tap(find.text('Pilih dari galeri'));
        await tester.pumpAndSettle();
      }
    }

    /// Admin menyetujui pengajuan lomba (di HP yang sama untuk demo).
    Future<void> approve(ProviderContainer c, String id) =>
        c.read(competitionsProvider.notifier).review(id, approve: true);

    testWidgets('Beranda: Info lomba, Lihat semua, lalu detail', (
      tester,
    ) async {
      final c = await start(tester);
      expect(find.byType(CompetitionSection), findsOneWidget);
      // Lomba yang sudah lewat tidak tampil.
      expect(find.text('Turnamen Akhir Pekan Mulyorejo'), findsNothing);

      await tapVisible(
        tester,
        find.descendant(
          of: find.byType(CompetitionSection),
          matching: find.text('Lihat semua'),
        ),
      );
      expect(find.text('Promosikan lombamu'), findsOneWidget);
      final first = c.read(publicCompetitionsProvider).value!.first;
      await tester.tap(find.byType(CompetitionLead));
      await tester.pumpAndSettle();
      expect(find.text('oleh ${first.organizer} · Promosi'), findsOneWidget);
      await tester.ensureVisible(find.text('Hubungi penyelenggara'));
      expect(find.text('Hubungi penyelenggara'), findsOneWidget);
    });

    final section = find.byType(CompetitionSection);
    final promote = find.text('Promosikan di sini');
    String where(ProviderContainer c) => c.read(routerProvider).state.uri.path;

    testWidgets('Beranda tanpa lomba: tetap tampil, promosinya di Lombaku', (
      tester,
    ) async {
      final c = await start(tester);
      for (final x in [...c.read(competitionsProvider).value!]) {
        await c.read(competitionsProvider.notifier).delete(x.id);
      }
      await tester.pumpAndSettle();
      expect(section, findsOneWidget);
      expect(find.text('Belum ada lomba'), findsOneWidget);
      expect(find.text('Lihat lomba'), findsNothing);
      // Halaman "Lihat semua" juga kosong, jadi tautannya tidak perlu.
      expect(
        find.descendant(of: section, matching: find.text('Lihat semua')),
        findsNothing,
      );
      expect(
        // Setelah Tips Legenda, sesuai urutan Beranda.
        tester.getTopLeft(section).dy,
        greaterThan(
          tester
              .getTopLeft(find.widgetWithText(YbSectionTitle, 'Tips Legenda'))
              .dy,
        ),
      );

      await tapVisible(tester, promote);
      expect(where(c), '/lombaku');
      await tester.tap(find.text('Promosikan lomba'));
      await tester.pumpAndSettle();
      await fillForm(tester);
      await tester.tap(find.text('Ajukan untuk ditinjau'));
      await tester.pumpAndSettle();
      // Kembali dari lomba barunya: statusnya langsung terlihat di Lombaku.
      c.read(routerProvider).pop();
      await tester.pumpAndSettle();
      expect(where(c), '/lombaku');
      expect(find.text('Uji Open'), findsOneWidget);
      expect(find.text('Menunggu tinjauan'), findsOneWidget);
    });

    testWidgets('Beranda dan Info lomba: promosi selalu lewat Lombaku', (
      tester,
    ) async {
      final c = await start(tester);
      // Ada lomba: seksinya hanya memuat lomba terdekat.
      expect(find.text('Belum ada lomba'), findsNothing);
      expect(promote, findsNothing);
      await tapVisible(
        tester,
        find.descendant(of: section, matching: find.text('Lihat semua')),
      );
      expect(where(c), '/info-lomba');
      await tapVisible(tester, find.text('Promosikan lombamu'));
      expect(where(c), '/lombaku');
    });

    testWidgets('Beranda: memuat atau gagal tidak disebut belum ada', (
      tester,
    ) async {
      final first = Completer<List<Competition>>();
      final source = _Source(() => first.future);
      await start(tester, source: source);
      expect(find.text('Belum ada lomba'), findsNothing);

      source.answer = () async => throw Exception('tanpa internet');
      first.completeError(Exception('tanpa internet'));
      await tester.pumpAndSettle();
      expect(section, findsOneWidget);
      expect(find.text('Info lomba gagal dimuat'), findsOneWidget);
      expect(find.text('Belum ada lomba'), findsNothing);

      source.answer = () async => seedCompetitions(_now);
      await tapVisible(tester, find.text('Coba lagi'));
      expect(find.text('Info lomba gagal dimuat'), findsNothing);
      expect(find.text('Lihat lomba'), findsOneWidget);
    });

    testWidgets(
      'promosikan lomba: ajukan, ditinjau, bayar (demo), lalu tayang',
      (tester) async {
        final c = await start(tester);
        c.read(routerProvider).push('/info-lomba/promosi');
        await tester.pumpAndSettle();
        await fillForm(tester);
        await tester.tap(find.text('Ajukan untuk ditinjau'));
        await tester.pumpAndSettle();

        // Belum ada tombol bayar sebelum disetujui.
        expect(find.text('Sedang ditinjau'), findsOneWidget);
        expect(find.text('Bayar Rp25.000'), findsNothing);
        final mine = c.read(myCompetitionsProvider).value!.single;
        expect(mine.status, CompetitionStatus.menungguTinjauan);
        expect(mine.entryFee, 50000);
        expect(mine.posterPath, isNotNull);
        expect(mine.categories, 'Ganda putra, Veteran 40+');
        expect(mine.city, 'Surabaya');
        expect(mine.venue, 'GOR Uji');
        expect(mine.latitude, FakeGeocoding.place.latitude);

        await approve(c, mine.id);
        await tester.pumpAndSettle();
        expect(find.text('Disetujui, tinggal bayar'), findsOneWidget);
        expect(find.textContaining('Mode demo'), findsOneWidget);
        await tapVisible(tester, find.text('Bayar Rp25.000'));
        final paid = c.read(competitionByIdProvider(mine.id)).value!;
        expect(paid.status, CompetitionStatus.tayang);
        expect(paid.promoted, isTrue);

        c.read(routerProvider).go('/beranda');
        await tester.pumpAndSettle();
        c.read(routerProvider).push('/info-lomba');
        await tester.pumpAndSettle();
        final row = find.ancestor(
          of: find.text('Uji Open'),
          matching: find.byWidgetPredicate(
            (w) => w is CompetitionRow || w is CompetitionLead,
          ),
        );
        expect(row, findsOneWidget);
        // Lomba berposter menampilkan posternya.
        expect(
          find.descendant(of: row, matching: find.byType(YbPhoto)),
          findsOneWidget,
        );
      },
    );

    testWidgets('ditolak dengan alasan, diperbaiki, lalu diajukan ulang', (
      tester,
    ) async {
      final c = await start(tester);
      c.read(routerProvider).push('/info-lomba/promosi');
      await tester.pumpAndSettle();
      await fillForm(tester);
      await tester.tap(find.text('Ajukan untuk ditinjau'));
      await tester.pumpAndSettle();
      final id = c.read(myCompetitionsProvider).value!.single.id;
      await c
          .read(competitionsProvider.notifier)
          .review(id, approve: false, reason: 'Poster belum memuat tanggal');
      await tester.pumpAndSettle();
      expect(find.text('Pengajuan ditolak'), findsOneWidget);
      expect(
        find.textContaining('Poster belum memuat tanggal'),
        findsOneWidget,
      );

      await tapVisible(tester, find.text('Perbaiki dan ajukan lagi'));
      await tester.tap(find.text('Ajukan lagi'));
      await tester.pumpAndSettle();
      expect(
        c.read(competitionByIdProvider(id)).value!.status,
        CompetitionStatus.menungguTinjauan,
      );
    });

    {
      testWidgets(
        'rilis App Store: iOS tanpa tombol Bayar, Android tetap',
        (tester) async {
          final ios = defaultTargetPlatform == TargetPlatform.iOS;
          final c = await start(tester, appStoreRelease: true);
          await c.read(competitionsProvider.future);
          final saved = await c
              .read(competitionsProvider.notifier)
              .save(
                Competition(
                  id: '',
                  title: 'Lomba Rilis',
                  organizer: 'Panitia',
                  city: 'Surabaya',
                  venue: 'GOR',
                  startDate: DateTime(2026, 12, 20),
                  endDate: DateTime(2026, 12, 20),
                  registrationDeadline: DateTime(2026, 12, 15),
                  categories: 'Ganda',
                  entryFee: 0,
                  contactWhatsapp: '6281234567890',
                  status: CompetitionStatus.menungguBayar,
                  approvedAt: _now,
                  createdBy: 'bryan@contoh.id',
                  createdAt: _now,
                ),
              );
          c.read(routerProvider).push('/info-lomba/${saved.id}');
          await tester.pumpAndSettle();
          expect(
            find.text('Bayar Rp25.000'),
            ios ? findsNothing : findsOneWidget,
          );
          expect(find.text('Buka lagi halaman bayar'), findsNothing);
          if (ios) {
            expect(find.text('Disetujui, menunggu pembayaran'), findsOneWidget);
            expect(find.text('Cek status'), findsOneWidget);
          }
        },
        variant: TargetPlatformVariant({
          TargetPlatform.iOS,
          TargetPlatform.android,
        }),
      );
    }

    testWidgets('lewat 7 hari setelah disetujui tidak bisa dibayar', (
      tester,
    ) async {
      final c = await start(tester);
      await c.read(competitionsProvider.future);
      final saved = await c
          .read(competitionsProvider.notifier)
          .save(
            Competition(
              id: '',
              title: 'Lomba Telat Bayar',
              organizer: 'Panitia',
              city: 'Surabaya',
              venue: 'GOR',
              startDate: DateTime(2026, 12, 20),
              endDate: DateTime(2026, 12, 20),
              registrationDeadline: DateTime(2026, 12, 15),
              categories: 'Ganda',
              entryFee: 0,
              contactWhatsapp: '6281234567890',
              status: CompetitionStatus.menungguBayar,
              approvedAt: _now.subtract(const Duration(days: 8)),
              createdBy: 'bryan@contoh.id',
              createdAt: _now,
            ),
          );
      c.read(routerProvider).push('/info-lomba/${saved.id}');
      await tester.pumpAndSettle();
      expect(find.text('Batas bayar sudah lewat'), findsOneWidget);
      expect(find.text('Bayar Rp25.000'), findsNothing);
    });

    testWidgets(
      'formulir menolak isian kosong, tanpa poster, dan tanggal terbalik',
      (tester) async {
        final c = await start(tester);
        final before = (await c.read(competitionsProvider.future)).length;
        c.read(routerProvider).push('/info-lomba/promosi');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ajukan untuk ditinjau'));
        await tester.pumpAndSettle();
        expect(find.text('Pilih tanggal mulai.'), findsOneWidget);
        expect(find.text('Isi nama lombanya.'), findsOneWidget);
        expect(
          find.text('Tambahkan poster supaya tim bisa meninjau lombamu.'),
          findsOneWidget,
        );

        await pickDay(tester, 'Mulai', 20);
        await pickDay(tester, 'Selesai', 18);
        await pickDay(tester, 'Batas pendaftaran', 15);
        await tester.tap(find.text('Ajukan untuk ditinjau'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Tanggal selesai tidak boleh'),
          findsOneWidget,
        );
        expect(c.read(competitionsProvider).value!.length, before);
      },
    );

    testWidgets('Midtrans belum lunas: Cek status, status tetap menunggu', (
      tester,
    ) async {
      final gateway = _PendingGateway();
      final c = await start(tester, gateway: gateway);
      c.read(routerProvider).push('/info-lomba/promosi');
      await tester.pumpAndSettle();
      await fillForm(tester);
      await tester.tap(find.text('Ajukan untuk ditinjau'));
      await tester.pumpAndSettle();
      await approve(c, c.read(myCompetitionsProvider).value!.single.id);
      await tester.pumpAndSettle();
      expect(find.textContaining('Mode demo'), findsNothing);

      await tapVisible(tester, find.text('Bayar Rp25.000'));
      expect(find.text('Cek status'), findsOneWidget);
      await tapVisible(tester, find.text('Cek status'));
      // Cek status bertanya ke Midtrans lewat server, bukan hanya membaca
      // ulang data (notifikasi Midtrans bisa tidak sampai).
      expect(gateway.checked, [
        (
          PaymentKind.promosiLomba,
          c.read(myCompetitionsProvider).value!.single.id,
        ),
      ]);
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
      expect(find.text('Punya lomba?\nKabari pemain'), findsOneWidget);
      await tester.tap(find.text('Promosikan lomba'));
      await tester.pumpAndSettle();
      await fillForm(tester, title: 'Lomba Saya');
      await tester.tap(find.text('Ajukan untuk ditinjau'));
      await tester.pumpAndSettle();
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Lombaku'));
      expect(find.text('Lomba Saya'), findsOneWidget);
      expect(find.text('Menunggu tinjauan'), findsOneWidget);
    });

    testWidgets('admin: tambah lomba gratis, segmen, turunkan, tayangkan', (
      tester,
    ) async {
      final c = await start(tester, admin: true);
      c.read(routerProvider).go('/admin/lomba');
      await tester.pumpAndSettle();
      // Keterangan di layar kosong segmen Tinjau juga menyebutnya.
      await tapVisible(
        tester,
        find.descendant(
          of: find.byType(YbNightSegmented<AdminCompetitionGroup>),
          matching: find.text('Lainnya'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Turnamen Akhir Pekan Mulyorejo'), findsOneWidget);

      await tapVisible(tester, find.text('Tambah'));
      await fillForm(tester, title: 'Lomba Admin', poster: false);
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

    testWidgets('admin meninjau pengajuan dari segmen Tinjau', (tester) async {
      final c = await start(tester, admin: true);
      await c.read(competitionsProvider.future);
      await c
          .read(competitionsProvider.notifier)
          .save(
            Competition(
              id: '',
              title: 'Lomba Pengajuan',
              organizer: 'Panitia Lain',
              city: 'Surabaya',
              venue: 'GOR',
              startDate: DateTime(2026, 12, 20),
              endDate: DateTime(2026, 12, 20),
              registrationDeadline: DateTime(2026, 12, 15),
              categories: 'Ganda',
              entryFee: 0,
              contactWhatsapp: '6281234567890',
              status: CompetitionStatus.menungguTinjauan,
              createdBy: 'panitia@contoh.id',
              createdAt: _now,
            ),
          );
      c.read(routerProvider).go('/admin/lomba');
      await tester.pumpAndSettle();
      expect(find.text('Lomba Pengajuan'), findsOneWidget);
      await tester.tap(find.text('Lomba Pengajuan'));
      await tester.pumpAndSettle();
      expect(find.text('Tinjau pengajuan'), findsOneWidget);

      // Tolak tanpa alasan tidak bisa.
      await tapVisible(tester, find.widgetWithText(OutlinedButton, 'Tolak'));
      await tester.tap(find.widgetWithText(TextButton, 'Tolak'));
      await tester.pumpAndSettle();
      expect(
        find.text('Tulis alasannya supaya bisa diperbaiki.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      await tapVisible(tester, find.text('Setujui'));
      final c1 = c
          .read(competitionsProvider)
          .value!
          .firstWhere((x) => x.title == 'Lomba Pengajuan');
      expect(c1.status, CompetitionStatus.menungguBayar);
      expect(c1.approvedAt, isNotNull);
    });

    testWidgets('kategori wajib ada, lalu tampil di formulir', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).push('/info-lomba/promosi');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajukan untuk ditinjau'));
      await tester.pumpAndSettle();
      final missing = find.text(
        'Tambahkan minimal satu kategori yang dipertandingkan.',
      );
      expect(missing, findsOneWidget);
      expect(
        find.text(
          'Cari tempat lombanya atau tempel link Google Maps, lalu pilih hasilnya.',
        ),
        findsOneWidget,
      );

      await tapVisible(tester, find.text('Tambah kategori'));
      await tapVisible(tester, find.text('Ganda bebas'));
      await tester.enterText(find.byKey(const Key('usia-dari')), '40');
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Tambah kategori').last);
      expect(missing, findsNothing);
      expect(find.text('Ganda bebas'), findsOneWidget);
      expect(find.text('40 tahun ke atas'), findsOneWidget);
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

  group('hapus dan riwayat lomba', () {
    Competition lomba(
      String id,
      CompetitionStatus status, {
      DateTime? end,
      DateTime? updatedAt,
      bool promoted = false,
    }) => Competition(
      id: id,
      title: 'Lomba $id',
      organizer: 'Panitia Uji',
      city: 'Surabaya',
      venue: 'GOR Uji',
      startDate: end ?? DateTime(2027, 1, 20),
      endDate: end ?? DateTime(2027, 1, 20),
      registrationDeadline: end ?? DateTime(2027, 1, 10),
      categories: 'Ganda putra',
      entryFee: 0,
      contactWhatsapp: '6281234567890',
      status: status,
      promoted: promoted,
      createdBy: 'bryan@contoh.id',
      createdAt: DateTime(2026, 9),
      updatedAt: updatedAt,
    );

    test('riwayat terhapus 30 hari setelah berhenti', () {
      final batal = lomba(
        'a',
        CompetitionStatus.dibatalkan,
        updatedAt: DateTime(2026, 11, 20),
      );
      expect(batal.removeAt(_now), DateTime(2026, 12, 20));
      expect(lomba('b', CompetitionStatus.tayang).removeAt(_now), isNull);
      expect(
        lomba(
          'c',
          CompetitionStatus.tayang,
          end: DateTime(2026, 11, 30),
        ).removeAt(_now),
        DateTime(2026, 12, 31),
      );
      expect(
        lomba(
          'd',
          CompetitionStatus.menungguBayar,
        ).copyWith(approvedAt: DateTime(2026, 11, 20)).removeAt(_now),
        DateTime(2026, 12, 27),
      );
    });

    test('yang lewat 30 hari dibuang, yang lain tetap', () async {
      final repo = LocalCompetitionRepository(MemoryLocalStore(), () => _now);
      final lama = await repo.save(lomba('x', CompetitionStatus.ditolak));
      expect((await repo.fetchAll()).any((c) => c.id == lama.id), isTrue);
      final nanti = LocalCompetitionRepository(
        repo.store,
        () => _now.add(const Duration(days: 31)),
      );
      expect((await nanti.fetchAll()).any((c) => c.id == lama.id), isFalse);
    });

    Future<ProviderContainer> open(
      WidgetTester tester,
      String route,
      List<Competition> list, {
      bool admin = false,
      Size size = const Size(390, 844),
      double text = 1,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            nowProvider.overrideWithValue(() => _now),
            if (admin) isAdminProvider.overrideWith((ref) async => true),
          ],
          child: const YukBadminApp(),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      await c.read(competitionsProvider.future);
      for (final l in list) {
        await c.read(competitionsProvider.notifier).save(l);
      }
      c.read(routerProvider).go(route);
      await tester.pumpAndSettle();
      return c;
    }

    Future<void> tap(WidgetTester tester, Finder f) async {
      for (var i = 0; i < 20 && f.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -250));
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    testWidgets('pembuat diberi tahu uang promosi tidak kembali', (
      tester,
    ) async {
      final c = await open(tester, '/info-lomba/x', [
        lomba('x', CompetitionStatus.tayang, promoted: true),
      ]);
      await tap(tester, find.text('Hapus lomba'));
      expect(
        find.textContaining('Uang promosinya tidak kembali.'),
        findsOneWidget,
      );
      await tap(tester, find.text('Hapus'));
      expect(c.read(competitionByIdProvider('x')).value, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('admin menghapus dari formulir ubah', (tester) async {
      final c = await open(tester, '/admin/lomba', [
        lomba('x', CompetitionStatus.tayang),
      ], admin: true);
      unawaited(c.read(routerProvider).push('/admin/lomba/x'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Hapus lomba'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();
      expect(c.read(competitionByIdProvider('x')).value, isNull);
    });

    testWidgets('Lombaku memisahkan riwayat, muat di layar kecil', (
      tester,
    ) async {
      await open(
        tester,
        '/lombaku',
        [
          lomba('jalan', CompetitionStatus.menungguTinjauan),
          lomba('batal', CompetitionStatus.dibatalkan),
        ],
        size: const Size(320, 640),
        text: 1.3,
      );
      await tap(tester, find.text('Lomba batal'));
      final sendiri = find.textContaining('Terhapus sendiri 1 Januari 2027');
      for (var i = 0; i < 20 && sendiri.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -250));
        await tester.pumpAndSettle();
      }
      expect(sendiri, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

/// Gerbang bayar seperti Midtrans: halaman bayar dibuka, belum lunas.
class _PendingGateway implements PaymentGateway {
  @override
  bool get isDemo => false;

  final checked = <(PaymentKind, String)>[];

  @override
  Future<PaymentOutcome> start(PaymentKind kind, String refId) async =>
      const PaymentPending('YB-uji');

  @override
  Future<void> check(PaymentKind kind, String refId) async =>
      checked.add((kind, refId));
}

/// Pemilih foto tiruan: poster langsung terpilih tanpa galeri.
class _PosterPicker implements PhotoPicker {
  const _PosterPicker();

  @override
  Future<String?> pick(PhotoSource source) async => '/tmp/poster-uji.jpg';
}
