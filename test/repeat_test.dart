import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/manage/data/repeat.dart';
import 'package:yukbadmin/features/manage/pages/sessions_page.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

void main() {
  // Rabu, 16 Desember 2026.
  final start = DateTime(2026, 12, 16);

  List<DateTime> dates(
    RepeatRule rule,
    DateTime until, {
    int every = 1,
    RepeatUnit unit = RepeatUnit.week,
    Set<int> days = const {},
    DateTime? from,
  }) => repeatDates(
    start: from ?? start,
    rule: rule,
    until: until,
    every: every,
    unit: unit,
    days: days,
  );

  test('tidak berulang, harian, dan mingguan', () {
    expect(dates(RepeatRule.none, DateTime(2027, 12, 16)), [start]);
    expect(dates(RepeatRule.daily, DateTime(2026, 12, 18)), hasLength(3));
    expect(dates(RepeatRule.weekly, addMonths(start, 1)), [
      DateTime(2026, 12, 16),
      DateTime(2026, 12, 23),
      DateTime(2026, 12, 30),
      DateTime(2027, 1, 6),
      DateTime(2027, 1, 13),
    ]);
  });

  test('hari kerja melewati Sabtu dan Minggu', () {
    final result = dates(RepeatRule.weekdays, DateTime(2026, 12, 22));
    expect([for (final d in result) d.day], [16, 17, 18, 21, 22]);
  });

  test('bulanan mengikuti urutan hari, tahunan tanggal yang sama', () {
    // Rabu ketiga.
    expect(dates(RepeatRule.monthly, DateTime(2027, 2, 28)), [
      start,
      DateTime(2027, 1, 20),
      DateTime(2027, 2, 17),
    ]);
    // Rabu kelima berarti Rabu terakhir.
    expect(
      dates(
        RepeatRule.monthly,
        DateTime(2027, 1, 31),
        from: DateTime(2026, 12, 30),
      ),
      [DateTime(2026, 12, 30), DateTime(2027, 1, 27)],
    );
    expect(dates(RepeatRule.yearly, DateTime(2027, 12, 16)), [
      start,
      DateTime(2027, 12, 16),
    ]);
  });

  test('khusus: tiap 2 minggu pada Senin dan Rabu', () {
    expect(
      dates(
        RepeatRule.custom,
        DateTime(2027, 1, 13),
        every: 2,
        days: {DateTime.monday, DateTime.wednesday},
      ),
      [
        start,
        DateTime(2026, 12, 28),
        DateTime(2026, 12, 30),
        DateTime(2027, 1, 11),
        DateTime(2027, 1, 13),
      ],
    );
  });

  test('berhenti tidak lama setelah batas', () {
    expect(
      dates(RepeatRule.daily, DateTime(2027, 12, 16)),
      hasLength(maxRepeat + 1),
    );
  });

  test('penanda seri dibaca dari id sesi', () {
    expect(seriesOf('s-rab12-9'), 'ab12');
    expect(seriesOf('s-12'), isNull);
    expect(seriesOf('s-rkz9qwerty'), isNull);
  });

  testWidgets('buat sesi mingguan lewat dropdown, lalu hapus seterusnya', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final seed = (await const SeedPbRepository().fetchAll()).first;
    // Jam dibekukan supaya hasil tes tidak bergantung hari. Selasa dipilih
    // karena sesi bawaan PB (Rabu) jatuh di atas kartu sesi berulang.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 22, 11)),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(manageProvider.notifier).registerPb(copyPb(seed, id: 'pb-milikku'));
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/kelola/jadwal');
    await tester.pumpAndSettle();
    final before = c.read(manageProvider).events.length;

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    unawaited(
      showCreateSessionSheet(tester.element(find.byType(SchedulePage))),
    );
    await tester.pumpAndSettle();
    Future<void> until(DateTime date) async {
      await tap(find.byKey(const Key('sampai')));
      await enterDate(tester, date);
    }

    // Dinyalakan langsung mingguan, sampai delapan minggu ke depan.
    await tap(find.byKey(const Key('ulangi')));
    expect(tester.takeException(), isNull);
    // Rabu pertama sudah punya Latihan rutin dari jadwal PB, jadi dilewati.
    expect(
      find.textContaining('Jadi 8 sesi, sampai 17 Februari 2027.'),
      findsOneWidget,
    );
    expect(find.textContaining('1 tanggal dilewati'), findsOneWidget);

    // Khusus tiap hari selama setahun: kebanyakan, tidak bisa disimpan.
    await tap(find.byKey(const Key('pola')));
    // Menu di layar kecil perlu digulir sampai pilihan terakhir.
    await tester.scrollUntilVisible(
      find.text('Khusus…'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tap(find.text('Khusus…').last);
    await tap(find.byKey(const Key('satuan')));
    await tap(find.text('hari').last);
    await until(DateTime(2027, 12, 22));
    expect(find.textContaining('Lebih dari 100 sesi'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Buat sesi').last;
    await tap(save);
    expect(c.read(manageProvider).events, hasLength(before));

    await tap(find.byKey(const Key('pola')));
    await tap(find.text('Setiap 1 minggu, pada hari Rabu').last);
    await until(DateTime(2027, 1, 23));
    await tap(save);
    final events = c.read(manageProvider).events;
    expect(events, hasLength(before + 4));
    final series = events.sublist(before);
    expect({for (final e in series) seriesOf(e.id)}, hasLength(1));
    expect(seriesOf(series.first.id), isNotNull);
    expect(tester.takeException(), isNull);

    // Hapus sesi kedua beserta seterusnya: hanya yang pertama tersisa.
    final manage = c.read(manageProvider.notifier);
    expect(manage.laterInSeries(series[1]), hasLength(2));
    // Kartu sesi kedua dari seri dicari lewat idnya, karena di layar kecil
    // kartu itu baru dibangun setelah digulir.
    final card = find.byKey(ValueKey(series[1].id));
    await tester.scrollUntilVisible(
      card,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Dihapus dari halaman sesinya.
    await tap(card);
    await tester.scrollUntilVisible(
      find.text('Hapus sesi'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tap(find.text('Hapus sesi'));
    expect(find.text('Hapus sesi ini saja'), findsOneWidget);
    await tap(find.textContaining('sesi berikutnya'));
    expect(tester.takeException(), isNull);
    expect(c.read(manageProvider).events, hasLength(before + 1));
    expect(find.byKey(ValueKey(series.first.id)), findsOneWidget);
  });
}
