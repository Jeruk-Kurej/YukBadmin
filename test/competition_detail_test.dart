import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/competition/data/competition_models.dart';
import 'package:yukbadmin/features/competition/state/competition_providers.dart';
import 'package:yukbadmin/features/competition/widgets/competition_board.dart';
import 'package:yukbadmin/features/manage/pages/manage_widgets.dart'
    show BottomActionBar;
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Halaman detail lomba: papan skor tanggal, pendaftaran, dan kategorinya.
final _now = DateTime(2026, 12, 24, 9);

Competition _lomba({
  DateTime? start,
  DateTime? end,
  DateTime? deadline,
  String categories =
      'Ganda putra umum, ganda campuran umum, tunggal putra U-17',
  int fee = 150000,
  String? url,
  CompetitionStatus status = CompetitionStatus.tayang,
  String createdBy = 'panitia@contoh.id',
  DateTime? approvedAt,
}) => Competition(
  id: 'uji',
  title: 'Gesit Open Antar-PB',
  organizer: 'Panitia Gesit Open',
  city: 'Surabaya',
  venue: 'GOR Gesit Arena, Sukolilo',
  startDate: start ?? DateTime(2027, 1, 10),
  endDate: end ?? DateTime(2027, 1, 11),
  registrationDeadline: deadline ?? DateTime(2027, 1, 3),
  categories: categories,
  entryFee: fee,
  contactWhatsapp: '6282155550303',
  registrationUrl: url,
  status: status,
  createdBy: createdBy,
  createdAt: DateTime(2026, 12, 1),
  approvedAt: approvedAt,
);

class _Satu extends CompetitionsNotifier {
  _Satu(this.lomba);
  final Competition lomba;

  @override
  Future<List<Competition>> build() async => [lomba];

  void ganti(Competition baru) => state = AsyncData([baru]);
}

