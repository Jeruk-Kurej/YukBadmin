import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/core/widgets/yb_widgets.dart';
import 'package:yukbadmin/core/widgets/money.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/file_share.dart';
import 'package:yukbadmin/core/widgets/bar_chart.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'page_walk.dart' show loadAppFonts;

/// Rabu, 16 Desember 2026.
final _now = DateTime(2026, 12, 16, 10);

/// Laporan kas dan Rekap kehadiran: angka utama paling atas, grafik dengan
/// perkiraan, rincian, lalu Salin dan Ekspor Excel.
void main() {
  setUpAll(loadAppFonts);

  /// PB Plus dengan sesi tiap Rabu dalam [weeks] minggu terakhir. Andi selalu
  /// hadir dan lunas, Budi hadir di dua sesi pertama saja dan belum bayar.
  Future<ProviderContainer> start(
    WidgetTester tester, {
    int weeks = 4,
    int rent = 20000,
    Size size = const Size(390, 844),
    double textScale = 1,
    FileSharer? share,
    bool plus = true,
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
          if (share != null) fileSharerProvider.overrideWithValue(share),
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
    n.registerPb(
      copyPb(
        pb,
        name: 'PB East',
        plusUntil: plus ? DateTime(2027, 6, 1) : null,
        sessions: const [
          PbSession(
            weekday: 3,
            startHour: 19,
            startMinute: 0,
            endHour: 21,
            endMinute: 0,
            venue: 'GOR Uji',
          ),
        ],
      ),
    );
    final andi = n.addMember(name: 'Andi Pratama', type: MemberType.tetap);
    final budi = n.addMember(name: 'Budi Santoso', type: MemberType.tetap);
    for (var i = weeks; i >= 1; i--) {
      final e = n.addEvent(
        title: 'Latihan rutin',
        start: DateTime(2026, 12, 16 - 7 * i, 19),
        durationMinutes: 120,
        venue: 'GOR Uji',
      );
      n.saveAttendance(e.id, {andi.id, if (i > weeks - 2) budi.id});
      n.setDue(e.id, andi.id, Due(amount: 50000, paid: true, paidAt: e.start));
      if (i > weeks - 2) n.setDue(e.id, budi.id, const Due(amount: 50000));
      n.saveExpense(e.id, kind: ExpenseKind.lapangan, amount: rent);
    }
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> open(WidgetTester tester, ProviderContainer c, String to) async {
    c.read(routerProvider).go('/kelola/beranda');
    await tester.pumpAndSettle();
    c.read(routerProvider).push(to);
    await tester.pumpAndSettle();
  }

  /// Menekan kolom ke-[i] di grafik.
  Future<void> pick(WidgetTester tester, int i) async {
    final chart = find.byKey(const Key('grafik-batang'));
    await tester.ensureVisible(chart);
    await tester.pumpAndSettle();
    final count = tester.widget<YbBarChart>(find.byType(YbBarChart)).columns;
    final box = tester.getRect(chart);
    final cell = box.width / count.length;
    await tester.tapAt(Offset(box.left + cell * (i + 0.5), box.center.dy));
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  group('Laporan kas', () {
    testWidgets('angka bulan ini paling atas, lalu grafiknya', (tester) async {
      final c = await start(tester);
      await open(tester, c, '/kelola/laporan-kas');
      // Desember: 2 sesi (2 dan 9), Andi lunas, sewa 20 rb per sesi.
      final board = find.text('Sisa kas, Desember 2026');
      expect(board, findsOneWidget);
      // Angka besarnya "Rp" dan angkanya terpisah.
      expect(find.bySemanticsLabel(RegExp('Rp60.000')), findsWidgets);
      expect(find.text('Masuk'), findsWidgets);
      expect(find.text('Rp100.000'), findsWidgets);
      expect(
        tester.getTopLeft(board).dy,
        lessThan(tester.getTopLeft(find.byType(YbBarChart)).dy),
      );
      expect(find.text('Perkiraan'), findsOneWidget);
      // Desember tinggal tiga Rabu: 3 x (50 rb - 20 rb).
      expect(
        find.text('Perkiraan akhir bulan sisa Rp150.000'),
        findsOneWidget,
      );
    });

    testWidgets('kas yang minus ditulis -Rp di semua tempat', (tester) async {
      final c = await start(tester, rent: 90000);
      await open(tester, c, '/kelola/laporan-kas');
      // 2 sesi x (50 rb - 90 rb), lalu tiga Rabu lagi.
      expect(find.text('Kas kurang, Desember 2026'), findsOneWidget);
      // Angka besarnya "Rp" dan angkanya terpisah.
      expect(find.bySemanticsLabel(RegExp('Rp80.000')), findsWidgets);
      expect(
        find.text('Perkiraan akhir bulan kurang Rp200.000'),
        findsOneWidget,
      );
      expect(find.textContaining('Rp-'), findsNothing);
      await show(tester, find.text('-Rp40.000').first);
      expect(find.text('-Rp40.000'), findsWidgets);
      expect(find.textContaining('Rp-'), findsNothing);
    });

    testWidgets('menekan bulan lain mengganti angka dan rinciannya', (
      tester,
    ) async {
      final c = await start(tester);
      await open(tester, c, '/kelola/laporan-kas');
      await pick(tester, 1);
      expect(find.text('Sisa kas, November 2026'), findsOneWidget);
      // Budi belum bayar dua sesi di November.
      expect(find.text('Belum masuk'), findsOneWidget);
      expect(find.text('Rp100.000'), findsWidgets);
      await show(tester, find.text('Budi Santoso'));
      expect(find.text('2 sesi'), findsOneWidget);
      // Tanggalnya besar di kiri, bulan dan tahunnya jadi judul baris.
      final sesi = find.widgetWithText(YbListRow, '25');
      await show(tester, sesi);
      expect(
        find.descendant(of: sesi, matching: find.text('November 2026')),
        findsOneWidget,
      );
      await tester.tap(sesi);
      await tester.pumpAndSettle();
      final id = c
          .read(manageProvider)
          .events
          .firstWhere((e) => e.start.day == 25)
          .id;
      expect(c.read(routerProvider).state.uri.path, '/sesi/$id/iuran');
    });

    testWidgets('bulan depan ditulis perkiraan dengan cara menghitungnya', (
      tester,
    ) async {
      final c = await start(tester);
      await open(tester, c, '/kelola/laporan-kas');
      await pick(tester, 3);
      // Kepala halamannya bisa sudah tergulir keluar layar.
      expect(
        find.text('Perkiraan sisa kas, Januari 2027', skipOffstage: false),
        findsOneWidget,
      );
      // Empat Rabu di Januari x 30 rb.
      expect(
        find.bySemanticsLabel(RegExp('Rp120.000'), skipOffstage: false),
        findsWidgets,
      );
      await show(tester, find.text('Cara menghitungnya'));
      await show(tester, find.text('Rata-rata masuk per sesi'));
      expect(find.text('4 sesi'), findsWidgets);
    });

    testWidgets('sesi belum cukup: tanpa perkiraan, ada keterangannya', (
      tester,
    ) async {
      final c = await start(tester, weeks: 2);
      await open(tester, c, '/kelola/laporan-kas');
      expect(find.text('Perkiraan'), findsNothing);
      expect(
        find.text('Perkiraan muncul setelah 3 sesi tercatat.'),
        findsOneWidget,
      );
    });

    testWidgets('Salin: tabelnya masuk papan klip, dipisah tab', (
      tester,
    ) async {
      String? copied;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final c = await start(tester);
      await open(tester, c, '/kelola/laporan-kas');
      await tester.tap(find.text('Salin'));
      await tester.pumpAndSettle();
      expect(copied, startsWith('Bulan\tSesi\tTagihan\tMasuk'));
      expect(copied, contains('Desember 2026\t2\t100000\t100000\t0\t40000'));
      expect(
        find.text('Tabel disalin. Tempel di Google Sheets atau Excel.'),
        findsOneWidget,
      );
    });

    testWidgets('Ekspor Excel: berkas .xlsx dibagikan dengan nama PB', (
      tester,
    ) async {
      final sent = <(String, Uint8List)>[];
      final c = await start(
        tester,
        share: (bytes, {required name, origin}) async =>
            sent.add((name, bytes)),
      );
      await open(tester, c, '/kelola/laporan-kas');
      await tester.tap(find.text('Ekspor Excel'));
      await tester.pumpAndSettle();
      expect(sent.single.$1, 'Laporan kas PB East 16 Des 2026.xlsx');
      final zip = ZipDecoder().decodeBytes(sent.single.$2);
      final book = utf8.decode(zip.findFile('xl/workbook.xml')!.content);
      for (final sheet in ['Per bulan', 'Iuran member', 'Perkiraan']) {
        expect(book, contains('name="$sheet"'));
      }
      final perOrang = utf8.decode(
        zip.findFile('xl/worksheets/sheet3.xml')!.content,
      );
      expect(perOrang, contains('Andi Pratama'));
    });

    testWidgets('ekspor gagal: ada pesannya dan tombolnya bisa ditekan lagi', (
      tester,
    ) async {
      var tries = 0;
      final c = await start(
        tester,
        share: (bytes, {required name, origin}) async {
          tries++;
          throw PlatformException(code: 'gagal');
        },
      );
      await open(tester, c, '/kelola/laporan-kas');
      await tester.tap(find.text('Ekspor Excel'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Berkas Excel belum bisa dibuat'), findsOne);
      await tester.tap(find.text('Ekspor Excel'));
      await tester.pumpAndSettle();
      expect(tries, 2);
    });
  });

  group('Rekap kehadiran', () {
    testWidgets('rata-rata di atas, grafik per sesi, dan perkiraannya', (
      tester,
    ) async {
      final c = await start(tester);
      await open(tester, c, '/kelola/rekap-kehadiran');
      expect(find.text('Rata-rata yang hadir per sesi'), findsOneWidget);
      // (2 + 2 + 1 + 1) / 4 = 1,5, dibulatkan.
      expect(
        find.byWidgetPredicate(
          (w) => w is YbBigCount && w.value == 2 && w.unit == 'orang',
        ),
        findsOneWidget,
      );
      final chart = tester.widget<YbBarChart>(find.byType(YbBarChart));
      // Empat sesi tercatat, lalu sesi malam ini sebagai perkiraan.
      expect(
        [for (final x in chart.columns) x.expected],
        [
          isEmpty,
          isEmpty,
          isEmpty,
          isEmpty,
          [2],
        ],
      );
      // Yang terpilih pertama: sesi terakhir yang sudah dicatat.
      expect(chart.selected, 3);
      // Tanggalnya baru ditulis setelah kolomnya ditekan.
      await pick(tester, 0);
      expect(find.text('Rabu, 18 November 2026'), findsOneWidget);
      await pick(tester, 3);
      expect(find.text('Rabu, 9 Desember 2026'), findsOneWidget);
    });

    testWidgets('yang mulai jarang datang disebut, lalu semua member', (
      tester,
    ) async {
      final c = await start(tester, weeks: 5);
      await open(tester, c, '/kelola/rekap-kehadiran');
      await show(tester, find.text('Mulai jarang datang'));
      await show(tester, find.text('Terakhir hadir 18 November 2026'));
      expect(find.text('3 sesi absen'), findsOneWidget);
      // Hitungannya ada di label pembaca layar tiap meteran.
      Finder meter(String label) => find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == label,
      );
      await show(tester, meter('hadir 5 dari 5 sesi'));
      expect(find.text('100%'), findsOneWidget);
      await show(tester, meter('hadir 2 dari 5 sesi'));
      expect(find.text('40%'), findsOneWidget);
    });

    testWidgets('Ekspor Excel memuat daftar hadirnya', (tester) async {
      final sent = <String>[];
      final c = await start(
        tester,
        share: (bytes, {required name, origin}) async {
          final zip = ZipDecoder().decodeBytes(bytes);
          sent
            ..add(name)
            ..add(utf8.decode(zip.findFile('xl/workbook.xml')!.content));
        },
      );
      await open(tester, c, '/kelola/rekap-kehadiran');
      await tester.tap(find.text('Ekspor Excel'));
      await tester.pumpAndSettle();
      expect(sent.first, 'Rekap kehadiran PB East 16 Des 2026.xlsx');
      expect(sent.last, contains('name="Daftar hadir"'));
    });
  });

  testWidgets('PB Gratis tidak melihat tombol salin dan ekspor', (
    tester,
  ) async {
    final c = await start(tester, plus: false);
    await open(tester, c, '/kelola/laporan-kas');
    expect(find.text('Coba PB Plus'), findsOneWidget);
    expect(find.text('Ekspor Excel'), findsNothing);
  });

  testWidgets('layar kecil dengan huruf besar tidak meluber', (tester) async {
    final c = await start(tester, size: const Size(320, 640), textScale: 1.3);
    for (final page in ['/kelola/laporan-kas', '/kelola/rekap-kehadiran']) {
      await open(tester, c, page);
      for (final i in [0, 2]) {
        await pick(tester, i);
      }
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: page);
    }
  });
}
