import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/widgets/date_picker.dart';
import 'package:yukbadmin/core/widgets/photo.dart';
import 'package:yukbadmin/features/manage/pages/sessions_page.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

void main() {
  test('pilihan rasio di layar potong foto berbahasa Indonesia', () {
    expect(cropPresets.map((p) => p.name).take(2), ['Asli', 'Persegi']);
    // Tanpa rasio berarti mengikuti bentuk asli foto.
    expect(cropPresets.first.data, isNull);
    expect(cropPresets[1].data, (1, 1));
  });

  testWidgets('di iOS tanggal dipilih lewat kalender bawaan iOS', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    Map<Object?, Object?>? sent;
    Object? reply = [2026, 12, 20];
    const channel = MethodChannel(datePickerChannel);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      sent = call.arguments as Map<Object?, Object?>;
      return reply;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    Future<DateTime?> pick() => pickYbDate(
      context,
      title: 'Tanggal sesi',
      initial: DateTime(2026, 12, 13),
      first: DateTime(2026, 12, 1),
      last: DateTime(2027, 12, 1),
    );

    expect(await pick(), DateTime(2026, 12, 20));
    expect(sent!['title'], 'Tanggal sesi');
    expect(sent!['initial'], [2026, 12, 13]);
    expect(sent!['first'], [2026, 12, 1]);
    expect(sent!['last'], [2027, 12, 1]);
    expect(sent!['dark'], isFalse);
    expect(find.byType(DatePickerDialog), findsNothing);

    // "Batal" atau lembar digeser turun: tidak ada tanggal.
    reply = null;
    expect(await pick(), isNull);
    // Harus dikembalikan sebelum tes selesai.
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('pemilih tanggal dan jam berbahasa Indonesia, juga di layar kecil '
      'dengan teks besar', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    // Bahasa HP sengaja Inggris: app tetap harus berbahasa Indonesia.
    tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final seed = (await const SeedPbRepository().fetchAll()).first;
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(manageProvider.notifier).registerPb(copyPb(seed, id: 'pb-milikku'));
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/kelola/jadwal');
    await tester.pumpAndSettle();
    unawaited(
      showCreateSessionSheet(tester.element(find.byType(SchedulePage))),
    );
    await tester.pumpAndSettle();

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.byIcon(Icons.calendar_today_outlined));
    // Judulnya sama dengan label kolom di lembar di belakangnya.
    expect(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.text('Tanggal sesi'),
      ),
      findsOneWidget,
    );
    expect(find.text('Batal'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    expect(tester.takeException(), isNull);
    await tap(find.text('Batal'));

    await tap(
      find
          .ancestor(
            of: find.textContaining(RegExp(r'^\d{2}\.\d{2}$')),
            matching: find.byType(OutlinedButton),
          )
          .first,
    );
    expect(
      find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.text('Jam mulai'),
      ),
      findsOneWidget,
    );
    // Tes berjalan sebagai Android; roda jam iOS dites di platform_test.
    expect(find.byType(TimePickerDialog), findsOneWidget);
    expect(find.text('Batal'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
