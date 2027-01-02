import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart' show MemberType;
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

const _launcher = MethodChannel('plugins.flutter.io/url_launcher');
final _now = DateTime(2026, 12, 20, 10);

/// Halaman Kirim pengingat (WhatsApp) untuk tiga member tanpa akun yang belum
/// bayar: Budi, Citra, dan Doni yang nomornya belum diisi.
void main() {
  Future<ProviderContainer> start(
    WidgetTester tester, {
    List<String>? opened,
    Size size = const Size(390, 844),
    double textScale = 1,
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
    n.registerPb((await const SeedPbRepository().fetchAll()).first);
    final ids = {
      for (final (name, phone) in const [
        ('Budi Santoso', '6281211112222'),
        ('Citra Lestari', '6281233334444'),
        ('Doni Wahyu', null),
      ])
        n.addMember(name: name, type: MemberType.tetap, whatsapp: phone).id,
    };
    final e = n.addEvent(
      title: 'Latihan rutin',
      start: _now.subtract(const Duration(days: 2)),
      durationMinutes: 120,
      venue: 'GOR Uji',
    );
    n.saveAttendance(e.id, ids);
    n.billAttendees(e.id);
    await tester.pumpAndSettle();
    c.read(routerProvider).push('/sesi/${e.id}/pengingat');
    await tester.pumpAndSettle();
    return c;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Tombol "Kirim" milik orang berikutnya biru, yang lain abu.
  Finder send({required bool menonjol}) => find.ancestor(
    of: find.text('Kirim'),
    matching: find.byWidgetPredicate(
      (w) =>
          w is FilledButton &&
          w.style?.backgroundColor?.resolve({}) ==
              (menonjol ? YbColors.primary : YbColors.quiet),
    ),
  );

  testWidgets('pesan ditampilkan dengan nama dan nominal asli', (tester) async {
    await start(tester);
    // Di atas balon tertulis penerimanya.
    expect(find.text('6281211112222'), findsNothing);
    expect(find.text('0812 1111 2222'), findsOneWidget);
    expect(
      find.textContaining('Halo Budi, iuran', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('{nama}', findRichText: true), findsNothing);

    // Diubah lewat isian, lalu balonnya ikut berubah.
    await tap(tester, find.text('Ubah pesan'));
    expect(
      find.textContaining('{nama}, {nominal}, dan {batas} diganti otomatis'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField), 'Hai {nama}, yuk lunasi.');
    await tap(tester, find.text('Selesai'));
    expect(
      find.text('Hai Budi, yuk lunasi.', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('kirim satu per satu: yang menonjol pindah ke orang berikutnya', (
    tester,
  ) async {
    final opened = <String>[];
    await start(tester, opened: opened);
    expect(find.text('3 penerima'), findsOneWidget);
    // Hanya satu tombol terisi, milik orang berikutnya.
    expect(send(menonjol: true), findsOneWidget);
    expect(send(menonjol: false), findsOneWidget);
    // Yang nomornya kosong diisi dulu.
    expect(find.text('Belum ada nomor'), findsOneWidget);
    expect(find.text('Isi nomor'), findsOneWidget);

    await tap(tester, send(menonjol: true));
    expect(opened.single, contains('wa.me/6281211112222'));
    expect(Uri.decodeFull(opened.single), contains('Halo'));
    expect(find.text('Terkirim, bisa lagi besok 10.00'), findsOneWidget);
    expect(find.text('0812 3333 4444'), findsOneWidget);
    expect(send(menonjol: false), findsNothing);

    await tap(tester, send(menonjol: true));
    expect(opened.last, contains('wa.me/6281233334444'));
    // Semua sudah dikirimi: tidak ada lagi yang bisa ditekan dua kali.
    expect(find.text('Kirim'), findsNothing);
    // Yang belum punya nomor diarahkan untuk mengisinya.
    expect(find.text('Isi nomor'), findsOneWidget);
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    await start(tester, size: const Size(320, 640), textScale: 1.3);
    expect(tester.takeException(), isNull);
    await tap(tester, send(menonjol: true));
    await tap(tester, find.text('Ubah pesan'));
    expect(tester.takeException(), isNull);
  });
}
