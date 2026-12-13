import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/features/auth/data/local_accounts.dart';
import 'package:yukbadmin/features/auth/state/auth_providers.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Mengubah nama sendiri dari Akun, di semua mode.
void main() {
  group('nameError', () {
    test('menolak kosong, satu huruf, dan lebih dari 80 huruf', () {
      expect(nameError(''), 'Isi namamu, minimal 2 huruf.');
      expect(nameError('  A '), 'Isi namamu, minimal 2 huruf.');
      expect(nameError('a' * 81), 'Nama paling panjang 80 huruf.');
      expect(nameError(' Bryan C. '), isNull);
    });
  });

  Future<ProviderContainer> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: YukBadminApp()));
    final c = ProviderScope.containerOf(
      tester.element(find.byType(YukBadminApp)),
    );
    c.read(sessionProvider.notifier).signInDemo();
    await tester.pumpAndSettle();
    c.read(routerProvider).go('/akun');
    await tester.pumpAndSettle();
    return c;
  }

  Finder nameField() => find.byType(TextFormField);

  testWidgets('ubah nama langsung di Akun, tersimpan di sesi dan akun', (
    tester,
  ) async {
    final c = await start(tester);
    await tester.tap(find.byTooltip('Ubah nama'));
    await tester.pumpAndSettle();
    // Tetap di halaman Akun, tanpa pindah layar.
    expect(c.read(routerProvider).state.uri.path, '/akun');
    expect(
      tester.widget<TextFormField>(nameField()).controller!.text,
      demoName,
    );

    await tester.enterText(nameField(), '  Bryan C.  ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(c.read(sessionProvider)!.name, 'Bryan C.');
    expect(c.read(accountsProvider)[demoEmail]!.name, 'Bryan C.');
    expect(find.text('Bryan C.'), findsOneWidget);
    expect(nameField(), findsNothing);
  });

  testWidgets('membuka ubah nama tidak menggeser kepala halaman', (
    tester,
  ) async {
    await start(tester);
    final before = tester.getTopLeft(find.text(demoName));
    await tester.tap(find.byTooltip('Ubah nama'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text(demoName).first), before);
  });

  testWidgets('nama kosong tidak disimpan dan diberi tahu caranya', (
    tester,
  ) async {
    final c = await start(tester);
    await tester.tap(find.byTooltip('Ubah nama'));
    await tester.pumpAndSettle();
    await tester.enterText(nameField(), ' ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(find.text('Isi namamu, minimal 2 huruf.'), findsOneWidget);
    expect(c.read(sessionProvider)!.name, demoName);
  });

  testWidgets('Batal mengembalikan nama lama', (tester) async {
    final c = await start(tester);
    await tester.tap(find.byTooltip('Ubah nama'));
    await tester.pumpAndSettle();
    await tester.enterText(nameField(), 'Nama Lain');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();

    expect(c.read(sessionProvider)!.name, demoName);
    expect(find.text(demoName), findsOneWidget);
    expect(nameField(), findsNothing);
  });

  testWidgets('layar kecil dan teks besar tidak meluber', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, size: const Size(320, 640));
    await tester.tap(find.byTooltip('Ubah nama'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
