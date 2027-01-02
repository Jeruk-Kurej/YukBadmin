import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/core/data/local_store.dart';
import 'package:yukbadmin/features/manage/data/manage_models.dart';
import 'package:yukbadmin/features/manage/state/manage_providers.dart';
import 'package:yukbadmin/features/pb/data/pb_models.dart';
import 'package:yukbadmin/features/pb/data/pb_repository.dart';
import 'package:yukbadmin/features/pb/state/pb_relation.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Satu akun mengurus lebih dari satu PB.
void main() {
  Future<(Pb, Pb)> twoPbs() async {
    final seeds = await const SeedPbRepository().fetchAll();
    return (
      copyPb(seeds[0], id: 'pb-milikku', name: 'PB Satu'),
      copyPb(seeds[1], id: 'pb-milikku', name: 'PB Dua'),
    );
  }

  ProviderContainer container(LocalStore store) {
    final c = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
    addTearDown(c.dispose);
    c.read(sessionProvider.notifier).signInDemo();
    return c;
  }

  ManageState state(ProviderContainer c) => c.read(manageProvider);

  group('data per PB', () {
    test('tiap PB punya member sendiri dan tidak saling menimpa', () async {
      final (first, second) = await twoPbs();
      final c = container(MemoryLocalStore());
      final manage = c.read(manageProvider.notifier);

      manage.registerPb(first);
      manage.addMember(name: 'Anak Satu', type: MemberType.tetap);
      final firstId = state(c).pb!.id;

      manage.registerPb(second);
      final secondId = state(c).pb!.id;
      expect(secondId, isNot(firstId));
      expect(state(c).members, isEmpty);
      manage.addMember(name: 'Anak Dua', type: MemberType.tetap);
      expect(c.read(myPbsProvider).map((p) => p.name), ['PB Satu', 'PB Dua']);

      expect(await manage.switchPb(firstId), isNull);
      expect(state(c).pb!.name, 'PB Satu');
      expect(state(c).members.map((m) => m.name), ['Anak Satu']);

      expect(await manage.switchPb(secondId), isNull);
      expect(state(c).members.map((m) => m.name), ['Anak Dua']);

      // Kedua PB dikenali sebagai PB yang diurus.
      expect(c.read(pbRelationProvider(firstId)), PbRelation.pengurus);
      expect(c.read(pbRelationProvider(secondId)), PbRelation.pengurus);
    });

    test(
      'pilihan terakhir dan kedua PB bertahan setelah app dibuka ulang',
      () async {
        final (first, second) = await twoPbs();
        final store = MemoryLocalStore();
        final c = container(store);
        c.read(manageProvider.notifier).registerPb(first);
        c.read(manageProvider.notifier).registerPb(second);
        await c.read(manageProvider.notifier).switchPb('pb-milikku');

        final again = container(store);
        expect(state(again).pb!.name, 'PB Satu');
        expect(again.read(myPbsProvider), hasLength(2));
      },
    );

    test(
      'PB yang tidak ada datanya diberi pesan, PB aktif tidak berubah',
      () async {
        final (first, _) = await twoPbs();
        final c = container(MemoryLocalStore());
        c.read(manageProvider.notifier).registerPb(first);
        final error = await c.read(manageProvider.notifier).switchPb('pb-x');
        expect(error, contains('Periksa koneksi'));
        expect(state(c).pb!.name, 'PB Satu');
      },
    );
  });

  testWidgets('ganti PB dari beranda pengurus di layar kecil', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final (first, second) = await twoPbs();
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(manageProvider.notifier).registerPb(first);
    c.read(manageProvider.notifier).registerPb(second);
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/kelola/member');
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Ganti PB'));
    await tester.pumpAndSettle();
    expect(find.text('PB yang kamu urus'), findsOneWidget);
    // Perannya baru ditulis kalau berbeda-beda.
    expect(find.text('Pemilik'), findsNothing);
    await tester.tap(find.text('PB Satu'));
    await tester.pumpAndSettle();
    expect(c.read(manageProvider).pb!.name, 'PB Satu');
    expect(find.text('PB Satu'), findsOneWidget);

    // "Daftarkan PB baru" membuka formulir walau sudah punya PB.
    await tester.tap(find.byTooltip('Ganti PB'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Daftarkan PB baru'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daftarkan PB baru'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Langkah 1 dari 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Profil PB bisa dibuka dari Akun pengurus', (tester) async {
    final (first, _) = await twoPbs();
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    c.read(manageProvider.notifier).registerPb(first);
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/kelola/akun');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Profil PB'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profil PB'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Identitas PB'), findsOneWidget);
  });
}
