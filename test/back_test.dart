import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukbadmin/app/router.dart';
import 'package:yukbadmin/app/theme.dart';
import 'package:yukbadmin/core/widgets/discard_guard.dart';
import 'package:yukbadmin/features/pb/state/providers.dart';
import 'package:yukbadmin/main.dart';

/// Tombol kembali Android dan penjaga isian formulir.
void main() {
  Future<ProviderContainer> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mapTilesEnabledProvider.overrideWithValue(false)],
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

  String where(ProviderContainer c) =>
      c.read(routerProvider).state.matchedLocation;

  /// Menekan kembali. True kalau app keluar.
  Future<bool> back(WidgetTester tester) async {
    var exited = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') exited = true;
        return null;
      },
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
    return exited;
  }

  group('kembali di Android', () {
    testWidgets('dari tab lain ke Beranda dulu, lalu keluar', (tester) async {
      final c = await start(tester);
      for (final tab in ['/cari', '/perlengkapan', '/akun']) {
        c.read(routerProvider).go(tab);
        await tester.pumpAndSettle();
        expect(await back(tester), isFalse, reason: tab);
        expect(where(c), '/beranda', reason: tab);
      }
      expect(await back(tester), isTrue);
    });

    testWidgets('peta kembali ke daftar PB, bukan ke Beranda', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).go('/cari/peta');
      await tester.pumpAndSettle();
      expect(await back(tester), isFalse);
      expect(where(c), '/cari');
    });

    testWidgets('halaman dorongan ditutup dulu', (tester) async {
      final c = await start(tester);
      c.read(routerProvider).go('/akun');
      await tester.pumpAndSettle();
      c.read(routerProvider).push('/bantuan');
      await tester.pumpAndSettle();
      expect(await back(tester), isFalse);
      expect(where(c), '/akun');
    });
  });

  group('DiscardGuard', () {
    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(theme: buildYbTheme(), home: const _Opener()),
      );
      await tester.tap(find.text('Buka formulir'));
      await tester.pumpAndSettle();
    }

    testWidgets('belum diubah: langsung tertutup', (tester) async {
      await open(tester);
      await back(tester);
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('sudah diubah: bertanya, dan isian tetap ada', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'PB Uji');
      await tester.pumpAndSettle();
      await back(tester);
      expect(find.text('Buang perubahan?'), findsOneWidget);
      await tester.tap(find.text('Lanjut mengedit'));
      await tester.pumpAndSettle();
      expect(find.text('PB Uji'), findsOneWidget);
      await back(tester);
      await tester.tap(find.text('Buang'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('menyimpan tidak bertanya', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'PB Uji');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Buang perubahan?'), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });
  });
}

class _Opener extends StatelessWidget {
  const _Opener();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: TextButton(
      onPressed: () =>
          Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => const _FormPage())),
      child: const Text('Buka formulir'),
    ),
  );
}

class _FormPage extends StatefulWidget {
  const _FormPage();

  @override
  State<_FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<_FormPage> {
  bool _dirty = false;

  @override
  Widget build(BuildContext context) => DiscardGuard(
    dirty: _dirty,
    child: Scaffold(
      body: Column(
        children: [
          TextField(onChanged: (_) => setState(() => _dirty = true)),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Simpan'),
          ),
        ],
      ),
    ),
  );
}
