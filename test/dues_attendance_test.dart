import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/court_scene.dart' show YbCourtEmpty;
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart' show MemberType;
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

/// Iuran sesi sebelum kehadiran dicatat, dan daftar panjang per halaman.
void main() {
  final now = DateTime(2026, 12, 20, 10);
  late ProviderContainer c;
  late ManageNotifier n;
  late String e;
  late List<String> ids;

  SessionEvent event() => c.read(manageProvider).eventById(e)!;

  Future<void> start(
    WidgetTester tester, {
    DuesTiming timing = DuesTiming.sebelum,
    Size size = const Size(390, 844),
    double textScale = 1,
    int members = 26,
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
    c = ProviderScope.containerOf(tester.element(find.byType(YukBadminApp)));
    c.read(sessionProvider.notifier).signInDemo();
    n = c.read(manageProvider.notifier);
    n.registerPb((await const SeedPbRepository().fetchAll()).first);
    n.setDuesSystem(DuesSystem(timing: timing));
    ids = [
      for (var i = 1; i <= members; i++)
        n
            .addMember(
              name: 'Orang ${'$i'.padLeft(2, '0')}',
              type: MemberType.insidental,
            )
            .id,
    ];
    e = n
        .addEvent(
          title: 'Latihan rutin',
          // Kehadiran dicatat mulai hari sesinya.
          start: now.add(const Duration(hours: 8)),
          durationMinutes: 120,
          venue: 'GOR Uji',
        )
        .id;
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String page) async {
    c.read(routerProvider).go('/sesi/$e/$page');
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await reveal(tester, f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  // Nama di daftar kehadiran satu tulisan dengan jenis membernya.
  Finder attendee(String name) => find.byKey(ValueKey('baris-$name'));

  group('sebelum kehadiran dicatat', () {
    for (final timing in DuesTiming.values) {
      testWidgets('${timing.name}: tanpa tagihan, diarahkan mencatat hadir', (
        tester,
      ) async {
        await start(tester, timing: timing);
        n.setRsvp(e, ids.first, Rsvp.tidak);
        await open(tester, 'iuran');
        expect(find.byType(YbCourtEmpty), findsOneWidget);
        expect(find.text('Belum ada yang ditagih'), findsOneWidget);
        expect(find.textContaining('kehadirannya dicatat'), findsOneWidget);
        expect(find.textContaining('Belum bayar'), findsNothing);
        expect(find.textContaining('Tekan nominal'), findsNothing);
        expect(find.textContaining('Orang'), findsNothing);
        await tap(tester, find.text('Catat kehadiran'));
        expect(find.text('Simpan 0 hadir'), findsOneWidget);
      });
    }

    testWidgets('hanya yang menjawab ikut atau mengirim bukti yang tampil', (
      tester,
    ) async {
      await start(tester);
      n.setRsvp(e, ids[0], Rsvp.ikut);
      n.setRsvp(e, ids[1], Rsvp.tidak);
      n.submitProof(e, ids[2], '/bukti.jpg');
      await open(tester, 'iuran');
      expect(find.byType(YbCourtEmpty), findsNothing);
      expect(find.text('Kehadiran belum dicatat'), findsOneWidget);
      expect(find.textContaining('2 belum bayar'), findsOneWidget);
      expect(find.text('Orang 01'), findsOneWidget);
      expect(find.text('Orang 02'), findsNothing);
      expect(find.text('Orang 03'), findsOneWidget);
      expect(find.text('Orang 04'), findsNothing);
    });

    testWidgets('sistem diganti setelah dijawab ikut: tetap bisa dilunasi', (
      tester,
    ) async {
      await start(tester, timing: DuesTiming.setelahTetap);
      n.setRsvp(e, ids[0], Rsvp.ikut);
      expect(event().dues, isEmpty);
      await open(tester, 'iuran');
      expect(find.byType(YbCourtEmpty), findsOneWidget);

      n.setDuesSystem(const DuesSystem());
      await tester.pumpAndSettle();
      expect(find.textContaining('1 belum bayar'), findsOneWidget);
      await tap(tester, find.text('Tandai lunas'));
      await tap(tester, find.text('Tunai'));
      expect(event().dues[ids[0]]!.paid, isTrue);
      expect(find.text('Sudah beres (1)'), findsOneWidget);
      // Dibatalkan: kembali seperti semula, tanpa tagihan tersisa.
      await tester.tap(find.text('Batalkan'));
      await tester.pumpAndSettle();
      expect(event().dues, isEmpty);
    });

    testWidgets('batal saat bukti belum dicek: bukan belum bayar', (
      tester,
    ) async {
      await start(tester);
      n.setRsvp(e, ids[0], Rsvp.ikut);
      n.submitProof(e, ids[0], '/bukti.jpg');
      n.setRsvp(e, ids[0], Rsvp.tidak);
      await open(tester, 'iuran');
      expect(find.textContaining('Belum bayar'), findsNothing);
      expect(find.text('Batal ikut (1)'), findsOneWidget);
      expect(find.text('Cek bukti'), findsOneWidget);
    });

    testWidgets('datang tanpa menjawab dan tanpa bayar tetap tertagih', (
      tester,
    ) async {
      await start(tester);
      await open(tester, 'kehadiran');
      await tap(tester, attendee('Orang 05'));
      await tap(tester, find.text('Simpan 1 hadir'));
      expect(event().dues.keys, [ids[4]]);
      expect(find.textContaining('1 belum bayar'), findsOneWidget);
      expect(find.text('Orang 05'), findsOneWidget);
      expect(find.textContaining('Kehadiran belum dicatat'), findsNothing);
    });
  });

  group('iuran per halaman', () {
    testWidgets('tiap kelompok sepuluh orang, halamannya sendiri-sendiri', (
      tester,
    ) async {
      await start(tester);
      n.saveAttendance(e, ids.toSet());
      for (final id in ids.take(12)) {
        n.markCash(e, id);
      }
      await open(tester, 'iuran');
      expect(find.text('Belum bayar (14)'), findsOneWidget);
      expect(find.text('Sudah beres (12)'), findsOneWidget);
      expect(find.text('Tandai lunas'), findsNWidgets(10));
      expect(find.text('Batalkan lunas'), findsNWidgets(10));

      // Kelompok pertama pindah halaman, kelompok kedua tetap di halaman 1.
      await tap(tester, find.byTooltip('Halaman berikutnya').first);
      expect(find.text('Tandai lunas'), findsNWidgets(4));
      expect(find.text('Orang 26'), findsOneWidget);
      expect(find.text('Batalkan lunas'), findsNWidgets(10));

      // Melihat kelompok lain di bawah tidak mengembalikan halamannya.
      await tester.ensureVisible(find.text('Orang 10'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Belum bayar (14)'));
      await tester.pumpAndSettle();
      expect(find.text('Orang 26'), findsOneWidget);
    });

    testWidgets(
      'layar kecil dan teks besar: tidak meluber, tinggi baris sama',
      (tester) async {
        await start(tester, size: const Size(320, 640), textScale: 1.3);
        n.saveAttendance(e, ids.toSet());
        await open(tester, 'iuran');
        final heights = {
          for (final b
              in find.widgetWithText(FilledButton, 'Tandai lunas').evaluate())
            b.size!.height,
        };
        expect(heights, hasLength(1));
        await tap(tester, find.byTooltip('Halaman berikutnya'));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('kehadiran per halaman', () {
    final marks = find.byWidgetPredicate((w) {
      final key = w.key;
      return key is ValueKey<String> && key.value.startsWith('baris-');
    });

    testWidgets('centang tetap ada saat pindah halaman', (tester) async {
      await start(tester);
      await open(tester, 'kehadiran');
      expect(marks, findsNWidgets(10));
      await tap(tester, attendee('Orang 02'));
      await tap(tester, find.byTooltip('Halaman berikutnya'));
      expect(attendee('Orang 02'), findsNothing);
      expect(attendee('Orang 11'), findsOneWidget);
      await tap(tester, attendee('Orang 11'));
      expect(find.text('Simpan 2 hadir'), findsOneWidget);
      await tap(tester, find.text('Simpan 2 hadir'));
      expect(event().attendees, {ids[1], ids[10]});
    });

    testWidgets('Pilih semua berlaku untuk semua member', (tester) async {
      await start(tester);
      await open(tester, 'kehadiran');
      await tap(tester, find.text('Pilih semua'));
      expect(find.text('Simpan 26 hadir'), findsOneWidget);
      await tap(tester, find.text('Kosongkan'));
      expect(find.text('Simpan 0 hadir'), findsOneWidget);
    });

    testWidgets('mencari kembali ke halaman pertama', (tester) async {
      await start(tester);
      await open(tester, 'kehadiran');
      await tap(tester, find.byTooltip('Halaman berikutnya'));
      await tap(tester, find.byTooltip('Halaman berikutnya'));
      expect(attendee('Orang 26'), findsOneWidget);
      final search = find.byType(TextField).first;
      await tester.ensureVisible(search);
      await tester.pumpAndSettle();
      await tester.enterText(search, 'orang');
      await tester.pumpAndSettle();
      expect(attendee('Orang 01'), findsOneWidget);
      expect(attendee('Orang 26'), findsNothing);
    });

    testWidgets('pindah halaman memperlihatkan daftar dari awal, juga di '
        'layar kecil dengan teks besar', (tester) async {
      await start(tester, size: const Size(320, 640), textScale: 1.3);
      n.setRsvp(e, ids[11], Rsvp.tidak);
      await open(tester, 'kehadiran');
      await tap(tester, find.byTooltip('Halaman berikutnya'));
      // Judul daftarnya utuh di bawah bilah judul yang menempel di atas.
      expect(tester.getTopLeft(find.text('Pilih semua')).dy, greaterThan(56));
      expect(attendee('Orang 11').hitTestable(), findsOneWidget);
      // Yang sudah menjawab tidak lebih tinggi dari yang belum.
      final rows = {
        for (var i = 11; i < 20; i++)
          tester.getTopLeft(attendee('Orang ${i + 1}')).dy -
              tester.getTopLeft(attendee('Orang $i')).dy,
      };
      expect({for (final h in rows) h.round()}, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('daftar WhatsApp dibagi per halaman', (tester) async {
    await start(tester, size: const Size(320, 640), textScale: 1.3);
    n.saveAttendance(e, ids.take(12).toSet());
    await open(tester, 'pengingat');
    expect(find.text('12 penerima'), findsOneWidget);
    final rows = find.byWidgetPredicate((w) {
      final key = w.key;
      return key is ValueKey<String> && key.value.startsWith('penerima-');
    });
    expect(rows, findsNWidgets(10));
    await tap(tester, find.byTooltip('Halaman berikutnya'));
    expect(rows, findsNWidgets(2));
    expect(tester.getTopLeft(find.text('12 penerima')).dy, greaterThan(56));
    expect(
      find.descendant(of: rows, matching: find.text('Orang 11')).hitTestable(),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