void main() {
  group('hitungan hari lomba', () {
    String at(DateTime now, {DateTime? start, DateTime? end}) =>
        competitionCountdown(_lomba(start: start, end: end), now);

    test('dihitung per tanggal, bukan per 24 jam', () {
      expect(at(DateTime(2026, 12, 24, 23, 59)), '17 hari lagi');
      expect(at(DateTime(2027, 1, 9, 0, 1)), 'Besok');
      expect(at(DateTime(2027, 1, 10, 20)), 'Hari ini');
    });

    test('hari kedua berlangsung, sesudahnya selesai', () {
      expect(at(DateTime(2027, 1, 11, 8)), 'Sedang berlangsung');
      expect(at(DateTime(2027, 1, 12)), 'Sudah selesai');
    });
  });

  group('kategori jadi baris sendiri', () {
    test('dipisah koma, huruf depan besar', () {
      expect(
        competitionEvents(
          'Ganda putra umum, ganda campuran umum,, tunggal U-17 ',
        ),
        ['Ganda putra umum', 'Ganda campuran umum', 'Tunggal U-17'],
      );
      expect(competitionEvents('  '), isEmpty);
    });

    test('jumlah pemain per sisi dibaca dari namanya', () {
      expect(playersPerSide('Tunggal putra U-17'), 1);
      expect(playersPerSide('ganda campuran'), 2);
      expect(playersPerSide('Beregu'), 3);
      expect(playersPerSide('Veteran 40+'), isNull);
    });
  });

  test('langkah promosi lomba', () {
    int? step(CompetitionStatus s, {DateTime? approvedAt}) =>
        promoStep(_lomba(status: s, approvedAt: approvedAt), _now);
    expect(step(CompetitionStatus.menungguTinjauan), 1);
    expect(step(CompetitionStatus.menungguBayar, approvedAt: _now), 2);
    expect(step(CompetitionStatus.tayang), 3);
    // Berhenti di tengah jalan: tidak ada langkah berikutnya.
    expect(step(CompetitionStatus.ditolak), isNull);
    expect(step(CompetitionStatus.dibatalkan), isNull);
    expect(step(CompetitionStatus.diturunkan), isNull);
    expect(
      step(CompetitionStatus.menungguBayar, approvedAt: DateTime(2026, 12, 1)),
      isNull,
    );
  });

  group('halaman detail', () {
    Future<ProviderContainer> open(
      WidgetTester tester,
      Competition lomba, {
      Size size = const Size(390, 844),
      double textScale = 1,
      DateTime? now,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            nowProvider.overrideWithValue(() => now ?? _now),
            competitionsProvider.overrideWith(() => _Satu(lomba)),
          ],
          child: const YukBadminApp(),
        ),
      );
      final c = ProviderScope.containerOf(
        tester.element(find.byType(YukBadminApp)),
      );
      c.read(sessionProvider.notifier).signInDemo();
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/info-lomba/uji');
      await tester.pumpAndSettle();
      return c;
    }

    testWidgets('papan skor memuat hari mulai dan selesai', (tester) async {
      await open(tester, _lomba());
      final board = find.byType(CompetitionScoreboard);
      expect(find.descendant(of: board, matching: find.text('10')), findsOne);
      expect(find.descendant(of: board, matching: find.text('11')), findsOne);
      expect(find.text('Minggu–Senin'), findsOne);
      expect(find.text('Januari 2027'), findsOne);
      expect(find.text('17 hari lagi'), findsOne);
      expect(find.text('Rp150.000'), findsOne);
      expect(find.text('3 Jan'), findsOne);
      expect(find.text('Minggu, 10 hari lagi'), findsOne);
      expect(find.text('Tunggal putra U-17'), findsOne);
    });

    testWidgets('lomba sehari: satu angka saja', (tester) async {
      await open(
        tester,
        _lomba(end: DateTime(2027, 1, 10), fee: 0, categories: 'Beregu'),
      );
      final board = find.byType(CompetitionScoreboard);
      expect(find.descendant(of: board, matching: find.text('10')), findsOne);
      expect(
        find.descendant(of: board, matching: find.text('11')),
        findsNothing,
      );
      expect(find.text('Minggu'), findsOne);
      expect(find.text('Gratis'), findsOne);
    });

    testWidgets('lintas bulan memuat kedua bulannya', (tester) async {
      await open(
        tester,
        _lomba(start: DateTime(2026, 12, 31), end: DateTime(2027, 1, 1)),
      );
      expect(find.text('31 Des 2026 – 1 Jan 2027'), findsOne);
    });

    testWidgets('tombol daftar hanya selama pendaftaran buka', (tester) async {
      await open(tester, _lomba(url: 'https://contoh.id/daftar'));
      expect(find.text('Daftar di situs'), findsOne);
      expect(find.text('Hubungi penyelenggara'), findsNothing);
      expect(find.text('Tanya'), findsOne);
    });

    testWidgets('pendaftaran ditutup: tinggal hubungi', (tester) async {
      await open(
        tester,
        _lomba(url: 'https://contoh.id/daftar'),
        now: DateTime(2027, 1, 5),
      );
      expect(find.text('Ditutup'), findsOne);
      expect(find.text('Terakhir 3 Jan'), findsOne);
      expect(find.text('Daftar di situs'), findsNothing);
      expect(find.text('Hubungi penyelenggara'), findsOne);
    });

    testWidgets('lomba selesai: tidak ada bilah tombol', (tester) async {
      await open(tester, _lomba(), now: DateTime(2027, 1, 20));
      expect(find.text('Sudah selesai'), findsOne);
      expect(find.byType(BottomActionBar), findsNothing);
    });

    testWidgets('lomba sendiri: statusnya, bukan tombol hubungi', (
      tester,
    ) async {
      final c = await open(
        tester,
        _lomba(status: CompetitionStatus.menungguTinjauan, createdBy: 'saya'),
      );
      expect(find.text('Lomba ini tidak tersedia'), findsOne);
      final me = c.read(myUserKeyProvider)!;
      await open(
        tester,
        _lomba(status: CompetitionStatus.menungguTinjauan, createdBy: me),
      );
      expect(find.text('Sedang ditinjau'), findsOne);
      expect(find.byType(BottomActionBar), findsNothing);
    });

    testWidgets('kembali ke halaman yang tergulir setelah isinya berubah', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final c = await open(tester, _lomba(), size: const Size(390, 640));
      expect(
        find.bySemanticsLabel('Minggu–Senin, 10–11 Jan 2027. 17 hari lagi'),
        findsOne,
      );
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/bantuan');
      await tester.pumpAndSettle();
      (c.read(competitionsProvider.notifier) as _Satu).ganti(
        _lomba(categories: 'Ganda putra'),
      );
      await tester.pumpAndSettle();
      c.read(routerProvider).pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      handle.dispose();
    });

    testWidgets('layar kecil dan huruf besar tidak meluber', (tester) async {
      await open(
        tester,
        _lomba(url: 'https://contoh.id/daftar'),
        size: const Size(320, 640),
        textScale: 1.3,
      );
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
