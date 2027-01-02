import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/admin/state/admin_providers.dart';
import 'package:yukbadmin/features/club/state/club_providers.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/pages/location_field.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/moderation/data/moderation.dart';
import 'package:yukbadmin/features/moderation/state/moderation_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

import 'test_helpers.dart';

/// Senin, 16 November 2026.
final _now = DateTime(2026, 11, 16, 10);

void main() {
  late LocalStore store;
  late DateTime now;

  setUp(() {
    store = MemoryLocalStore();
    now = _now;
  });

  Future<ProviderContainer> open(
    WidgetTester tester,
    String route, {
    bool ownPb = true,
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
          localStoreProvider.overrideWithValue(store),
          mapTilesEnabledProvider.overrideWithValue(false),
          geocodingProvider.overrideWithValue(const FakeGeocoding()),
          nowProvider.overrideWithValue(() => now),
          if (admin) isAdminProvider.overrideWith((ref) async => true),
        ],
        child: const YukBadminApp(),
      ),
    );
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    if (ownPb) {
      final seed = (await const SeedPbRepository().fetchAll()).first;
      c
          .read(manageProvider.notifier)
          .registerPb(copyPb(seed, id: 'pb-milikku', name: 'PB Uji'));
    }
    await tester.pumpAndSettle();
    unawaited(c.read(routerProvider).push(route));
    await tester.pumpAndSettle();
    return c;
  }

  /// Daftar panjang baru membuat isinya saat digulir.
  Future<void> reach(WidgetTester tester, Finder f) async {
    for (var i = 0; i < 20 && f.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pumpAndSettle();
    }
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await reach(tester, f);
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Finder button(String text) => find.ancestor(
    of: find.text(text),
    matching: find.bySubtype<ButtonStyleButton>(),
  );

  bool enabled(WidgetTester tester, String text) =>
      tester.widget<ButtonStyleButton>(button(text).last).enabled;

  group('Hapus PB', () {
    testWidgets('namanya diketik dulu, lalu bisa dibatalkan', (tester) async {
      final c = await open(tester, '/kelola/akun');
      await reach(tester, find.text('Hapus PB'));
      await tap(tester, find.text('Hapus PB'));
      await reach(tester, button('Hapus PB'));
      expect(enabled(tester, 'Hapus PB'), isFalse);
      await reach(tester, find.byType(TextField));
      await tester.enterText(find.byType(TextField), ' pb  uji ');
      await tester.pumpAndSettle();
      expect(enabled(tester, 'Hapus PB'), isTrue);
      // Menu tempel dari isian namanya menutupi tombol di bawahnya.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await reach(tester, button('Hapus PB'));
      await tap(tester, button('Hapus PB'));

      expect(c.read(manageProvider).pb!.deleteAt, _now.add(closingGrace));
      expect(find.text('PB ini akan dihapus'), findsOneWidget);
      expect(
        find.text('Terhapus permanen 23 November 2026, 10.00.'),
        findsOneWidget,
      );
      final listed = c.read(filteredPbProvider).value!;
      expect(listed.any((pb) => pb.id == 'pb-milikku'), isFalse);

      await tap(tester, find.text('Batalkan penghapusan'));
      expect(c.read(manageProvider).pb!.deleteAt, isNull);
      expect(find.text('PB ini akan dihapus'), findsNothing);
    });

    testWidgets('hilang setelah masa batalnya habis', (tester) async {
      final c = await open(tester, '/kelola/beranda');
      await c.read(moderationDeskProvider).closePb('pb-milikku');
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      now = _now.add(const Duration(days: 8));
      final later = await open(tester, '/akun', ownPb: false);
      expect(later.read(myPbsProvider), isEmpty);
      expect(later.read(manageProvider).pb, isNull);
    });

    testWidgets('uang member harus dikembalikan dulu', (tester) async {
      final c = await open(tester, '/kelola/beranda');
      final manage = c.read(manageProvider.notifier);
      final id = manage.acceptJoin(
        account: 'sari@contoh.id',
        name: 'Sari Dewi',
        whatsapp: '6281311112222',
        level: null,
        type: MemberType.tetap,
      );
      final event = SessionEvent(
        id: 'e1',
        title: 'Latihan',
        start: _now.add(const Duration(days: 2)),
        durationMinutes: 120,
        venue: 'GOR',
        attendees: const {},
        attendanceSaved: false,
        dues: {
          id: Due(
            amount: 50000,
            paid: true,
            refund: Refund(status: RefundStatus.perlu, cancelledAt: _now),
          ),
        },
      );
      manage.state = manage.state.copyWith(events: [event]);
      await tester.pumpAndSettle();
      unawaited(c.read(routerProvider).push('/kelola/hapus-pb'));
      await tester.pumpAndSettle();
      expect(find.text('Kembalikan uang member dulu'), findsOneWidget);
      expect(
        () => c.read(moderationDeskProvider).closePb('pb-milikku'),
        throwsA(isA<Exception>()),
      );
    });

    testWidgets('muat di layar kecil dengan huruf besar', (tester) async {
      await open(
        tester,
        '/kelola/hapus-pb',
        size: const Size(320, 640),
        text: 1.3,
      );
      await reach(tester, button('Hapus PB'));
      expect(tester.takeException(), isNull);
    });
  });

  group('Keluar dari PB', () {
    const pb = 'pb-smash-surabaya';

    testWidgets('ditahan selama ada iuran yang belum lunas', (tester) async {
      final c = await open(tester, '/pb-ku/$pb', ownPb: false);
      await tap(tester, find.text('Keluar dari PB'));
      expect(
        find.text('Masih ada iuran yang belum lunas. Bayar dulu, lalu keluar.'),
        findsOneWidget,
      );
      expect(c.read(membershipProvider), isNotEmpty);
    });

    testWidgets('setelah lunas, PB-nya hilang dari PB-ku', (tester) async {
      final c = await open(tester, '/pb-ku/$pb', ownPb: false);
      final notifier = c.read(membershipProvider.notifier);
      notifier.state = [
        for (final m in notifier.state)
          m.copyWith(
            events: [
              for (final e in m.events)
                e.copyWith(
                  dues: {
                    for (final d in e.dues.entries)
                      d.key: Due(amount: d.value.amount, paid: true),
                  },
                ),
            ],
          ),
      ];
      await tester.pumpAndSettle();
      await tap(tester, find.text('Keluar dari PB'));
      await tap(tester, find.text('Keluar'));
      expect(c.read(membershipProvider), isEmpty);
      expect(
        find.text('Kamu sudah keluar dari PB Smash Surabaya.'),
        findsOneWidget,
      );
    });
  });

  group('Laporan dan nonaktif', () {
    testWidgets('laporan butuh alasan, dan "Alasan lain" butuh cerita', (
      tester,
    ) async {
      final c = await open(tester, '/pb/pb-smash-surabaya', ownPb: false);
      await tap(tester, find.text('Laporkan PB'));
      await tap(tester, find.text('Kirim laporan'));
      expect(find.text('Pilih alasannya dulu.'), findsOneWidget);
      await tap(tester, find.text('Alasan lain'));
      await tap(tester, find.text('Kirim laporan'));
      expect(find.text('Tulis dulu ya.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Tidak ada PB-nya.');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Kirim laporan'));
      expect(find.text('Laporan terkirim. Terima kasih!'), findsOneWidget);
      final pbs = await c.read(moderationDeskProvider).pbs();
      final reported = pbs.singleWhere((p) => p.needsReview);
      expect(reported.id, 'pb-smash-surabaya');
      expect(reported.reports.single.note, 'Tidak ada PB-nya.');
    });

    testWidgets('pengurus melihat alasannya dan minta ditinjau ulang', (
      tester,
    ) async {
      final c = await open(tester, '/kelola/beranda');
      final desk = c.read(moderationDeskProvider);
      await desk.suspend(
        ModerationTarget.pb,
        'pb-milikku',
        SuspendReason.nama,
        'Ganti nama PB-nya.',
      );
      await tester.pumpAndSettle();
      expect(find.text('PB ini dinonaktifkan'), findsOneWidget);
      expect(find.text('Nama atau foto tidak pantas'), findsOneWidget);
      expect(find.text('Ganti nama PB-nya.'), findsOneWidget);
      expect(
        c.read(filteredPbProvider).value!.any((p) => p.id == 'pb-milikku'),
        isFalse,
      );

      await tap(tester, find.text('Ajukan tinjau ulang'));
      await tester.enterText(find.byType(TextField).last, 'Sudah diganti.');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Kirim'));
      expect(
        find.text('Menunggu jawaban admin sejak 16 November 2026, 10.00'),
        findsOneWidget,
      );

      await desk.declineAppeal(
        ModerationTarget.pb,
        'pb-milikku',
        'Fotonya juga.',
      );
      await tester.pumpAndSettle();
      expect(find.text('Fotonya juga.'), findsOneWidget);
      expect(find.text('Ajukan tinjau ulang'), findsOneWidget);

      await desk.restore(ModerationTarget.pb, 'pb-milikku');
      await tester.pumpAndSettle();
      expect(find.text('PB ini dinonaktifkan'), findsNothing);
      expect(
        c.read(filteredPbProvider).value!.any((p) => p.id == 'pb-milikku'),
        isTrue,
      );
    });
  });

  group('Tab PB admin', () {
    testWidgets('laporan masuk, PB dinonaktifkan, lalu diaktifkan', (
      tester,
    ) async {
      final c = await open(tester, '/admin/pb', ownPb: false, admin: true);
      expect(find.text('Perlu dicek'), findsOneWidget);
      final desk = c.read(moderationDeskProvider);
      await desk.reportPb('pb-smash-surabaya', SuspendReason.fiktif, 'Kosong.');
      await tester.pumpAndSettle();
      expect(find.text('1 laporan baru'), findsOneWidget);
      await tap(tester, find.text('PB Smash Surabaya'));
      expect(find.text('Dilaporkan tidak benar-benar ada'), findsOneWidget);
      await tap(tester, find.text('Nonaktifkan PB'));
      await tap(tester, find.text('Dugaan penipuan'));
      await tap(tester, find.text('Nonaktifkan'));
      expect(
        c
            .read(filteredPbProvider)
            .value!
            .any((p) => p.id == 'pb-smash-surabaya'),
        isFalse,
      );
      await tester.drag(find.byType(ListView).last, const Offset(0, 5000));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Aktifkan lagi'));
      await tap(tester, find.text('Aktifkan'));
      expect(
        c
            .read(filteredPbProvider)
            .value!
            .any((p) => p.id == 'pb-smash-surabaya'),
        isTrue,
      );
    });

    testWidgets('mencari PB, dan muat di layar kecil', (tester) async {
      await open(
        tester,
        '/admin/pb',
        ownPb: false,
        admin: true,
        size: const Size(320, 640),
        text: 1.3,
      );
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('Tidak ketemu'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'smash');
      await tester.pumpAndSettle();
      await tap(tester, find.text('PB Smash Surabaya'));
      await tap(tester, find.text('Nonaktifkan PB'));
      expect(tester.takeException(), isNull);
    });
  });
}
